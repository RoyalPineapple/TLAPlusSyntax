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
//===----------------------------------------------------------------------===//

// TLAPlusParser adaptation: Use a bounded stack for TLA+ module declarations and preserve a single EOF.

import TLAPlusSyntax

extension Parser {
  mutating func parseSourceFile() -> SourceFileSyntax {
    var children: [RawSyntax] = []
    if !atDelimiter(startingWith: 45), !at(.keyword, "MODULE"), !at(.endOfFile) {
      diagnose("unexpectedBeforeModule", "Unexpected source before the module header.")
      var preamble: [RawSyntax] = []
      var loopProgress = LoopProgressCondition()
      while !atModuleHeader, !at(.endOfFile), hasProgressed(&loopProgress) {
        preamble.append(consumeAnyToken())
      }
      children.append(RawSyntax(.unexpectedNodes, preamble))
    }

    if at(.endOfFile) {
      diagnoseMissing("missingModule", "Expected a module header.")
    } else {
      var module = parseModule()
      if !hasAbandonedParsing, at(.endOfFile) {
        // ModuleSyntax currently owns EOF so an edited module retains final trivia.
        module.append(consumeAnyToken())
        children.append(RawSyntax(.module, module))
        return SourceFileSyntax(children: children, diagnostics: diagnostics)
      }

      // An incomplete file can retain the parsed fields without inventing an
      // EOF for the module before the real source suffix.
      children.append(contentsOf: module)
      if !hasAbandonedParsing {
        if atModuleHeader {
          diagnose("extraModule", "Expected a single module in the file.")
        } else {
          diagnose("unexpectedAfterModule", "Unexpected source after the module terminator.")
        }
      }
    }

    if let remainder = consumeRemainingTokens() {
      children.append(remainder)
    }
    children.append(consumeAnyToken())
    return SourceFileSyntax(children: children, diagnostics: diagnostics)
  }

  /// Parse the fields before EOF in the shared module layout.
  mutating func parseModule(reusingDeclarations reuse: ModuleDeclarationReuse? = nil) -> [RawSyntax] {
    var modules = [parseModuleHeader()]
    var loopProgress = LoopProgressCondition()
    while !hasAbandonedParsing, !at(.endOfFile), hasProgressed(&loopProgress) {
      let index = modules.count - 1
      if atDelimiter(startingWith: 61) {
        let terminator = consumeAnyToken()
        let fields = modules.removeLast().fields(terminator: terminator)
        if index == 0 { return fields }
        modules[index - 1].declarations.append(RawSyntax(.module, fields))
      } else if atModuleHeader {
        guard modules.count < maximumNestingLevel else {
          abandonParsing("maximumNestingLevel", "Module nesting exceeds the parser limit.")
          break
        }
        modules.append(parseModuleHeader())
      } else if index == 0, let reuse, let declaration = reuseDeclaration(from: reuse) {
        modules[index].declarations.append(declaration)
      } else if let declaration = parseModuleDeclaration() {
        modules[index].declarations.append(declaration)
      }
    }

    if !hasAbandonedParsing {
      diagnoseMissing("missingModuleEnd", "Expected '===='.")
    }
    let missingTerminator = missingToken(.delimiter, "====")
    while modules.count > 1 {
      let fields = modules.removeLast().fields(terminator: missingTerminator)
      modules[modules.count - 1].declarations.append(RawSyntax(.module, fields))
    }
    return modules.removeLast().fields(terminator: missingTerminator)
  }

  private mutating func reuseDeclaration(from reuse: ModuleDeclarationReuse) -> RawSyntax? {
    let start = currentToken.offset - currentToken.leadingTrivia.count
    guard diagnostics.isEmpty, currentToken.diagnostics.isEmpty, let declaration = reuse.declarations[start] else { return nil }
    // The parser reached the declaration boundary in the new input. Restart the
    // lexer at the next token, whose leading trivia is outside this declaration.
    let end = start + declaration.totalLength.utf8Length
    var suffix = Lexer.tokenize(reuse.source, startingAt: end)
    currentToken = suffix.next() ?? suffix.peek()
    lexemes = suffix
    reuse.callback?(declaration)
    return declaration.raw
  }

  private mutating func parseModuleHeader() -> ModuleFrame {
    let openingDashes = expectDelimiter(startingWith: 45, spelling: "----", code: "missingModuleOpening")
    let moduleKeyword = expect(.keyword, "MODULE", diagnostic: "missingModuleKeyword")
    let name = expectModuleName()
    let closingDashes = expectDelimiter(startingWith: 45, spelling: "----", code: "missingModuleHeaderEnd")
    var module = ModuleFrame(header: [openingDashes, moduleKeyword, name, closingDashes])
    if at(.keyword, "EXTENDS") {
      module.declarations.append(parseIdentifierList(.extendsDeclaration))
    }
    return module
  }

