//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2014 - 2023 Apple Inc. and the Swift project authors
// Licensed under Apache License v2.0 with Runtime Library Exception
//
// See https://swift.org/LICENSE.txt for license information
// See https://swift.org/CONTRIBUTORS.txt for the list of Swift project authors
//
// Adapted for TLAPlusSyntax from swift-syntax 604.0.0.
//
//===----------------------------------------------------------------------===//

#if compiler(>=6)
public import TLAPlusDiagnostics
@_spi(Diagnostics) internal import TLAPlusParser
@_spi(ExperimentalLanguageFeatures) public import TLAPlusSyntax
#else
import TLAPlusDiagnostics
@_spi(Diagnostics) import TLAPlusParser
@_spi(ExperimentalLanguageFeatures) import TLAPlusSyntax
#endif

private func getTokens(between first: TokenSyntax, and second: TokenSyntax) -> [TokenSyntax] {
  var first = first
  if first.presence == .missing {
    let nextPresentToken = first.nextToken(viewMode: .sourceAccurate)
    guard let nextPresentToken else {
      return []
    }
    first = nextPresentToken
  }
  precondition(first.presence == .present)

  var second = second
  if second.presence == .missing {
    let previousPresentToken = second.previousToken(viewMode: .sourceAccurate)
    guard let previousPresentToken else {
      return []
    }
    second = previousPresentToken
  }
  precondition(second.presence == .present)

  var tokens: [TokenSyntax] = []
  var currentToken = first

  while currentToken != second {
    tokens.append(currentToken)
    guard let nextToken = currentToken.nextToken(viewMode: .sourceAccurate) else {
      assertionFailure("second Token must occur after first Token")
      return tokens
    }
    currentToken = nextToken
  }
  tokens.append(second)
  return tokens
}

fileprivate extension DiagnosticSeverity {
  func matches(_ lexerErorSeverity: TLAPlusSyntax.TokenDiagnostic.Severity) -> Bool {
    switch (self, lexerErorSeverity) {
    case (.error, .error):
      return true
    case (.warning, .warning):
      return true
    default:
      return false
    }
  }
}

public class ParseDiagnosticsGenerator: SyntaxAnyVisitor {
  private var diagnostics: [Diagnostic] = []

  /// IDs of nodes for which we already generated diagnostics in a parent's visit
  /// method and that should thus not be visited.
  private var handledNodes: [SyntaxIdentifier] = []

  /// When set to `true`, no more diagnostics will be emitted.
  /// Useful to stop any diagnostics after a maximum nesting level overflow was detected.
  private var suppressRemainingDiagnostics: Bool = false

  /// The pcal options for the algorithms in the tree.
  private var plusCalOptions = PlusCalOptions()

  private init() {
    super.init(viewMode: .all)
  }

  public static func diagnostics(for tree: some SyntaxProtocol) -> [Diagnostic] {
    diagnostics(for: tree, plusCalOptions: PlusCalOptions())
  }

  public static func diagnostics(
    for tree: some SyntaxProtocol,
    plusCalOptions: PlusCalOptions
  ) -> [Diagnostic] {
    let diagProducer = ParseDiagnosticsGenerator()
    diagProducer.plusCalOptions = plusCalOptions
    diagProducer.walk(tree)
    diagProducer.diagnostics.sort {
      if $0.position != $1.position {
        return $0.position < $1.position
      }

      // Emit children diagnostics before parent diagnostics.
      // This makes sure that for missing declarations with attributes, we emit diagnostics on the attribute before we complain about the missing declaration.
      if $0.node.hasParent($1.node) {
        return true
      } else if $1.node.hasParent($0.node) {
        return false
      } else {
        // If multiple tokens are missing at the same location, emit diagnostics about nodes that occur earlier in the tree first.
        return $0.node.id < $1.node.id
      }
    }
    return diagProducer.diagnostics
  }

  // MARK: - Private helper functions

