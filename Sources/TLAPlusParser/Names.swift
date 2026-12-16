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
// Adapted for TLAPlusSyntax from swift-syntax 604.0.0. The token classes
// follow SANY's tla+.jj (github.com/tlaplus/tlaplus 5e4bb0c, MIT License).
//
//===----------------------------------------------------------------------===//

#if compiler(>=6)
@_spi(RawSyntax) internal import TLAPlusSyntax
#else
@_spi(RawSyntax) import TLAPlusSyntax
#endif

extension Lexer.Lexeme {
  var isLexerClassifiedKeyword: Bool {
    // Only lexer-classified lexemes have ``RawTokenKind`` of `keyword.
    return self.rawTokenKind == .keyword
  }

  /// Whether the lexeme is the keyword `keyword`.
  func isKeyword(_ keyword: Keyword) -> Bool {
    return self.rawTokenKind == .keyword && Keyword(self.tokenText) == keyword
  }

  /// SANY's `PrefixOpToken()`: the prefix operators that can start an
  /// expression. `-.` is not one; `-` lexes as an infix operator.
  var isPrefixOpToken: Bool {
    switch self.rawTokenKind {
    case .prefixOperator: return self.tokenText != "-."
    case .caseSeparator: return true
    default: return false
    }
  }

  /// SANY's `NEPrefixOpToken()`: `PrefixOpToken()` and `-.`, the spellings
  /// that name a prefix operator.
  var isNEPrefixOpToken: Bool {
    return self.rawTokenKind == .prefixOperator || self.rawTokenKind == .caseSeparator
  }

  /// SANY's `InfixOpToken()`, junction bullets included.
  var isInfixOpToken: Bool {
    return self.rawTokenKind == .infixOperator
  }

  /// SANY's `PostfixOpToken()`.
  var isPostfixOpToken: Bool {
    return self.rawTokenKind == .postfixOperator
  }

  /// SANY's `isOp`: any operator symbol.
  var isOperatorToken: Bool {
    return isNEPrefixOpToken || isInfixOpToken || isPostfixOpToken
  }

  /// The infix `-` (op_77), which an expression may start with as a prefix
  /// minus.
  var isMinus: Bool {
    return self.rawTokenKind == .infixOperator && self.tokenText == "-"
  }

  /// SANY's `EQUALS` token `=`.
  var isEquals: Bool {
    return self.rawTokenKind == .infixOperator && self.tokenText == "="
  }

  /// SANY's `IN` token, `\in` or `∈`.
  var isIn: Bool {
    return self.rawTokenKind == .infixOperator && (self.tokenText == "\\in" || self.tokenText == "∈")
  }

  /// SANY's `IDENTIFIER` token `@`, which is not a bindable name.
  var isAt: Bool {
    return self.rawTokenKind == .identifier && self.tokenText == "@"
  }

  /// SANY's `isFieldNameToken`: tokens that SANY re-kinds as identifiers where
  /// a record field or module name is expected. These are the keywords
  /// except the quantifiers, `_`, `[]ASSUME`, `[]PROVE`, and the prefix
  /// operators spelled as words.
  var isFieldNameToken: Bool {
    switch self.rawTokenKind {
    case .keyword, .underscore, .boxAssume, .boxProve:
      return true
    case .prefixOperator:
      switch self.tokenText {
      case "ENABLED", "UNCHANGED", "SUBSET", "UNION", "DOMAIN": return true
      default: return false
      }
    default:
      return false
    }
  }

  /// SANY's `StepStartToken()`: any proof step lexeme.
  var isStepStartToken: Bool {
    return self.rawTokenKind == .proofStepLabel
  }