  mutating func parseFragmentDeclaration(allowingExtends: Bool) -> RawSyntax? {
    if atModuleHeader { return RawSyntax(.module, parseModule()) }
    return parseModuleDeclaration(allowingExtends: allowingExtends)
  }

  private mutating func parseModuleDeclaration(allowingExtends: Bool = false) -> RawSyntax? {
    if atDelimiter(startingWith: 45) {
      return RawSyntax(.moduleSeparator, [consumeAnyToken()])
    }
    if at(.keyword, "VARIABLE") || at(.keyword, "VARIABLES") {
      return parseIdentifierList(.variablesDeclaration)
    }
    if atConstantsKeyword {
      return parseIdentifierList(.constantsDeclaration)
    }
    if at(.keyword, "RECURSIVE") {
      return parseRecursiveDeclaration()
    }
    if atUseOrHideKeyword {
      return parseUseOrHide()
    }
    if atAssumptionKeyword { return parseAssumptionDeclaration() }
    if at(.keyword, "LOCAL") { return parseLocalDeclaration() }
    if let definition = parseDefinition() {
      return definition
    }
    if atTheoremKeyword {
      return parseTheorem()
    }
    if at(.keyword, "EXTENDS") {
      if !allowingExtends {
        diagnose("misplacedExtends", "EXTENDS must precede the module declarations.")
      }
      return parseIdentifierList(.extendsDeclaration)
    }
    if at(.keyword) || at(.identifier) && peek().text == "[" {
      abandonParsing("unsupportedDeclaration", "This declaration is outside the supported grammar.")
    } else {
      abandonParsing("unexpectedModuleMember", "Expected a declaration or the module terminator.")
    }
    return nil
  }

  enum DefinitionTerminator {
    case none
    case embedded(TokenKind, String)
    case letBody

    func callAsFunction(_ token: Lexer.Lexeme) -> Bool {
      switch self {
      case .none: return false
      case .embedded(let kind, let spelling): return token.tokenKind == kind && token.text == spelling
      case .letBody: return token.text == "IN"
      }
    }
  }

  mutating func parseDefinition(stoppingBefore isTerminator: DefinitionTerminator = .none) -> RawSyntax? {
    guard !isTerminator(currentToken) else { return nil }
    if let definition = parseUnaryOperatorDefinition(stoppingBefore: isTerminator) { return definition }
    if let definition = parseInfixDefinition(stoppingBefore: isTerminator) { return definition }
    if atDefinitionStart || atOperatorParameterList { return parseOperatorDefinition(stoppingBefore: isTerminator) }
    if atFunctionDefinitionStart { return parseFunctionDefinition(stoppingBefore: isTerminator) }
    if at(.keyword, "INSTANCE") { return parseInstance(stoppingBefore: isTerminator) }
    return nil
  }

  mutating func parseLocalDeclaration(
    stoppingBefore isTerminator: DefinitionTerminator = .none, inProofDefinition: Bool = false
  ) -> RawSyntax {
    let local = consumeAnyToken()
    if inProofDefinition, at(.keyword, "INSTANCE") {
      diagnose("unexpectedUnnamedProofInstance", "Expected a named definition after LOCAL in the proof step.")
      return RawSyntax(.unexpectedNodes, [local, parseInstance(stoppingBefore: isTerminator)])
    }
    guard let declaration = parseDefinition(stoppingBefore: isTerminator) else {
      if inProofDefinition, atProofDefinitionBoundary || at(.keyword, "LOCAL") {
        diagnoseMissing("missingProofDefinition", "Expected a definition after LOCAL in the proof step.")
      } else {
        abandonParsing("unsupportedLocalDeclaration", "Expected a supported definition or INSTANCE after LOCAL.")
      }
      return RawSyntax(.unexpectedNodes, [local])
    }
    return RawSyntax(.localDeclaration, [local, declaration])
  }

  private mutating func parseAssumptionDeclaration(
    stoppingBefore isTerminator: DefinitionTerminator = .none
  ) -> RawSyntax {
    var fields = [consumeAnyToken()]
    if !isTerminator(currentToken), atDefinitionStart {
      fields.append(expectIdentifier())
      fields.append(consumeAnyToken())
    }
    fields.append(parseSequenceExpression(stoppingBefore: .definition(isTerminator)))
    return RawSyntax(.assumptionDeclaration, fields)
  }