  /// Produce a diagnostic.
  /// If `highlights` is `nil` the `node` will be highlighted.
  func addDiagnostic(
    _ node: some SyntaxProtocol,
    position: AbsolutePosition? = nil,
    _ message: DiagnosticMessage,
    highlights: [Syntax]? = nil,
    notes: [Note] = [],
    fixIts: [FixIt] = [],
    handledNodes: [SyntaxIdentifier] = []
  ) {
    let diagnostic = Diagnostic(
      node: Syntax(node),
      position: position,
      message: message,
      highlights: highlights,
      notes: notes,
      fixIts: fixIts
    )
    addDiagnostic(diagnostic, handledNodes: handledNodes)
  }

  /// Produce a diagnostic.
  func addDiagnostic(
    _ diagnostic: Diagnostic,
    handledNodes: [SyntaxIdentifier] = []
  ) {
    if suppressRemainingDiagnostics {
      return
    }
    if !handledNodes.isEmpty {
      diagnostics.removeAll(where: { handledNodes.contains($0.node.id) })
    }
    diagnostics.append(diagnostic)
    self.handledNodes.append(contentsOf: handledNodes)
  }

  /// Whether the node should be skipped for diagnostic emission.
  /// Every visit method must check this at the beginning.
  func shouldSkip(_ node: some SyntaxProtocol) -> Bool {
    if !node.hasError && !node.hasWarning {
      return true
    }
    return handledNodes.contains(node.id)
  }

  /// Utility function to emit a diagnostic that removes a misplaced node and instead inserts an equivalent node at the corrected location.
  ///
  /// If `incorrectContainer` contains some nodes that satisfy `unexpectedNodeCondition`, emit a diagnostic with
  /// message `message` that marks the present tokens in this node as misplaced.
  ///
  /// If `correctNodes` contains missing tokens, also emit a Fix-It with message `fixIt` that marks the present tokens
  /// in unexpected nodes as missing while inserting the missing tokens in `correctNodes`.
  public func exchangeNodes<S: SyntaxProtocol>(
    unexpected: UnexpectedNodesSyntax?,
    unexpectedNodeCondition: (S) -> Bool,
    correctNodes: [S?],
    message: (_ misplacedTokens: [TokenSyntax]) -> some DiagnosticMessage,
    moveFixIt: (_ misplacedTokens: [TokenSyntax]) -> FixItMessage,
    removeRedundantFixIt: (_ misplacedTokens: [TokenSyntax]) -> FixItMessage? = { _ in nil }
  ) {
    guard let incorrectContainer = unexpected else { return }
    let misplacedNodes = incorrectContainer.compactMap { $0.as(S.self) }.filter(unexpectedNodeCondition)
    let misplacedTokens = misplacedNodes.flatMap {
      Array($0.tokens(viewMode: .sourceAccurate))
    }
    guard !misplacedTokens.isEmpty else { return }
    let correctNodes = correctNodes.compactMap { $0 }

    // Ignore `correctNodes` whose tokens are not all missing.
    let correctAndMissingNodes = correctNodes.filter { $0.isMissingAllTokens }
    var changes: [FixIt.MultiNodeChange] = []
    if let misplacedToken = misplacedTokens.only, let correctToken = correctNodes.only?.as(TokenSyntax.self),
      misplacedToken.nextToken(viewMode: .all) == correctToken
        || misplacedToken.previousToken(viewMode: .all) == correctToken,
      correctToken.isMissing
    {
      // We are exchanging two adjacent tokens, transfer the trivia from the incorrect token to the corrected token.
      changes.append(
        FixIt.MultiNodeChange.makePresent(
          correctToken,
          // Transfer any existing trivia. If there is no trivia in the misplaced token, pass `nil` so that `makePresent` can add required trivia, if necessary.
          leadingTrivia: misplacedToken.leadingTrivia.isEmpty ? nil : misplacedToken.leadingTrivia,
          trailingTrivia: misplacedToken.trailingTrivia.isEmpty ? nil : misplacedToken.trailingTrivia
        )
      )
      changes.append(FixIt.MultiNodeChange.makeMissing(misplacedTokens, transferTrivia: false))
    } else {
      changes += misplacedTokens.map { FixIt.MultiNodeChange.makeMissing($0) }
      changes += correctAndMissingNodes.map { FixIt.MultiNodeChange.makePresent($0) }
    }
    var fixIts: [FixIt] = []
    if changes.count > 1 {
      // Only emit a Fix-It if we are moving a token, i.e. also making a token present.
      fixIts.append(FixIt(message: moveFixIt(misplacedTokens), changes: changes))
    } else if !correctNodes.isEmpty, let removeFixIt = removeRedundantFixIt(misplacedTokens) {
      fixIts.append(FixIt(message: removeFixIt, changes: changes))
    }

    addDiagnostic(
      incorrectContainer,
      message(misplacedTokens),
      fixIts: fixIts,
      handledNodes: [incorrectContainer.id] + correctAndMissingNodes.map { $0.id }
    )
  }

