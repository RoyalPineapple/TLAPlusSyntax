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
@_spi(RawSyntax) public import TLAPlusSyntax
#else
@_spi(RawSyntax) import TLAPlusSyntax
#endif

/// A rewriter that performs a "basic" format of the passed tree.
///
/// The base implementation is primarily aimed at adding whitespace where
/// required such that re-parsing the tree's description results in the same
/// tree. But it also makes an attempt at adding in formatting, eg. splitting
/// lines where obvious and some basic indentation at nesting levels.
///
/// In TLA+ indentation is part of the grammar: the items of a conjunction or
/// disjunction list are the bullets aligned in one column. The format puts
/// every bullet of a list on its own line at one indentation level, and
/// indents everything inside an item further, so the lists it produces parse
/// back to the same tree.
///
/// Any subclasses *must* return the same node type as given.
open class BasicFormat: SyntaxRewriter {
  /// How much indentation should be added at a new indentation level.
  public let indentationWidth: Trivia

  /// As we reach a new indentation level, its indentation will be added to the
  /// stack. As we exit that indentation level, the indentation will be popped.
  /// `isUserDefined` is `true` if the indentation was inferred from something
  /// the user provided manually instead of being inferred from the nesting
  /// level.
  public var indentationStack: [(indentation: Trivia, isUserDefined: Bool)]

  /// The trivia by which tokens should currently be indented.
  public var currentIndentationLevel: Trivia {
    // `decreaseIndentationLevel` guarantees that there is always one item on the stack.
    return indentationStack.last!.indentation
  }

  /// For every token that is being put on a new line but did not have
  /// user-specified indentation, the generated indentation.
  ///
  /// This is used as a reference-point to indent user-indented code.
  private var anchorPoints: [TokenSyntax: Trivia] = [:]

  /// For every junction list whose first bullet starts a line, that bullet's
  /// indentation.
  ///
  /// TLA+ reads a conjunction or disjunction list by the columns of its
  /// bullets, so every later bullet that starts a line gets exactly this
  /// indentation. Keeping user indentation relative to an anchor point, as
  /// for other tokens, would change the meaning when the first bullet moves.
  private var junctionBulletIndentation: [SyntaxIdentifier: Trivia] = [:]

  /// The column, in SANY's measure, where the next formatted token's leading
  /// trivia starts. A list whose first bullet stays after the token before it
  /// takes this column for its bullets.
  private var outputColumn = 0

  /// The same column in the text being formatted.
  private var inputColumn = 0

  /// First bullets that stayed on their line but changed column in the last
  /// pass, and first bullets that go on a new line because of that. Lines the
  /// author indented under such a bullet keep their columns, so a bullet that
  /// moves would regroup them; `formatted()` formats again with the bullet on
  /// its own line.
  var movedInlineBullets: Set<SyntaxIdentifier> = []
  var bulletsOnNewLine: Set<SyntaxIdentifier> = []

  /// The previously visited token. This is faster than accessing
  /// `token.previousToken` inside `visit(_:TokenSyntax)`. `nil` if no token has
  /// been visited yet.
  private var previousToken: TokenSyntax? = nil

  public init(
    indentationWidth: Trivia? = nil,
    initialIndentation: Trivia = [],
    viewMode: SyntaxTreeViewMode = .sourceAccurate
  ) {
    // Default to 4 spaces if no indentation was passed.
    // In the future, we could consider inferring the indentation width from the
    // source file to format in case it is already partially formatted.
    self.indentationWidth = indentationWidth ?? .spaces(4)
    self.indentationStack = [(indentation: initialIndentation, isUserDefined: false)]
    super.init(viewMode: viewMode)
  }

  /// Clears all stateful data from this `BasicFormat`.
  ///
  /// This needs to be called between multiple `rewrite` calls to a syntax tree.
  func reset() {
    indentationStack = [indentationStack.first!]
    anchorPoints = [:]
    junctionBulletIndentation = [:]
    outputColumn = 0
    inputColumn = 0
    movedInlineBullets = []
    previousToken = nil
  }