  mutating func parseRecursiveDeclaration(
    after layoutColumn: Int = -1, stoppingBefore isTerminator: DefinitionTerminator = .none
  ) -> RawSyntax {
    var fields = [consumeAnyToken()]
    repeat {
      if isTerminator(currentToken) || currentToken.column <= layoutColumn || atDefinitionStart || atParameterizedDefinitionStart
        || atFunctionDefinitionStart || atInfixDefinitionStart || unaryOperatorDefinitionKind != nil
      {
        diagnoseMissing("missingIdentifier", "Expected a name in the RECURSIVE declaration.")
        fields.append(RawSyntax(.operatorSignature, [missingToken(.identifier)]))
        break
      }
      fields.append(parseOperatorDeclaration(wrappingBareName: true))
      guard let comma = consume(if: .punctuation, ",") else { break }
      fields.append(comma)
    } while true
    return RawSyntax(.recursiveDeclaration, fields)
  }

  private mutating func parseOperatorDeclaration(wrappingBareName: Bool = false) -> RawSyntax {
    if let symbolic = parseSymbolicOperatorSignature() { return symbolic }
    let name = expectIdentifier()
    guard let open = consume(if: .punctuation, "(") else {
      return wrappingBareName ? RawSyntax(.operatorSignature, [name]) : name
    }
    var fields = [name, open]
    repeat {
      fields.append(expect(.punctuation, "_", diagnostic: "missingOperatorPlaceholder"))
      guard let comma = consume(if: .punctuation, ",") else { break }
      fields.append(comma)
    } while true
    fields.append(expect(.punctuation, ")", diagnostic: "missingRightParen"))
    return RawSyntax(.operatorSignature, fields)
  }

  private mutating func parseTheorem() -> RawSyntax {
    var fields = [consumeAnyToken()]
    if atDefinitionStart {
      fields.append(expectIdentifier())
      fields.append(consumeAnyToken())
    }
    if atAssumeProveStart {
      fields.append(parseAssumeProve())
    } else {
      fields.append(parseSequenceExpression())
    }
    if !hasAbandonedParsing {
      if atTerminalProofStart {
        fields.append(parseTerminalProof())
      } else if atProofStepStart || at(.keyword, "PROOF") {
        fields.append(parseStructuredProof())
      }
    }
    return RawSyntax(.theoremDeclaration, fields)
  }

  /// ASSUME/PROVE is a statement production whose premises can introduce symbols.
  mutating func parseAssumeProve() -> RawSyntax {
    var frames: [(label: [RawSyntax], fields: [RawSyntax])] = [([], [consumeAnyToken()])]
    while true {
      if !hasAbandonedParsing, let start = nestedAssumeProveStart {
        if frames.count >= maximumNestingLevel {
          abandonParsing("maximumNestingLevel", "Nested ASSUME/PROVE premises exceed the parser limit.")
        } else {
          let label = start == .labeled ? [consumeAnyToken(), consumeAnyToken()] : []
          frames.append((label, [consumeAnyToken()]))
          continue
        }
      }

      let premise = parseAssumeProvePremise(nestingLevel: frames.count - 1)
      frames[frames.count - 1].fields.append(premise)

      // A comma starts the next premise of the current frame. When closing
      // an inner frame, resume here without consuming the parent's delimiter.
      while true {
        if !hasAbandonedParsing, let comma = consume(if: .punctuation, ",") {
          frames[frames.count - 1].fields.append(comma)
          break
        }
        let frame = frames.removeLast()
        let obligation = finishAssumeProve(frame.fields, nestingLevel: frames.count)
        guard !frames.isEmpty else { return obligation }
        let completed = frame.label.isEmpty ? obligation : RawSyntax(.expression(.labeled), frame.label + [obligation])
        frames[frames.count - 1].fields.append(completed)
      }
    }
  }

  private mutating func finishAssumeProve(_ premises: [RawSyntax], nestingLevel: Int) -> RawSyntax {
    var fields = premises
    if !hasAbandonedParsing, at(.keyword, "PROVE") || at(.keyword, "[]PROVE") {
      fields.append(consumeAnyToken())
      fields.append(
        parseSequenceExpression(
          stoppingBefore: nestingLevel > 0 ? .assumeProve : .none, nestingLevel: nestingLevel
        )
      )
    } else {
      if !hasAbandonedParsing {
        diagnoseMissing("missingProve", "Expected 'PROVE' after the assumptions.")
      }
      fields.append(missingToken(.keyword, "PROVE"))
      fields.append(RawSyntax(.expression(.missing), []))
    }
    return RawSyntax(.expression(.assumeProve), fields)
  }