  /// If `unexpected` only contains a single token that satisfies `predicate`,
  /// emits a diagnostic with `message` that removes this token.
  public func removeToken(
    _ unexpected: UnexpectedNodesSyntax?,
    where predicate: (TokenSyntax) -> Bool,
    message: (TokenSyntax) -> some DiagnosticMessage
  ) {
    guard let unexpected = unexpected,
      let misplacedToken = unexpected.onlyPresentToken(where: predicate)
    else {
      // If there is no unexpected node or the unexpected doesn't have the
      // expected token, don't emit a diagnostic.
      return
    }
    let fixit = FixIt(
      message: RemoveNodesFixIt(unexpected),
      changes: .makeMissing(unexpected)
    )
    addDiagnostic(
      unexpected,
      message(misplacedToken),
      fixIts: [fixit],
      handledNodes: [unexpected.id]
    )
  }

  // MARK: - Generic diagnostic generation

  public override func visitAny(_ node: Syntax) -> SyntaxVisitorContinueKind {
    if shouldSkip(node) {
      return .skipChildren
    }
    return .visitChildren
  }

  // MARK: - Targeted recovery

  /// In a complete algorithm each extra separator is attached to a missing
  /// statement. In a statement fragment it is unexpected trailing input.
  private func diagnoseRedundantSemicolons(_ node: UnexpectedNodesSyntax) -> Bool {
    guard node.previousToken(viewMode: .sourceAccurate)?.tokenKind == .semicolon,
      let semicolons = node.onlyPresentTokens(satisfying: { $0.tokenKind == .semicolon && !$0.hasError }),
      !semicolons.isEmpty
    else { return false }

    // Only delete punctuation. The trivia between two separators can
    // include an entire comment or the start of the following line.
    let changes = semicolons.map { FixIt.Change.replaceText(range: $0.trimmedRange, with: "", in: Syntax($0)) }
    addDiagnostic(
      node,
      .unexpectedSemicolon,
      highlights: semicolons.map(Syntax.init),
      fixIts: [FixIt(message: RemoveNodesFixIt(semicolons), changes: changes)]
    )
    return true
  }