  // MARK: - Updating indentation level

  public func increaseIndentationLevel(to userDefinedIndentation: Trivia? = nil) {
    if let userDefinedIndentation {
      indentationStack.append((indentation: userDefinedIndentation, isUserDefined: true))
    } else {
      indentationStack.append((indentation: currentIndentationLevel + indentationWidth, isUserDefined: false))
    }
  }

  public func decreaseIndentationLevel() {
    if indentationStack.count == 1 {
      assertionFailure("Popping more indentation levels than have been pushed")
      return
    }
    indentationStack.removeLast()
  }

  open override func visit(_ node: UnexpectedNodesSyntax) -> UnexpectedNodesSyntax {
    // Do not perform any formatting on unexpected nodes, the result won't make any
    // sense as we rely on layout nodes to know what formatting to perform.
    return node
  }

  open override func visitPre(_ node: Syntax) {
    if requiresIndent(node) {
      // A leading bullet sets the column of its list. Inferring the same
      // indentation for enclosing expressions would collapse distinct levels.
      if let firstToken = node.firstToken(viewMode: viewMode),
        !isJunctionBullet(firstToken) || node.kind == .conjunctionItemList || node.kind == .disjunctionItemList,
        let tokenIndentation = firstToken.leadingTrivia.indentation(isOnNewline: false),
        !tokenIndentation.isEmpty
      {
        // Match the indentation applied to the first token in visit(_:).
        // Its existing spaces already include any enclosing junction columns.
        increaseIndentationLevel(to: anchorPointIndentation(for: firstToken) + tokenIndentation)
      } else {
        increaseIndentationLevel()
      }
    }
  }

  open override func visitPost(_ node: Syntax) {
    if requiresIndent(node) {
      decreaseIndentationLevel()
    }
  }

  // MARK: - Helper functions

  private func isJunctionBullet(_ token: TokenSyntax) -> Bool {
    switch token.tokenKind {
    case .conjunctionBullet, .disjunctionBullet:
      return true
    default:
      return false
    }
  }

  /// Whether `token` is the first bullet of a junction list written on the
  /// line of the token before it.
  private func staysOnLine(firstBullet token: TokenSyntax, after previous: TokenSyntax) -> Bool {
    guard isJunctionBullet(token), !bulletsOnNewLine.contains(token.id), let item = token.parent, let list = item.parent,
      list.children(viewMode: viewMode).first?.id == item.id
    else {
      return false
    }
    return !token.leadingTrivia.contains(where: \.isNewline) && !previous.trailingTrivia.contains(where: \.isNewline)
  }

  private func childrenSeparatedByNewline(_ node: Syntax) -> Bool {
    switch node.kind {
    case .conjunctionItemList:
      return true
    case .definitionList:
      return true
    case .disjunctionItemList:
      return true
    case .proofStepList:
      return true
    case .unitList:
      return true
    default:
      return false
    }
  }

  /// Whether `token` is the last token of a conjunction or disjunction list.
  private func endsJunctionList(_ token: TokenSyntax) -> Bool {
    var ancestor = Syntax(token)
    while let parent = ancestor.parent, parent.lastToken(viewMode: viewMode) == token {
      if parent.is(ConjunctionExprSyntax.self) || parent.is(DisjunctionExprSyntax.self) {
        return true
      }
      ancestor = parent
    }
    return false
  }

  /// Whether `token` closes a bracket or separates list elements, so it
  /// cannot continue the expression before it.
  private func closesBracket(_ token: TokenSyntax) -> Bool {
    switch token.tokenKind {
    case .comma, .rightAngle, .rightAngleUnderscore, .rightBrace, .rightParen, .rightSquare, .rightSquareUnderscore:
      return true
    default:
      return false
    }
  }