  private mutating func parseAssumeProvePremise(nestingLevel: Int) -> RawSyntax {
    if hasAbandonedParsing { return RawSyntax(.expression(.missing), []) }
    if at(.keyword, "NEW") || newProofSymbolQualifier != nil {
      return parseNewProofSymbol(nestingLevel: nestingLevel)
    }
    return parseSequenceExpression(stoppingBefore: .assumeProve, nestingLevel: nestingLevel)
  }

  private enum NewProofSymbolRole: Equatable {
    case constant, variable, stateActionTemporal

    init?(qualifier: String) {
      switch qualifier {
      case "CONSTANT", "CONSTANTS": self = .constant
      case "VARIABLE", "VARIABLES": self = .variable
      case "STATE", "ACTION", "ACTIONS", "TEMPORAL", "TEMPORALS": self = .stateActionTemporal
      default: return nil
      }
    }
  }

  private var newProofSymbolQualifier: NewProofSymbolRole? {
    guard at(.keyword) || at(.identifier) else { return nil }
    return NewProofSymbolRole(qualifier: currentToken.text)
  }

  private mutating func parseNewProofSymbol(nestingLevel: Int) -> RawSyntax {
    var fields: [RawSyntax] = []
    if let new = consume(if: .keyword, "NEW") { fields.append(new) }
    let role: NewProofSymbolRole
    if let qualified = newProofSymbolQualifier {
      role = qualified
      // ACTIONS and TEMPORALS are category aliases here. Keep their source
      // spelling and normalize their token kind for the typed declaration.
      fields.append(RawSyntax(RawTokenSyntax(kind: .keyword, spelling: currentToken.spelling, leadingTrivia: currentToken.leadingTrivia)))
      _ = consumeAnyToken()
    } else {
      role = .constant
    }

    let symbol: RawSyntax
    if atDefinitionStart || atParameterizedDefinitionStart || atFunctionDefinitionStart {
      diagnoseMissing("missingIdentifier", "Expected a name in the proof declaration.")
      symbol = missingToken(.identifier)
    } else {
      let start = currentToken.offset
      symbol = parseOperatorDeclaration()
      if role == .variable && symbol.kind == .operatorSignature {
        recordDiagnostic(
          ParseDiagnostic(
            code: "invalidNewVariableSignature", message: "Expected a single identifier in the proof variable declaration.",
            range: start..<(currentToken.offset - currentToken.leadingTrivia.count)
          )
        )
      }
    }

    fields.append(symbol)
    if currentToken.isMembershipOperator {
      if role != .constant {
        diagnose("invalidNewSymbolDomain", "Only a constant declaration can have a membership domain.")
      } else if symbol.kind == .operatorSignature {
        diagnose("invalidNewSymbolDomain", "An operator signature cannot have a membership domain.")
      }
      fields.append(consumeAnyToken())
      fields.append(parseSequenceExpression(stoppingBefore: .assumeProve, nestingLevel: nestingLevel))
    }
    return RawSyntax(.newProofSymbol, fields)
  }

  private mutating func parseSymbolicOperatorSignature() -> RawSyntax? {
    switch Self.symbolicSignatureFixity(currentToken, followedBy: peek()) {
    case .prefix:
      let op = consumeAnyToken()
      return RawSyntax(.operatorSignature, [op, expect(.punctuation, "_", diagnostic: "missingOperatorPlaceholder")])
    case .infix:
      let left = consumeAnyToken()
      let op = consumeAnyToken()
      return RawSyntax(.operatorSignature, [left, op, expect(.punctuation, "_", diagnostic: "missingOperatorPlaceholder")])
    case .postfix:
      return RawSyntax(.operatorSignature, [consumeAnyToken(), consumeAnyToken()])
    case nil:
      guard let left = consume(if: .punctuation, "_") else { return nil }
      diagnoseMissing("missingSymbolicOperator", "Expected an infix or postfix operator after '_'.")
      return RawSyntax(.operatorSignature, [left, missingToken(.punctuation)])
    }
  }

  private static func symbolicSignatureFixity(_ first: Lexer.Lexeme, followedBy next: Lexer.Lexeme)
    -> OperatorSignatureSyntax.Fixity?
  {
    if first.tokenKind == .punctuation, first.text == "_" {
      if OperatorSignatureSyntax.acceptsOperator(next.text, kind: next.tokenKind, fixity: .postfix) { return .postfix }
      if OperatorSignatureSyntax.acceptsOperator(next.text, kind: next.tokenKind, fixity: .infix) { return .infix }
    } else if OperatorSignatureSyntax.acceptsOperator(first.text, kind: first.tokenKind, fixity: .prefix) {
      return .prefix
    }
    return nil
  }

  var atAssumeProveStart: Bool {
    at(.keyword, "ASSUME") || at(.keyword, "[]ASSUME")
  }