  /// Never join a variable, constant, argument or other list element with
  /// its neighbor. A missing comma is just as plausible in those positions.
  private func diagnoseSplitName(_ node: UnexpectedNodesSyntax) -> Bool {
    guard let first = node.previousToken(viewMode: .sourceAccurate), first.tokenKind.isIdentifier,
      !first.hasError, let parent = first.parent,
      let extra = node.onlyPresentTokens(satisfying: { $0.tokenKind.isIdentifier && !$0.hasError }),
      let last = extra.last
    else { return false }

    let plusCal: Bool
    switch first.keyPathInParent {
    case \ModuleHeaderSyntax.name, \FunctionDeclSyntax.name:
      plusCal = false
    case \AlgorithmSyntax.name, \MacroDeclSyntax.name, \ProcedureDeclSyntax.name, \ProcessDeclSyntax.name:
      plusCal = true
    default:
      return false
    }

    var previous = first
    for token in extra {
      guard previous.trailingTrivia.allSatisfy(\.isSpaceOrTab), token.leadingTrivia.allSatisfy(\.isSpaceOrTab)
      else { return false }
      previous = token
    }
    let joined = first.text + extra.map(\.text).joined()
    let camelCase = first.text + extra.map { $0.text.prefix(1).uppercased() + $0.text.dropFirst() }.joined()
    let range = first.positionAfterSkippingLeadingTrivia..<last.endPositionBeforeTrailingTrivia
    var fixes: [FixIt] = []
    func offer(_ name: String, _ message: StaticParserFixIt) {
      // Joining two valid names may produce a reserved word.
      guard name.isValidTLAPlusIdentifier(for: .variableName) else { return }
      if plusCal && Parser.parseAlgorithm(source: "--algorithm \(name) begin skip; end algorithm").hasError {
        return
      }
      fixes.append(FixIt(message: message, changes: [.replaceText(range: range, with: name, in: parent)]))
    }
    offer(joined, .joinIdentifiers)
    if camelCase != joined { offer(camelCase, .joinIdentifiersWithCamelCase) }
    guard !fixes.isEmpty else { return false }
    addDiagnostic(node, SpaceSeparatedIdentifiersError(firstToken: first, additionalTokens: extra), fixIts: fixes)
    return true
  }

  /// A prime after an expression is a valid postfix operator. Only suggest
  /// double quotes when a bare prime started the expression and recovery
  /// skipped a word and its closing prime, as in X == 'hello'.
  private func diagnoseSingleQuotedString(_ node: UnexpectedNodesSyntax) -> Bool {
    guard let opening = node.previousToken(viewMode: .sourceAccurate),
      opening.tokenKind == .postfixOperator("'"), !opening.hasError,
      let expression = opening.parent?.as(GeneralIdentifierExprSyntax.self),
      expression.parent == nil || expression.keyPathInParent == \OperatorDeclSyntax.body,
      let (word, closing) = node.twoPresentTokens(
        firstSatisfying: { $0.tokenKind.isIdentifier },
        secondSatisfying: { $0.tokenKind == .postfixOperator("'") }
      ),
      !word.hasError, !closing.hasError,
      opening.endPositionBeforeTrailingTrivia == word.positionAfterSkippingLeadingTrivia,
      word.endPositionBeforeTrailingTrivia == closing.positionAfterSkippingLeadingTrivia
    else { return false }
    let quotes = [opening, closing]
    let replacements = quotes.map { FixIt.Change.replaceText(range: $0.trimmedRange, with: "\"", in: Syntax($0)) }
    addDiagnostic(
      opening,
      .singleQuoteStringLiteral,
      highlights: quotes.map(Syntax.init),
      fixIts: [FixIt(message: .replaceSingleQuotes, changes: replacements)]
    )
    return true
  }

  public override func visit(_ node: UnexpectedNodesSyntax) -> SyntaxVisitorContinueKind {
    if shouldSkip(node) {
      return .skipChildren
    }
    if node.allSatisfy({ handledNodes.contains($0.id) }) {
      return .skipChildren
    }
    if node.hasMaximumNestingLevelOverflow {
      addDiagnostic(node, .maximumNestingLevelOverflow)
      suppressRemainingDiagnostics = true
      return .skipChildren
    }
    // A lexer error in skipped input is more specific than the generic
    // unexpected-code diagnostic for the entire recovery region.
    let errors = node.tokens(viewMode: .sourceAccurate).filter { $0.tokenDiagnostic?.severity == .error }
    if !errors.isEmpty {
      for token in errors { _ = visit(token) }
      return .skipChildren
    }
    if diagnoseRedundantSemicolons(node) || diagnoseSplitName(node) || diagnoseSingleQuotedString(node) {
      return .skipChildren
    }
    let first = node.firstToken(viewMode: .sourceAccurate)
    addDiagnostic(node, UnexpectedNodesError(unexpectedNodes: node), highlights: first.map { [Syntax($0)] })
    return .skipChildren
  }