  /// Find the indentation of the nearest ancestor whose first token is an
  /// anchor point (see `anchorPoints`).
  private func anchorPointIndentation(for token: TokenSyntax) -> Trivia {
    var ancestor: Syntax = Syntax(token)
    while let parent = ancestor.parent {
      ancestor = parent
      if let firstToken = parent.firstToken(viewMode: viewMode),
        let anchorPointIndentation = anchorPoints[firstToken]
      {
        return anchorPointIndentation
      }
    }
    return Trivia()
  }

  // MARK: - Customization points

  /// If we are formatting a subtree and the line that the initial token occurs on is indented,
  /// use that line indentation for the first token in the subtree to format.
  ///
  /// For example, when formatting only the code block in the following,
  /// then the opening `{` should be indented by four spaces.
  /// ```
  ///     func test() {
  ///         print(1)
  ///     }
  /// ```
  open var inferInitialTokenIndentation: Bool { true }

  /// Whether a leading newline on `token` should be added.
  open func requiresIndent(_ node: some SyntaxProtocol) -> Bool {
    guard let keyPath = node.keyPathInParent else {
      return false
    }
    switch keyPath {
    case \CaseExprSyntax.arms:
      return true
    case \ConjunctionExprSyntax.items:
      return true
    case \ConjunctionItemSyntax.expression:
      return true
    case \DefineStepSyntax.definitions:
      return true
    case \DisjunctionExprSyntax.items:
      return true
    case \DisjunctionItemSyntax.expression:
      return true
    case \LetExprSyntax.definitions:
      return true
    case \ProofStepSyntax.proof:
      return true
    case \TheoremDeclSyntax.proof:
      return true
    default:
      return false
    }
  }

  open func requiresNewline(between first: TokenSyntax?, and second: TokenSyntax?) -> Bool {
    if let first, let second, !isJunctionBullet(first), staysOnLine(firstBullet: second, after: first) {
      // `Init == /\ x = 0`: a list may start after the token before it, and
      // its later bullets then line up under this one.
      return false
    }
    if let first, let second, isJunctionBullet(first), isJunctionBullet(second),
      let junction = second.parent?.parent?.parent, junction.parent?.id == first.parent?.id
    {
      // A junction list that is a whole item of another starts on its
      // bullet's line: `\/ /\ a`. When the inner list is only the start of
      // the item, as in `/\ /\ a /\ b => c`, it goes on its own line, so
      // that the token after it can start a line between the two bullet
      // columns.
      return false
    }
    if let second {
      var ancestor: Syntax = Syntax(second)
      while let parent = ancestor.parent {
        ancestor = parent
        if ancestor.position != second.position || ancestor.firstToken(viewMode: viewMode) != second {
          break
        }
        if let ancestorsParent = ancestor.parent, childrenSeparatedByNewline(ancestorsParent) {
          return true
        }
        switch ancestor.keyPathInParent {
        case \ModuleDeclSyntax.extendsClause,
          \ProofStepSyntax.proof,
          \TheoremDeclSyntax.proof:
          return true
        default:
          break
        }
      }
    }

    if let first, let second, endsJunctionList(first), !closesBracket(second) {
      // A token that could continue the last item of a junction list must
      // start a new line left of the bullets, or it joins that item.
      return true
    }

    switch (first?.tokenKind, second?.tokenKind) {
    case (_, .moduleEnd):
      return true
    default:
      return false
    }
  }