  private enum NestedAssumeProveStart { case bare, labeled }

  private var nestedAssumeProveStart: NestedAssumeProveStart? {
    if atAssumeProveStart { return .bare }
    guard at(.identifier), peek().isSpelled(.labelSeparator) else { return nil }
    var lookahead = lexemes
    _ = lookahead.next()
    guard let next = lookahead.next(), next.tokenKind == .keyword,
      next.text == "ASSUME" || next.text == "[]ASSUME"
    else { return nil }
    return .labeled
  }

  static func isAssumeProveSeparator(_ token: Lexer.Lexeme) -> Bool {
    token.tokenKind == .punctuation && token.text == ","
      || token.tokenKind == .keyword && (token.text == "PROVE" || token.text == "[]PROVE")
  }

  var atTerminalProofStart: Bool {
    isTerminalProofKeyword(currentToken) || at(.keyword, "PROOF") && isTerminalProofKeyword(peek())
  }

  private func isTerminalProofKeyword(_ token: Lexer.Lexeme) -> Bool {
    token.tokenKind == .keyword && ["BY", "OBVIOUS", "OMITTED"].contains(token.text)
  }

  mutating func parseTerminalProof() -> RawSyntax {
    var fields: [RawSyntax] = []
    if let proof = consume(if: .keyword, "PROOF") {
      fields.append(proof)
    }
    let isBy = at(.keyword, "BY")
    fields.append(consumeAnyToken())
    if isBy {
      if let only = consume(if: .keyword, "ONLY") {
        fields.append(only)
      }
      fields.append(parseProofUseBody())
    }
    return RawSyntax(.terminalProof, fields)
  }

  mutating func parseUseOrHide() -> RawSyntax {
    let allowsOnly = inNumberedProof && at(.keyword, "USE")
    var fields = [consumeAnyToken()]
    var unexpected: RawSyntax?
    if at(.keyword, "ONLY") {
      if allowsOnly {
        fields.append(consumeAnyToken())
      } else {
        diagnose("unexpectedOnly", "Unexpected 'ONLY' in this USE or HIDE declaration.")
        unexpected = RawSyntax(.unexpectedNodes, [consumeAnyToken()])
      }
    }
    let body = parseProofUseBody()
    fields.append(unexpected.map { RawSyntax(.proofUseBody, [$0] + body.children) } ?? body)
    return RawSyntax(.useOrHideDeclaration, fields)
  }

  /// As in SANY's UseOrHideOrBy, the optional fact list precedes a DEF list.
  mutating func parseProofUseBody() -> RawSyntax {
    var fields: [RawSyntax] = []
    if atProofUseBodyBoundary, !atProofStepReference {
      diagnoseMissing("missingProofUseBody", "Expected proof facts or a DEF list.")
    } else if !Self.isProofDefinitionKeyword(currentToken) {
      let facts = parseProofReferenceList(isDefinition: false)
      fields.append(RawSyntax(.proofFactList, facts))
    }
    if !hasAbandonedParsing, Self.isProofDefinitionKeyword(currentToken) {
      let keyword = consumeAnyToken()
      let definitions = parseProofReferenceList(isDefinition: true)
      fields.append(RawSyntax(.proofDefinitionList, [keyword] + definitions))
    }
    return RawSyntax(.proofUseBody, fields)
  }

  private mutating func parseProofReferenceList(isDefinition: Bool) -> [RawSyntax] {
    var fields: [RawSyntax] = []
    repeat {
      fields.append(parseProofReference(isDefinition: isDefinition))
      guard !hasAbandonedParsing, let comma = consume(if: .punctuation, ",") else { break }
      fields.append(comma)
    } while true
    return fields
  }

  private mutating func parseProofReference(isDefinition: Bool) -> RawSyntax {
    if (atProofUseBodyBoundary && !atProofStepReference) || Self.isProofListSeparator(currentToken) {
      if isDefinition {
        diagnoseMissing("missingProofDefinition", "Expected a definition reference.")
      } else {
        diagnoseMissing("missingProofFact", "Expected a proof fact.")
      }
      return RawSyntax(.expression(.missing), [])
    }
    if let keyword = consume(if: .keyword, "MODULE") {
      let name: RawSyntax
      if atProofUseBodyBoundary || Self.isProofListSeparator(currentToken) {
        diagnoseMissing("missingIdentifier", "Expected a module name.")
        name = missingToken(.identifier)
      } else {
        name = expectIdentifier()
      }
      return RawSyntax(.proofModuleReference, [keyword, name])
    }
    if atStandaloneProofOperator(isDefinition: isDefinition) {
      return RawSyntax(.proofOperatorReference, [consumeAnyToken()])
    }
    return parseSequenceExpression(stoppingBefore: .proofList, allowingProofOperators: true)
  }