  public override func visit(_ token: TokenSyntax) -> SyntaxVisitorContinueKind {
    if shouldSkip(token) {
      return .skipChildren
    }

    if token.isMissing {
      handleMissingToken(token)
    } else {
      if let tokenDiagnostic = token.tokenDiagnostic {
        let message = tokenDiagnostic.diagnosticMessage(in: token)
        precondition(message.severity.matches(tokenDiagnostic.severity))
        self.addDiagnostic(
          token,
          position: tokenDiagnostic.position(in: token),
          message,
          fixIts: tokenDiagnostic.fixIts(in: token)
        )
      }
    }

    return .skipChildren
  }

  // MARK: - Specialized diagnostic generation

  public override func visit(_ node: MissingDeclSyntax) -> SyntaxVisitorContinueKind {
    if !shouldSkip(node), let unexpected = node.unexpectedBeforePlaceholder,
      node.unexpectedAfterPlaceholder == nil, diagnoseSingleQuotedString(unexpected)
    {
      return .skipChildren
    }
    return handleMissingSyntax(node, additionalHandledNodes: [node.placeholder.id])
  }

  public override func visit(_ node: MissingExprSyntax) -> SyntaxVisitorContinueKind {
    if !shouldSkip(node), let parent = node.parent,
      (node.keyPathInParent == \IfStmtSyntax.condition && parent.as(IfStmtSyntax.self)?.statements.isEmpty == false)
        || (node.keyPathInParent == \WhileStmtSyntax.condition
          && parent.as(WhileStmtSyntax.self)?.statements.isEmpty == false)
    {
      addDiagnostic(node, MissingConditionInStatement(node: parent))
      return .skipChildren
    }
    return handleMissingSyntax(node, additionalHandledNodes: [node.placeholder.id])
  }

  public override func visit(_ node: MissingProofSyntax) -> SyntaxVisitorContinueKind {
    return handleMissingSyntax(node, additionalHandledNodes: [node.placeholder.id])
  }

  public override func visit(_ node: AlgorithmSyntax) -> SyntaxVisitorContinueKind {
    // pcal reports its checks only for an algorithm that matched the grammar.
    if !node.hasError {
      for diagnostic in plusCalDiagnostics(node, options: plusCalOptions) {
        addDiagnostic(diagnostic)
      }
    }
    return .visitChildren
  }

  public override func visit(_ node: ConfigFileSyntax) -> SyntaxVisitorContinueKind {
    // TLC reports its checks only for a file that matched the grammar.
    if !node.hasError {
      for diagnostic in configDiagnostics(node) {
        addDiagnostic(diagnostic)
      }
    }
    return .visitChildren
  }

  public override func visit(_ node: MissingStmtSyntax) -> SyntaxVisitorContinueKind {
    if !shouldSkip(node), let unexpected = node.unexpectedBeforePlaceholder,
      node.unexpectedAfterPlaceholder == nil, diagnoseRedundantSemicolons(unexpected)
    {
      return .skipChildren
    }
    return handleMissingSyntax(node, additionalHandledNodes: [node.placeholder.id])
  }

  public override func visit(_ node: MissingSyntax) -> SyntaxVisitorContinueKind {
    return handleMissingSyntax(node, additionalHandledNodes: [node.placeholder.id])
  }

  public override func visit(_ node: SourceFileSyntax) -> SyntaxVisitorContinueKind {
    if shouldSkip(node) {
      return .skipChildren
    }
    if let extraneous = node.unexpectedBetweenModuleAndEndOfFile, !extraneous.isEmpty {
      addDiagnostic(extraneous, ExtraneousTextAfterModule(extraneousText: extraneous), handledNodes: [extraneous.id])
    }
    return .visitChildren
  }
}