  open func requiresWhitespace(between first: TokenSyntax?, and second: TokenSyntax?) -> Bool {
    // pcal locates the literal marker --algorithm or --fair in module text.
    if first?.keyPathInParent == \AlgorithmSyntax.dashes { return false }
    switch (first?.tokenKind, second?.tokenKind) {
    case (.bang, _),  // A!B, [f EXCEPT !.a = 1]
      (.endOfFile, _),
      (.keyword(.SF_), _),  // SF_vars(A)
      (.keyword(.WF_), _),  // WF_vars(A)
      (.leftAngle, _),  // <<a, b>>
      (.leftBrace, _),  // {a, b}
      (.leftParen, _),
      (.leftSquare, _),
      (.period, _),  // r.field
      (.rightAngleUnderscore, _),  // <<A>>_vars
      (.rightSquareUnderscore, _),  // [A]_vars
      (_, .comma),
      (_, .endOfFile),
      (_, .period),
      (_, .postfixOperator),  // x'
      (_, .rightAngle),
      (_, .rightAngleUnderscore),
      (_, .rightBrace),
      (_, .rightParen),
      (_, .rightSquare),
      (_, .rightSquareUnderscore),
      (_, nil),
      (nil, _):
      return false
    case (_, .bang):
      // A!B, but [f EXCEPT !.a = 1, !.b = 2].
      if second?.keyPathInParent == \IdPrefixElementSyntax.bang {
        return false
      }
    case (.prefixOperator("[]"), .prefixOperator("<>")), (.prefixOperator("<>"), .prefixOperator("[]")):
      // `[]<>P` and `<>[]P`, as TLA+ writes them.
      return false
    case (.infixOperator(".."), _), (_, .infixOperator("..")):
      // `1..N`, as TLA+ writes ranges.
      return false
    case (.prefixOperator(let text), _):
      // `~x`, `[]P`, `-x`; but `ENABLED A`, `SUBSET S`, and `- -x`, where
      // `--x` would lex as another operator.
      if text.first?.isLetter ?? false {
        return true
      }
      guard let next = second?.text.first else {
        return false
      }
      return !(next.isLetter || next.isNumber || "_({[\"".contains(next))
    case (_, .leftParen):
      switch second?.keyPathInParent {
      case \ArgumentClauseSyntax.leftParen,  // F(x)
        \ArityClauseSyntax.leftParen,  // F(_)
        \FairnessExprSyntax.leftParen,  // WF_vars(A)
        \ParameterClauseSyntax.leftParen:  // F(x) == ...
        return false
      default:
        break
      }
    case (_, .leftSquare):
      switch second?.keyPathInParent {
      case \FunctionApplicationExprSyntax.leftSquare,  // f[x]
        \FunctionDeclSyntax.leftSquare:  // f[x \in S] == ...
        return false
      default:
        break
      }
    default:
      break
    }

    return true
  }

  /// Whether the formatter should consider this token as being mutable.
  /// This allows the diagnostic generator to only assume that missing nodes
  /// will be mutated. Thus, if two tokens need to be separated by a space, it
  /// will not be assumed that the space is added to an immutable previous node.
  open func isMutable(_ token: TokenSyntax) -> Bool {
    return true
  }

  /// Change the text of a token during formatting.
  ///
  /// This allows formats to e.g. replace missing tokens by placeholder tokens.
  ///
  /// - Parameter token: The token whose text should be changed
  /// - Returns: The new text or `nil` if the text should not be changed
  open func transformTokenText(_ token: TokenSyntax) -> String? {
    return nil
  }

  /// Change the presence of a token during formatting.
  ///
  /// This allows formats to e.g. replace missing tokens by placeholder tokens.
  ///
  /// - Parameter token: The token whose presence should be changed
  /// - Returns: The new presence or `nil` if the presence should not be changed
  open func transformTokenPresence(_ token: TokenSyntax) -> SourcePresence? {
    return nil
  }

  // MARK: - Formatting a token