  static func isProofListSeparator(_ token: Lexer.Lexeme) -> Bool {
    token.tokenKind == .punctuation && token.text == "," || isProofDefinitionKeyword(token)
  }

  private static func isProofDefinitionKeyword(_ token: Lexer.Lexeme) -> Bool {
    token.tokenKind == .keyword && ["DEF", "DEFS"].contains(token.text)
  }

  private var atProofUseBodyBoundary: Bool {
    if at(.keyword) {
      return atConstantsKeyword || atAssumptionKeyword || atTheoremKeyword || atProofStart || atUseOrHideKeyword
        || ["EXTENDS", "VARIABLE", "VARIABLES", "RECURSIVE", "INSTANCE", "LOCAL"].contains(currentToken.text)
    }
    return at(.endOfFile) || at(.delimiter) || atDefinitionStart || atParameterizedDefinitionStart
      || atProofStepStart
  }

  var atProofListOperatorReference: Bool {
    OperatorReferenceExprSyntax.acceptsStandaloneSymbol(currentToken.spelling, kind: currentToken.tokenKind)
  }

  private func atStandaloneProofOperator(isDefinition: Bool) -> Bool {
    guard atProofListOperatorReference else { return false }
    // A standalone prefix expression in a fact still requires its operand.
    if !isDefinition, !ProofOperatorReferenceSyntax.canStandAloneAsFact(currentToken.text) { return false }

    // Prefix and junction operators can also start a full expression.
    var lookahead = self
    guard let next = lookahead.lexemes.next() else { return false }
    lookahead.currentToken = next
    return lookahead.atProofUseBodyBoundary || Self.isProofListSeparator(next)
  }

  private mutating func parseOperatorDefinition(
    stoppingBefore isTerminator: DefinitionTerminator = .none
  ) -> RawSyntax {
    let name = expectIdentifier()
    var fields = [name] + parseOperatorParameters(stoppingBefore: isTerminator)
    if hasAbandonedParsing { return RawSyntax(.unexpectedNodes, fields) }
    fields.append(expect(.definingOperator, diagnostic: "missingDefiningOperator"))
    if at(.keyword, "INSTANCE") {
      return parseInstance(definitionHeader: fields, stoppingBefore: isTerminator)
    }
    fields.append(parseSequenceExpression(stoppingBefore: .definition(isTerminator)))
    return RawSyntax(.operatorDeclaration, fields)
  }

  /// Reuse selected module declarations inside a bounded embedded language region.
  package mutating func parseEmbeddedDefinition(stoppingBefore spelling: String, kind: TokenKind) -> RawSyntax? {
    guard !hasAbandonedParsing else { return nil }
    let isTerminator = DefinitionTerminator.embedded(kind, spelling)
    if at(.keyword, "RECURSIVE") { return parseRecursiveDeclaration(stoppingBefore: isTerminator) }
    if atAssumptionKeyword { return parseAssumptionDeclaration(stoppingBefore: isTerminator) }
    if at(.keyword, "LOCAL") { return parseLocalDeclaration(stoppingBefore: isTerminator) }
    return parseDefinition(stoppingBefore: isTerminator)
  }

  mutating func parseFragmentOperatorDefinition() -> RawSyntax? {
    if at(.endOfFile) {
      diagnoseMissing("missingOperatorDefinition", "Expected an operator definition.")
      return nil
    }
    guard at(.identifier) else {
      abandonParsing("expectedOperatorDefinition", "Expected a named operator definition.")
      return nil
    }
    let start = currentToken.offset
    let nameRange = start..<(start + currentToken.spelling.count)
    let declaration = parseOperatorDefinition()
    if declaration.kind == .instanceDeclaration {
      recordDiagnostic(
        ParseDiagnostic(
          code: "expectedOperatorDefinition",
          message: "Expected an operator definition with an expression body.",
          range: nameRange
        )
      )
      return RawSyntax(.unexpectedNodes, [declaration])
    }
    return declaration
  }

