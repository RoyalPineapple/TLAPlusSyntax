//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
// The grammar is TLC's ModelConfig.java at tlaplus 5e4bb0c (MIT License,
// LICENSES/TLAPlus.txt): `parse` and `parseValue`.
//
//===----------------------------------------------------------------------===//

#if compiler(>=6)
@_spi(RawSyntax) public import TLAPlusSyntax
#else
@_spi(RawSyntax) import TLAPlusSyntax
#endif

extension Parser {
  /// Parse the source code in the given string as a TLC model configuration
  /// file.
  public static func parseConfigFile(source: String) -> ConfigFileSyntax {
    var parser = Parser(source)
    return ConfigFileSyntax.parse(from: &parser)
  }
}

extension Parser {
  /// ModelConfig's `ALL_KEYWORDS`: a token with one of these spellings ends
  /// a list of names or bindings and starts a directive.
  static let configKeywords: Set<Keyword> = [
    .CONSTANT, .CONSTANTS, .CONSTRAINT, .CONSTRAINTS, .ACTION_CONSTRAINT, .ACTION_CONSTRAINTS, .INVARIANT,
    .INVARIANTS, .INIT, .NEXT, .VIEW, .SYMMETRY, .SPECIFICATION, .PROPERTY, .PROPERTIES, .ALIAS, .POSTCONDITION,
    .POSTCONDITIONS, ._PERIODIC, ._RL_REWARD, ._POSSIBLE, .CHECK_DEADLOCK,
  ]

  private static func isConfigKeyword(_ token: Lexer.Lexeme) -> Bool {
    guard token.rawTokenKind == .identifier || token.rawTokenKind == .keyword,
      let keyword = Keyword(token.tokenText)
    else {
      return false
    }
    return configKeywords.contains(keyword)
  }

  var atConfigKeyword: Bool {
    Self.isConfigKeyword(currentToken)
  }

  /// In a name or value position ModelConfig accepts even a directive
  /// keyword. Recover at a new line only when taking it as a value would
  /// strand a name without a binder, as in `X =` followed by `NEXT Step`.
  private var startsConfigDirectiveAfterMissingName: Bool {
    guard currentToken.isAtStartOfLine, atConfigKeyword else { return false }
    var lookahead = self.lookahead()
    lookahead.consumeAnyToken()
    guard lookahead.at(.identifier), !Self.isConfigKeyword(lookahead.currentToken) else { return false }
    let next = lookahead.peek()
    return next.rawTokenKind == .endOfFile || Self.isConfigKeyword(next)
  }

  /// ModelConfig's `parse`: directives until the end of the file.
  mutating func parseConfigFile() -> RawConfigFileSyntax {
    var directives: [RawConfigDirectiveListSyntax.Element] = []
    var skipped: [RawTokenSyntax] = []
    var loopProgress = LoopProgressCondition()
    while !self.at(.endOfFile), self.hasProgressed(&loopProgress) {
      // A token that is not a keyword is unexpected before the next
      // directive (TLC: "expected a keyword").
      if !self.atConfigKeyword {
        skipped.append(self.consumeAnyToken())
        continue
      }
      directives.append(self.parseConfigDirective(RawUnexpectedNodesSyntax(skipped, arena: self.arena)))
      skipped = []
    }
    let (remaining, endOfFile) = self.expectEndOfFile()
    let unexpectedBeforeEndOfFileToken = RawUnexpectedNodesSyntax(
      combining: RawUnexpectedNodesSyntax(skipped, arena: self.arena),
      remaining,
      arena: self.arena
    )
    return RawConfigFileSyntax(
      directives: RawConfigDirectiveListSyntax(elements: directives, arena: self.arena),
      unexpectedBeforeEndOfFileToken,
      endOfFile: endOfFile,
      arena: self.arena
    )
  }