  open override func visit(_ token: TokenSyntax) -> TokenSyntax {
    defer {
      self.previousToken = token
    }
    let isInitialToken = self.previousToken == nil
    let previousToken = self.previousToken ?? token.previousToken(viewMode: viewMode)
    let nextToken = token.nextToken(viewMode: viewMode)
    let transformedTokenText = self.transformTokenText(token)
    let transformedTokenPresence = self.transformTokenPresence(token)

    /// In addition to existing trivia of `previousToken`, also considers
    /// `previousToken` as ending with whitespace if it and `token` should be
    /// separated by whitespace.
    /// It does not consider whether a newline should be added between
    /// `previousToken` and the `token` because that newline should be added to
    /// the next token's trailing trivia.
    lazy var previousTokenWillEndWithWhitespace: Bool = {
      guard let previousToken = previousToken else {
        return false
      }
      return previousToken.trailingTrivia.endsWithWhitespace
        || (requiresWhitespace(between: previousToken, and: token) && isMutable(previousToken))
    }()

    /// This method does not consider any possible mutations to `previousToken`
    /// because newlines should be added to the next token's leading trivia.
    let previousTokenWillEndWithNewline: Bool = {
      guard let previousToken = previousToken else {
        // Assume that the start of the tree is equivalent to a newline so we
        // don't add a leading newline to the file.
        return true
      }
      return previousToken.trailingTrivia.endsWithNewline
    }()

    /// Also considers `nextToken` as starting with a whitespace if a newline
    /// should be added to it. It does not check whether `token` and `nextToken`
    /// should be separated by whitespace because the whitespace should be added
    /// to the `token`’s leading trivia.
    lazy var nextTokenWillStartWithWhitespace: Bool = {
      guard let nextToken = nextToken else {
        return false
      }
      return nextToken.leadingTrivia.startsWithWhitespace
        || (requiresNewline(between: token, and: nextToken) && isMutable(nextToken))
    }()

    /// Also considers `nextToken` as starting with a leading newline if `token`
    /// and `nextToken` should be separated by a newline.
    let nextTokenWillStartWithNewline: Bool = {
      guard let nextToken = nextToken else {
        return false
      }
      if nextToken.leadingTrivia.startsWithNewline {
        return true
      }
      if nextToken.leadingTrivia.isEmpty {
        if nextToken.text.first?.isNewline ?? false {
          return true
        }
        if nextToken.text.isEmpty && nextToken.trailingTrivia.startsWithNewline {
          return true
        }
      }
      if requiresNewline(between: token, and: nextToken),
        isMutable(nextToken),
        !token.trailingTrivia.endsWithNewline
      {
        return true
      }
      return false
    }()

    var leadingTrivia = token.leadingTrivia
    var trailingTrivia = token.trailingTrivia

    /// This token's trailing trivia + any spaces or tabs at the start of the
    /// next token's leading trivia.
    let combinedTrailingTrivia: Trivia = {
      let nextTokenLeadingWhitespace = nextToken?.leadingTrivia.prefix(while: { $0.isSpaceOrTab }) ?? []
      return trailingTrivia + Trivia(pieces: nextTokenLeadingWhitespace)
    }()

    /// Whether the leading trivia of the token is followed by a newline.
    let leadingTriviaIsFollowedByNewline: Bool = {
      if (transformedTokenText ?? token.text).isEmpty && token.trailingTrivia.startsWithNewline {
        return true
      } else if token.text.first?.isNewline ?? false {
        return true
      } else if (transformedTokenText ?? token.text).isEmpty && token.trailingTrivia.isEmpty
        && nextTokenWillStartWithNewline
      {
        return true
      } else {
        return false
      }
    }()

    if requiresNewline(between: previousToken, and: token) {
      // Add a leading newline if the token requires it unless
      //  - it already starts with a newline or
      //  - the previous token ends with a newline
      if !leadingTrivia.startsWithNewline && !previousTokenWillEndWithNewline {
        // Add a leading newline if the token requires it and
        //  - it doesn't already start with a newline and
        //  - the previous token didn't end with a newline
        leadingTrivia = .newline + leadingTrivia
      }
    } else if requiresWhitespace(between: previousToken, and: token) {
      // Add a leading space if the token requires it unless
      //  - it already starts with a whitespace or
      //  - the previous token ends with a whitespace after the rewrite
      if !leadingTrivia.startsWithWhitespace && !previousTokenWillEndWithWhitespace {
        leadingTrivia += .space
      }
    }

    let startsLine = previousTokenWillEndWithNewline || leadingTrivia.contains(where: \.isNewline)
    let endsJunctionListOnNewLine =
      startsLine && previousToken.map { endsJunctionList($0) } == true && !closesBracket(token)
    if leadingTrivia.indentation(isOnNewline: isInitialToken || previousTokenWillEndWithNewline) == [] {
      // Record anchors before clearing any columns below. An already
      // indented bullet must not add its indentation again on the next pass.
      anchorPoints[token] = currentIndentationLevel
    }

    if startsLine && isJunctionBullet(token) || endsJunctionListOnNewLine {
      // Bullet columns decide which junction list a bullet belongs to, and the
      // column of a token after a junction list decides whether it continues
      // the last item. They are not the user's to keep: they get indented by
      // nesting level below, and later bullets of a list line up with its
      // first.
      leadingTrivia = leadingTrivia.replacingIndentation(with: [])
    }

    if inferInitialTokenIndentation
      && isInitialToken
      && token.presence == .present
    {
      let indentationOfLine = token.indentationOfLine
      if token.leadingTrivia.pieces.suffix(indentationOfLine.pieces.count) != indentationOfLine.pieces {
        leadingTrivia += indentationOfLine
      }
    }

    // Add a trailing space to the token unless
    //  - it already ends with a whitespace or
    //  - the next token will start starts with a newline after the rewrite
    //    because newlines should be preferred to spaces as a whitespace
    if requiresWhitespace(between: token, and: nextToken)
      && !trailingTrivia.endsWithWhitespace
      && !nextTokenWillStartWithWhitespace
    {
      trailingTrivia += .space
    }

    let leadingTriviaIndentation: Trivia
    let trailingTriviaIndentation: Trivia

    // If the trivia contains user-defined indentation, find their anchor point
    // and indent the token relative to that anchor point.
    if leadingTrivia.containsIndentation(isOnNewline: previousTokenWillEndWithNewline) {
      leadingTriviaIndentation = anchorPointIndentation(for: token)
    } else if isInitialToken {
      // Nothing precedes the first token to nest under. A TLA+ junction list
      // indents its own bullets, so without this a formatted junction would
      // start indented.
      leadingTriviaIndentation = indentationStack.first!.indentation
    } else {
      leadingTriviaIndentation = currentIndentationLevel
    }
    if combinedTrailingTrivia.containsIndentation(isOnNewline: previousTokenWillEndWithNewline) {
      trailingTriviaIndentation = anchorPointIndentation(for: token)
    } else {
      trailingTriviaIndentation = currentIndentationLevel
    }

    leadingTrivia = leadingTrivia.indented(
      indentation: leadingTriviaIndentation,
      isOnNewline: previousTokenWillEndWithNewline
    )
    trailingTrivia = trailingTrivia.indented(
      indentation: trailingTriviaIndentation,
      isOnNewline: false,
      // Don't add indentation to the last newline.
      // Its indentation will be added to the next token's leading trivia, which
      // might have a different indentation scope than this token (in particular
      // if this token is a closing brace).
      addIndentationAfterLastNewline: false
    )

    leadingTrivia = leadingTrivia.trimmingTrailingWhitespaceBeforeNewline(
      isBeforeNewline: leadingTriviaIsFollowedByNewline
    )
    trailingTrivia = trailingTrivia.trimmingTrailingWhitespaceBeforeNewline(
      isBeforeNewline: nextTokenWillStartWithNewline
    )

    // Columns that decide the parse are not the user's to keep.
    if endsJunctionListOnNewLine {
      // An operator to the right of a completed list would instead belong
      // to its last item. A user-indented list can be closer to the margin
      // than the enclosing expression's generated indentation.
      var indentation = currentIndentationLevel
      if let previousToken {
        var node = Syntax(previousToken)
        while let parent = node.parent, parent.lastToken(viewMode: viewMode) == previousToken {
          if let limit = junctionBulletIndentation[parent.id], limit.indentationColumn < indentation.indentationColumn {
            indentation = limit
          }
          node = parent
        }
      }
      leadingTrivia = leadingTrivia.replacingIndentation(with: indentation)
    }
    if isJunctionBullet(token), let item = token.parent, let list = item.parent {
      if list.children(viewMode: viewMode).first?.id == item.id {
        if startsLine {
          let indentation = isInitialToken ? indentationStack.first!.indentation : currentIndentationLevel
          leadingTrivia = leadingTrivia.replacingIndentation(with: indentation)
          junctionBulletIndentation[list.id] = indentation
        } else {
          // `\/ /\ a` or `ELSE /\ a`: the later bullets line up under this
          // one, and the items' own lines nest below its column.
          let column = Trivia.spaces(Self.column(after: leadingTrivia.description, from: outputColumn))
          if column.indentationColumn != Self.column(after: token.leadingTrivia.description, from: inputColumn),
            let previousToken, !isJunctionBullet(previousToken), staysOnLine(firstBullet: token, after: previousToken)
          {
            movedInlineBullets.insert(token.id)
          }
          junctionBulletIndentation[list.id] = column
          if requiresIndent(list) {
            indentationStack[indentationStack.count - 1] = (indentation: column, isUserDefined: true)
          }
        }
      } else if startsLine, let indentation = junctionBulletIndentation[list.id] {
        leadingTrivia = leadingTrivia.replacingIndentation(with: indentation)
      }
    }

    var result = token.detached
    if leadingTrivia != result.leadingTrivia {
      result = result.with(\.leadingTrivia, leadingTrivia)
    }
    if trailingTrivia != result.trailingTrivia {
      result = result.with(\.trailingTrivia, trailingTrivia)
    }
    if let transformedTokenText {
      let newKind = TokenKind.fromRaw(kind: token.tokenKind.decomposeToRaw().rawKind, text: transformedTokenText)
      result = result.with(\.tokenKind, newKind).with(\.presence, .present)
    }
    if let transformedTokenPresence {
      result = result.with(\.presence, transformedTokenPresence)
    }
    outputColumn = Self.column(after: result.description, from: outputColumn)
    inputColumn = Self.column(after: token.description, from: inputColumn)
    return result
  }
}