  /// Parse the parenthesized fields shared by module and LET operator definitions.
  mutating func parseOperatorParameters(
    stoppingBefore isTerminator: DefinitionTerminator = .none
  ) -> [RawSyntax] {
    guard let open = consume(if: .punctuation, "(") else { return [] }
    var fields = [open]
    repeat {
      // A definition on the next line is a recovery boundary for the parameter list.
      let startsDefinition = currentToken.leadingTrivia.contains { $0 == 10 || $0 == 13 }
        && (atDefinitionStart || atParameterizedDefinitionStart || atInfixDefinitionStart || unaryOperatorDefinitionKind != nil)
      if isTerminator(currentToken) || startsDefinition {
        diagnoseMissing("missingIdentifier", "Expected an operator parameter.")
        fields.append(missingToken(.identifier))
        break
      }
      fields.append(parseOperatorDeclaration())
      guard let comma = consume(if: .punctuation, ",") else { break }
      fields.append(comma)
    } while true
    fields.append(expect(.punctuation, ")", diagnostic: "missingRightParen"))
    return fields
  }

  private mutating func parseFunctionDefinition(
    stoppingBefore isTerminator: DefinitionTerminator = .none
  ) -> RawSyntax {
    var fields = [expectIdentifier(), consumeAnyToken()]
    repeat {
      let binding = parseBindingPrefix(after: -1, allowsMultipleNames: true, requiresDomain: true)
      // Before a missing bracket the domain can look like a definition head.
      // Keep definition heads on a later line as recovery boundaries.
      let domain = parseSequenceExpression(stoppingBefore: .functionDomain(isTerminator), recoveringFunctionDomain: true)
      fields.append(RawSyntax(.quantifierBinding, binding.fields + [domain]))
      guard !hasAbandonedParsing, let comma = consume(if: .punctuation, ",") else { break }
      fields.append(comma)
    } while true
    if hasAbandonedParsing {
      fields += [missingToken(.punctuation, "]"), missingToken(.punctuation, "=="), RawSyntax(.expression(.missing), [])]
    } else {
      fields.append(expect(.punctuation, "]", diagnostic: "missingRightBracket"))
      fields.append(expect(.definingOperator, diagnostic: "missingDefiningOperator"))
      fields.append(parseSequenceExpression(stoppingBefore: .definition(isTerminator)))
    }
    return RawSyntax(.functionDeclaration, fields)
  }

  private mutating func parseIdentifierList(_ kind: SyntaxKind) -> RawSyntax {
    var fields = [consumeAnyToken()]
    repeat {
      // A prefix keyword like DOMAIN can name an import before the next
      // operator declaration. Its unclassified token can resemble a unary head.
      if atDeclarationListDefinitionStart && !(kind == .extendsDeclaration && at(.keyword) && atModuleName) {
        diagnoseMissing("missingIdentifier", "Expected an identifier in the declaration list.")
        fields.append(missingToken(.identifier))
        break
      }
      let previous = currentToken
      let item: RawSyntax
      switch kind {
      case .extendsDeclaration: item = expectModuleName(preservingFollowingDeclaration: true)
      case .constantsDeclaration: item = parseOperatorDeclaration()
      default: item = expectIdentifier()
      }
      fields.append(item)
      if let comma = consume(if: .punctuation, ",") {
        fields.append(comma)
      } else {
        // Recover between plain names on a single line. Leave even an
        // incomplete parameterized or indexed head for the enclosing parser.
        guard kind == .variablesDeclaration || kind == .extendsDeclaration,
          previous.offset < currentToken.offset,
          at(.identifier), !currentToken.leadingTrivia.contains(where: { $0 == 10 || $0 == 13 }),
          !atOperatorParameterList, peek().text != "[", !atDeclarationListDefinitionStart,
          (kind == .extendsDeclaration || (try? IdentifierSyntax(validating: previous.text)) != nil),
          (try? IdentifierSyntax(validating: currentToken.text)) != nil
        else { break }
        fields.append(expect(.punctuation, ",", diagnostic: "missingComma"))
      }
    } while true
    return RawSyntax(kind, fields)
  }

  var atFollowingDeclarationList: Bool {
    guard at(.keyword, "VARIABLE") || at(.keyword, "VARIABLES") || atConstantsKeyword,
      currentToken.leadingTrivia.contains(where: { $0 == 10 || $0 == 13 }),
      peek().tokenKind == .identifier
    else { return false }
    var following = self
    _ = following.consumeAnyToken()
    // A name followed by a definition head still fills the module-name slot.
    return (try? IdentifierSyntax(validating: following.currentToken.text)) != nil
      && !following.atDeclarationListDefinitionStart
  }

  private var atDeclarationListDefinitionStart: Bool {
    atDefinitionStart || atParameterizedDefinitionStart || atFunctionDefinitionStart
      || atInfixDefinitionStart || unaryOperatorDefinitionKind != nil
  }

  var atDefinitionStart: Bool {
    guard at(.identifier) else { return false }
    return peek().isSpelled(.definingOperator)
  }

  private var atOperatorParameterList: Bool {
    at(.identifier) && peek().text == "("
  }