  /// The proof step lexemes that may appear in an expression:
  /// `ProofStepLexeme` (`<1>a`) and `ProofImplicitStepLexeme` (`<*>a`).
  var isExpressionStepToken: Bool {
    guard self.rawTokenKind == .proofStepLabel else {
      return false
    }
    let text = self.tokenText
    guard let close = text.firstIndex(of: UInt8(ascii: ">")), close + 1 < text.count else {
      return false
    }
    // A name follows the level and no dots end it.
    let next = text[close + 1]
    let isNameByte =
      (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(next) || (UInt8(ascii: "A")...UInt8(ascii: "Z")).contains(next)
      || (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(next) || next == UInt8(ascii: "_")
    return isNameByte && text.last != UInt8(ascii: ".")
  }

  /// SANY's `levelOfProofStepLexeme`: -1 for `<*>`, -2 for `<+>`, else the
  /// number, or -3 if the number exceeds Java Integer.MAX_VALUE.
  var proofStepLevel: Int {
    let text = self.tokenText
    guard text.count > 2 else {
      return 0
    }
    switch text[1] {
    case UInt8(ascii: "*"): return -1
    case UInt8(ascii: "+"): return -2
    default:
      var level = 0
      var index = 1
      while index < text.count, (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(text[index]) {
        // SANY uses Integer.parseInt. Keep overflow distinct from the
        // implicit levels and from every representable step number.
        let digit = Int(text[index] - UInt8(ascii: "0"))
        guard level <= (Int(Int32.max) - digit) / 10 else { return -3 }
        level = level * 10 + digit
        index += 1
      }
      return level
    }
  }
}

extension SyntaxText {
  fileprivate func firstIndex(of byte: UInt8) -> Int? {
    var index = 0
    while index < self.count {
      if self[index] == byte {
        return index
      }
      index += 1
    }
    return nil
  }
}

extension Parser {
  /// The column of the current token, as SANY's `beginColumn`.
  var currentColumn: Int {
    return self.lexemes.column(of: self.currentToken)
  }

  /// SANY's `junctionListCtx.isAboveCurrent(getToken(1).beginColumn)`.
  ///
  /// At a definition break SANY's next token is DEFBREAK, which no
  /// expression production takes, so the token there never continues an
  /// expression: it starts the next definition.
  var isAboveCurrent: Bool {
    return !self.atDefinitionBreak && self.junctionListContext.isAboveCurrent(column: self.currentColumn)
  }

  /// Whether SANY's lexer would read the current token as an identifier:
  /// an identifier, or a field name token in a position where SANY re-kinds
  /// it.
  func atIdentifier(allowingFieldNames: Bool) -> Bool {
    return self.currentToken.rawTokenKind == .identifier
      || (allowingFieldNames && self.currentToken.isFieldNameToken)
  }

  /// Consumes a name where SANY calls `Identifier()`, first re-kinding a
  /// field name token as SANY's `isFieldNameToken` does if
  /// `allowingFieldNames` is set. `Identifier()` rejects `@`: the lexer
  /// reads it as an identifier, but it is not a name that can be declared or
  /// bound.
  mutating func expectName(allowingFieldNames: Bool = false) -> (RawUnexpectedNodesSyntax?, RawTokenSyntax) {
    let (unexpected, name) = self.expectNameToken(allowingFieldNames: allowingFieldNames)
    return (unexpected, self.rejectingAt(.atAsDeclaredIdentifier, name))
  }

  /// Consumes a record field selector, `r.f` or `!.f`, where SANY calls
  /// `ExprIdentifier()` and then `rejectAtField`.
  mutating func expectFieldSelector() -> (RawUnexpectedNodesSyntax?, RawTokenSyntax) {
    let (unexpected, name) = self.expectNameToken(allowingFieldNames: true)
    return (unexpected, self.rejectingAt(.atAsRecordFieldSelector, name))
  }

  private mutating func expectNameToken(allowingFieldNames: Bool) -> (RawUnexpectedNodesSyntax?, RawTokenSyntax) {
    if allowingFieldNames, self.currentToken.isFieldNameToken {
      return (nil, self.consumeAnyToken(remapping: .identifier))
    }
    return self.expectIdentifier()
  }

  /// `name` carrying `kind` if it is `@`.
  func rejectingAt(_ kind: TokenDiagnostic.Kind, _ name: RawTokenSyntax) -> RawTokenSyntax {
    guard name.tokenKind == .identifier, name.tokenText == "@" else {
      return name
    }
    return self.withDiagnostic(kind, on: name)
  }

  /// SANY's `rejectAtLabel`: a label's name, and each argument of a label
  /// that is a general identifier, must not be `@`.
  func rejectingAtLabel(_ label: RawLabelExprSyntax.Label) -> RawLabelExprSyntax.Label {
    switch label {
    case .name(let id):
      guard let name = id.name else {
        return label
      }
      return .name(self.replacing(name, with: self.rejectingAt(.atAsLabelName, name), in: id))
    case .application(var application):
      for argument in application.arguments.arguments.elements {
        if let name = argument.value.as(RawGeneralIdentifierExprSyntax.self)?.name {
          application = self.replacing(name, with: self.rejectingAt(.atAsLabelParameter, name), in: application)
        }
      }
      if let name = application.callee.name {
        application = self.replacing(name, with: self.rejectingAt(.atAsLabelName, name), in: application)
      }
      return .application(application)
    }
  }

  /// `node` with the token `old` (by identity) replaced by `new`.
  private func replacing<Node: RawSyntaxNodeProtocol>(
    _ old: RawTokenSyntax,
    with new: RawTokenSyntax,
    in node: Node
  ) -> Node {
    func replace(_ raw: RawSyntax) -> RawSyntax? {
      if raw.id == old.raw.id {
        return new.raw
      }
      guard let layout = raw.layoutView else {
        return nil
      }
      for (index, child) in layout.children.enumerated() {
        if let child, let replaced = replace(child) {
          return layout.replacingChild(at: index, with: replaced, arena: self.arena)
        }
      }
      return nil
    }
    guard old.raw.id != new.raw.id, let replaced = replace(node.raw) else {
      return node
    }
    return replaced.cast(Node.self)
  }
}

extension Parser {
  /// `token` carrying `kind` at the start of its text, for the errors SANY's
  /// parser throws that leave no missing or unexpected node in the tree. A
  /// missing token keeps no diagnostic: its absence is the error.
  func withDiagnostic(_ kind: TokenDiagnostic.Kind, on token: RawTokenSyntax) -> RawTokenSyntax {
    guard token.presence == .present else {
      return token
    }
    let diagnostic = TokenDiagnostic(kind, byteOffset: token.leadingTriviaByteLength)
    return token.tokenView.withTokenDiagnostic(tokenDiagnostic: diagnostic, arena: self.arena)
  }

  /// `node` with `kind` on its first present token.
  func withDiagnosticOnFirstToken<Node: RawSyntaxNodeProtocol>(_ kind: TokenDiagnostic.Kind, _ node: Node) -> Node {
    return (self.withDiagnosticOnFirstPresentToken(kind, node.raw) ?? node.raw).cast(Node.self)
  }

  /// `raw` with `kind` on its first present token, or `nil` if it has none.
  private func withDiagnosticOnFirstPresentToken(_ kind: TokenDiagnostic.Kind, _ raw: RawSyntax) -> RawSyntax? {
    if let token = raw.as(RawTokenSyntax.self) {
      guard token.presence == .present else {
        return nil
      }
      return RawSyntax(self.withDiagnostic(kind, on: token))
    }
    guard let layout = raw.layoutView else {
      return nil
    }
    for (index, child) in layout.children.enumerated() {
      if let child, let marked = self.withDiagnosticOnFirstPresentToken(kind, child) {
        return layout.replacingChild(at: index, with: marked, arena: self.arena)
      }
    }
    return nil
  }
}