extension BasicFormat {
  /// The column after `text` when it starts at `column`. SANY counts UTF-16
  /// units and tabs to the next eight-column stop.
  static func column(after text: String, from column: Int) -> Int {
    var column = column
    for character in text {
      if character.isNewline {
        column = 0
      } else if character == "\t" {
        column = (column / 8 + 1) * 8
      } else {
        column += character.utf16.count
      }
    }
    return column
  }
}

extension Trivia {
  /// SANY counts tabs to the next eight-column stop.
  var indentationColumn: Int {
    var column = 0
    for piece in pieces {
      switch piece {
      case .spaces(let count): column += count
      case .tabs(let count): column = (column / 8 + count) * 8
      default: break
      }
    }
    return column
  }
}

fileprivate extension Trivia {
  /// The spaces and tabs at the end of this trivia, which indent the token
  /// that follows it when the trivia ends a line.
  var indentationBeforeToken: Trivia {
    Trivia(pieces: Array(pieces.reversed().prefix(while: \.isSpaceOrTab).reversed()))
  }

  /// This trivia with its trailing spaces and tabs replaced by `indentation`.
  ///
  /// The token then starts at the column `indentation` gives, so a block
  /// comment on the token's line moves to a line of its own.
  func replacingIndentation(with indentation: Trivia) -> Trivia {
    var kept = Array(pieces.reversed().drop(while: \.isSpaceOrTab).reversed())
    if let lastNewline = kept.lastIndex(where: \.isNewline), kept[(lastNewline + 1)...].contains(where: { !$0.isWhitespace }) {
      kept.append(.newlines(1))
    }
    return Trivia(pieces: kept + indentation.pieces)
  }
}