  /// Distinguish a declaration from a call when recovering a missing operand.
  var atParameterizedDefinitionStart: Bool {
    guard atOperatorParameterList else { return false }
    var lookahead = lexemes
    _ = lookahead.next()
    repeat {
      guard let parameter = lookahead.next() else { return false }
      if parameter.tokenKind == .identifier {
        let next = lookahead.peek()
        if next.tokenKind == .punctuation, next.text == "(" {
          _ = lookahead.next()
          guard skipOperatorPlaceholders(in: &lookahead) else { return false }
        }
      } else {
        switch Self.symbolicSignatureFixity(parameter, followedBy: lookahead.peek()) {
        case .infix:
          _ = lookahead.next()
          skipSymbolicPlaceholder(in: &lookahead)
        case .prefix:
          skipSymbolicPlaceholder(in: &lookahead)
        case .postfix:
          _ = lookahead.next()
        case nil:
          return false
        }
      }
      guard let separator = lookahead.next(), separator.tokenKind == .punctuation else { return false }
      if separator.text == ")" {
        return lookahead.peek().isSpelled(.definingOperator)
      }
      guard separator.text == "," else { return false }
    } while true
  }

  private func skipSymbolicPlaceholder(in lookahead: inout Lexer.LexemeSequence) {
    // A missing placeholder still identifies the head once ')' and '==' follow.
    let next = lookahead.peek()
    if next.tokenKind == .punctuation, next.text == "_" { _ = lookahead.next() }
  }

  private func skipOperatorPlaceholders(in lookahead: inout Lexer.LexemeSequence) -> Bool {
    repeat {
      guard let placeholder = lookahead.next(), placeholder.tokenKind == .punctuation, placeholder.text == "_",
        let separator = lookahead.next(), separator.tokenKind == .punctuation
      else { return false }
      if separator.text == ")" { return true }
      guard separator.text == "," else { return false }
    } while true
  }

  var atConstantsKeyword: Bool {
    at(.keyword, "CONSTANT") || at(.keyword, "CONSTANTS")
  }

  var atAssumptionKeyword: Bool {
    at(.keyword, "ASSUME") || at(.keyword, "ASSUMPTION") || at(.keyword, "AXIOM")
  }

  var atUseOrHideKeyword: Bool {
    at(.keyword, "USE") || at(.keyword, "HIDE")
  }

  var atTheoremKeyword: Bool {
    at(.keyword) && ["THEOREM", "LEMMA", "COROLLARY", "PROPOSITION"].contains(currentToken.text)
  }

  var atProofStart: Bool {
    if at(.keyword) { return ["PROOF", "BY", "OBVIOUS", "OMITTED"].contains(currentToken.text) }
    return atProofStepStart
  }

  /// Numerals and relative levels are contiguous within a proof step marker.
  var atProofStepStart: Bool {
    guard at(.punctuation, "<") else { return false }
    var lookahead = lexemes
    guard let level = lookahead.next(), level.leadingTrivia.isEmpty else { return false }
    let close = lookahead.peek()
    guard close.tokenKind == .punctuation, close.text == ">", close.leadingTrivia.isEmpty else { return false }
    if level.tokenKind == .integer { return ProofStepReferenceExprSyntax.isDecimalSpelling(level.spelling) }
    return level.tokenKind == .punctuation && ["*", "+"].contains(level.text)
  }

  private var atFunctionDefinitionStart: Bool {
    guard at(.identifier), peek().text == "[" else { return false }
    var lookahead = lexemes
    _ = lookahead.next()
    guard let binder = lookahead.next() else { return false }
    if binder.tupleOpening != nil { return true }
    guard binder.tokenKind == .identifier, let separator = lookahead.next() else { return false }
    return separator.tokenKind == .punctuation
      && (separator.text == "," || ExprSyntax.Operator(spelling: separator.text) == .member)
  }

  private var atModuleHeader: Bool {
    currentToken.startsModuleHeader(followedBy: peek())
  }

  private func atDelimiter(startingWith byte: UInt8) -> Bool {
    at(.delimiter) && currentToken.spelling.first == byte
  }

  private mutating func expectDelimiter(startingWith byte: UInt8, spelling: String, code: String) -> RawSyntax {
    if atDelimiter(startingWith: byte) {
      return consumeAnyToken()
    }
    diagnoseMissing(code, "Expected '\(spelling)'.")
    return missingToken(.delimiter, spelling)
  }
}

private struct ModuleFrame {
  let header: [RawSyntax]
  var declarations: [RawSyntax] = []

  func fields(terminator: RawSyntax) -> [RawSyntax] {
    header + [RawSyntax(.declarationList, declarations), terminator]
  }
}