  /// One directive, at its keyword.
  mutating func parseConfigDirective(_ unexpected: RawUnexpectedNodesSyntax?) -> RawConfigDirectiveListSyntax.Element {
    let keyword = Keyword(self.currentToken.tokenText)!
    let keywordToken = self.consumeAnyToken(remapping: .keyword)
    switch keyword {
    case .INIT, .NEXT, .SPECIFICATION, .VIEW, .SYMMETRY, .ALIAS, ._PERIODIC, ._RL_REWARD:
      let (unexpectedBeforeName, name) = self.expectConfigName()
      return .configNameDirective(
        RawConfigNameDirectiveSyntax(
          unexpected,
          directiveSpecifier: keywordToken,
          unexpectedBeforeName,
          name: name,
          arena: self.arena
        )
      )
    case .CHECK_DEADLOCK:
      let (unexpectedBeforeValue, value) = self.expectConfigName(identifierOnly: true)
      return .configCheckDeadlockDirective(
        RawConfigCheckDeadlockDirectiveSyntax(
          unexpected,
          keyword: keywordToken,
          unexpectedBeforeValue,
          value: value,
          arena: self.arena
        )
      )
    case .CONSTANT, .CONSTANTS:
      var bindings: [RawConfigConstantBindingSyntax] = []
      var bindingProgress = LoopProgressCondition()
      while !self.at(.endOfFile), !self.atConfigKeyword, self.hasProgressed(&bindingProgress) {
        bindings.append(self.parseConfigConstantBinding())
      }
      return .configConstantsDirective(
        RawConfigConstantsDirectiveSyntax(
          unexpected,
          constantsSpecifier: keywordToken,
          bindings: RawConfigConstantBindingListSyntax(elements: bindings, arena: self.arena),
          arena: self.arena
        )
      )
    default:
      var names: [RawConfigNameSyntax] = []
      var nameProgress = LoopProgressCondition()
      while !self.at(.endOfFile), !self.atConfigKeyword, self.hasProgressed(&nameProgress) {
        let (unexpectedBeforeName, name) = self.expectConfigName()
        names.append(RawConfigNameSyntax(unexpectedBeforeName, name: name, arena: self.arena))
      }
      return .configNamesDirective(
        RawConfigNamesDirectiveSyntax(
          unexpected,
          directiveSpecifier: keywordToken,
          names: RawConfigNameListSyntax(elements: names, arena: self.arena),
          arena: self.arena
        )
      )
    }
  }

  var atConfigName: Bool {
    mutating get {
      self.at(.identifier) || self.at(.integerLiteral) || self.at(.stringLiteral)
        || self.at(.prefixOperator) || self.at(.infixOperator) || self.at(.postfixOperator)
    }
  }

  /// TLC reads the next token, whatever it is (`tt.image`). A name that is
  /// not an identifier, number, string or operator symbol is unexpected before
  /// a missing name.
  mutating func expectConfigName(identifierOnly: Bool = false) -> (RawUnexpectedNodesSyntax?, RawTokenSyntax) {
    if startsConfigDirectiveAfterMissingName {
      return (nil, self.missingToken(.identifier))
    }
    if identifierOnly ? self.at(.identifier) : self.atConfigName {
      return (nil, self.consumeAnyToken())
    }
    if self.at(.endOfFile) || self.atConfigKeyword {
      return (nil, self.missingToken(.identifier))
    }
    let unexpected = RawUnexpectedNodesSyntax([self.consumeAnyToken()], arena: self.arena)
    return (unexpected, self.missingToken(.identifier))
  }

  /// One binding of a `CONSTANT` directive: `id(!id)*`, then `<- [M]? name`
  /// or `(values)? = [M]? value`.
  mutating func parseConfigConstantBinding() -> RawConfigConstantBindingSyntax {
    var components: [RawConfigNameComponentSyntax] = []
    let (unexpectedBeforeName, name) = self.expectConfigName()
    components.append(RawConfigNameComponentSyntax(bang: nil, unexpectedBeforeName, name: name, arena: self.arena))
    var loopProgress = LoopProgressCondition()
    while let bang = self.consume(if: .bang), self.hasProgressed(&loopProgress) {
      let (unexpectedBeforeComponent, component) = self.expectConfigName()
      components.append(
        RawConfigNameComponentSyntax(bang: bang, unexpectedBeforeComponent, name: component, arena: self.arena)
      )
    }
    let nameList = RawConfigNameComponentListSyntax(elements: components, arena: self.arena)

    if let substitute = self.consume(if: .substitute) {
      let moduleScope = self.at(.leftSquare) ? self.parseConfigModuleScope() : nil
      let (unexpectedBeforeValue, value) = self.expectConfigName()
      return RawConfigConstantBindingSyntax(
        nameComponents: nameList,
        arguments: nil,
        binder: substitute,
        moduleScope: moduleScope,
        unexpectedBeforeValue,
        value: .literal(RawConfigLiteralValueSyntax(literal: value, arena: self.arena)),
        arena: self.arena
      )
    }

    let arguments = self.at(.leftParen) ? self.parseConfigArgumentClause() : nil
    let (unexpectedBeforeBinder, binder) = self.expectConfigEquals()
    let moduleScope = self.at(.leftSquare) ? self.parseConfigModuleScope() : nil
    return RawConfigConstantBindingSyntax(
      nameComponents: nameList,
      arguments: arguments,
      unexpectedBeforeBinder,
      binder: binder,
      moduleScope: moduleScope,
      value: RawConfigConstantBindingSyntax.Value(self.parseConfigValue())!,
      arena: self.arena
    )
  }

  /// `=` (TLC: "expected = or <-"). Nothing is skipped: TLC stops here.
  mutating func expectConfigEquals() -> (RawUnexpectedNodesSyntax?, RawTokenSyntax) {
    if self.at(.infixOperator), self.currentToken.tokenText == "=" {
      return (nil, self.consumeAnyToken())
    }
    return (nil, self.missingToken(.infixOperator, text: "="))
  }

  mutating func parseConfigModuleScope() -> RawConfigModuleScopeSyntax {
    let leftSquare = self.consumeAnyToken()
    let (unexpectedBeforeModule, module) = self.expectConfigName(identifierOnly: true)
    let (unexpectedBeforeRightSquare, rightSquare) = self.expect(.rightSquare)
    return RawConfigModuleScopeSyntax(
      leftSquare: leftSquare,
      unexpectedBeforeModule,
      module: module,
      unexpectedBeforeRightSquare,
      rightSquare: rightSquare,
      arena: self.arena
    )
  }

  mutating func parseConfigArgumentClause() -> RawConfigArgumentClauseSyntax {
    let leftParen = self.consumeAnyToken()
    let arguments = self.parseConfigValueList()
    let (unexpectedBeforeRightParen, rightParen) = self.expect(.rightParen)
    return RawConfigArgumentClauseSyntax(
      leftParen: leftParen,
      arguments: arguments,
      unexpectedBeforeRightParen,
      rightParen: rightParen,
      arena: self.arena
    )
  }

  /// Values separated by commas.
  mutating func parseConfigValueList() -> RawConfigValueListSyntax {
    var elements: [RawConfigValueElementSyntax] = []
    var loopProgress = LoopProgressCondition()
    repeat {
      let value = self.parseConfigValue()
      let comma = self.consume(if: .comma)
      elements.append(
        RawConfigValueElementSyntax(
          value: RawConfigValueElementSyntax.Value(value)!,
          trailingComma: comma,
          arena: self.arena
        )
      )
      if comma == nil { break }
    } while self.hasProgressed(&loopProgress)
    return RawConfigValueListSyntax(elements: elements, arena: self.arena)
  }

  /// ModelConfig's `parseValue`: a set in braces, or one token.
  mutating func parseConfigValue() -> RawSyntax {
    if let leftBrace = self.consume(if: .leftBrace) {
      let elements =
        self.at(.rightBrace) ? RawConfigValueListSyntax(elements: [], arena: self.arena) : self.parseConfigValueList()
      let (unexpectedBeforeRightBrace, rightBrace) = self.expect(.rightBrace)
      return RawSyntax(
        RawConfigSetValueSyntax(
          leftBrace: leftBrace,
          elements: elements,
          unexpectedBeforeRightBrace,
          rightBrace: rightBrace,
          arena: self.arena
        )
      )
    }
    let (unexpectedBeforeLiteral, literal) = self.expectConfigName()
    return RawSyntax(RawConfigLiteralValueSyntax(unexpectedBeforeLiteral, literal: literal, arena: self.arena))
  }
}
