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
// Adapted for TLAPlusSyntax from swift-syntax 604.0.0. The grammar follows
// SANY's tla+.jj (github.com/tlaplus/tlaplus 5e4bb0c, MIT License):
// `Body()`, the declarations, `OperatorOrFunctionDefinition()`,
// `Instance()`, `Assumption()`, `Theorem()` and `belchDEF()`.
//
//===----------------------------------------------------------------------===//

#if compiler(>=6)
@_spi(RawSyntax) internal import TLAPlusSyntax
#else
@_spi(RawSyntax) import TLAPlusSyntax
#endif

// MARK: Definition breaks

extension Parser {
  /// Whether SANY's `belchDEF()` placed a `DEFBREAK` before the current token.
  var atDefinitionBreak: Bool {
    guard !self.definitionBreaks.isEmpty else {
      return false
    }
    return self.definitionBreaks.contains(self.lexemes.offsetToStart(self.currentToken))
  }

  /// Consumes the `DEFBREAK` before the current token, if there is one.
  mutating func consumeDefinitionBreak() {
    let offset = self.lexemes.offsetToStart(self.currentToken)
    self.definitionBreaks.removeAll(where: { $0 == offset })
  }

  /// SANY's `belchDEF()`. SANY finds where the next definition starts by
  /// scanning ahead for its `==` and inserting a `DEFBREAK` token before the
  /// definition's head. Expressions end at a `DEFBREAK`, and a definition
  /// starts with one. The parser records the head's offset instead of
  /// inserting a token.
  ///
  /// The scan stops at the end of the module, at a theorem and at an
  /// `ASSUMPTION` or `AXIOM`, which cannot be preceded by a definition head.
  ///
  /// - Parameter previous: The last consumed token, or `nil` at the start of
  ///   the file. SANY's scan starts its chain there.
  mutating func belchDEF(previous: Lexer.Lexeme? = nil) {
    func stopsScan(_ lexeme: Lexer.Lexeme) -> Bool {
      switch lexeme.rawTokenKind {
      case .endOfFile, .moduleEnd: return true
      case .keyword:
        switch Keyword(lexeme.tokenText) {
        case .THEOREM, .PROPOSITION, .LEMMA, .COROLLARY, .ASSUMPTION, .AXIOM: return true
        default: return false
        }
      default: return false
      }
    }
    func isTheorem(_ lexeme: Lexer.Lexeme) -> Bool {
      switch Keyword(lexeme.tokenText) {
      case .THEOREM, .PROPOSITION, .LEMMA, .COROLLARY: return lexeme.rawTokenKind == .keyword
      default: return false
      }
    }
    func isOpeningBracket(_ lexeme: Lexer.Lexeme?) -> Bool {
      guard let lexeme else { return false }
      return lexeme.rawTokenKind == .leftParen || lexeme.rawTokenKind == .leftSquare
    }
    func isClosingBracket(_ lexeme: Lexer.Lexeme?) -> Bool {
      guard let lexeme else { return false }
      return lexeme.rawTokenKind == .rightParen || lexeme.rawTokenKind == .rightSquare
    }
    func isIdentifier(_ lexeme: Lexer.Lexeme?) -> Bool {
      return lexeme?.rawTokenKind == .identifier
    }

    var lookahead = self.lookahead()
    // `chain[0]` is SANY's `previousT` at the start of the scan; the rest are
    // the tokens passed over, in order.
    var chain: [Lexer.Lexeme?] = [previous]
    var current = lookahead.currentToken
    lookahead.consumeAnyToken()
    var next = lookahead.currentToken
    while !stopsScan(next) && !isTheorem(current) {
      if current.rawTokenKind == .defineEquals {
        var index = chain.count - 1
        if isClosingBracket(chain[index]) {
          // The head ends with `(...)` or `[...]`: find its opening bracket.
          var depth = 1
          while index > 0 {
            index -= 1
            let t = chain[index]
            if isOpeningBracket(t) && depth == 1 { break }
            if isOpeningBracket(t) && depth > 1 { depth -= 1 }
            if isClosingBracket(t) { depth += 1 }
          }
          if index == 0 {
            return
          }
          if isIdentifier(chain[index - 1]) {
            index -= 1
          }
        } else if isIdentifier(chain[index]) {
          // `Id ==`, `op Id ==` (prefix) or `Id op Id ==` (infix), unless the
          // operator belongs to a preceding substitution `op <- ...`.
          let identifierIndex = index
          if index >= 1, let op = chain[index - 1], op.isOperatorToken, !op.isPostfixOpToken,
            !op.isInfixOpToken || (index >= 2 && isIdentifier(chain[index - 2]))
          {
            index -= 1
            if index >= 1, chain[index - 1]?.rawTokenKind == .substitute {
              index = identifierIndex
            } else if op.isInfixOpToken {
              index -= 1
            }
          }
        } else if let t = chain[index], t.isOperatorToken {
          // `Id op ==`: a postfix operator definition.
          index -= 1
        }
        if index >= 1, let head = chain[index] {
          let offset = lookahead.lexemes.offsetToStart(head)
          if !self.definitionBreaks.contains(offset) {
            self.definitionBreaks.append(offset)
          }
        }
        return
      }
      chain.append(current)
      current = next
      lookahead.consumeAnyToken()
      next = lookahead.currentToken
    }
  }
}

// MARK: Units

extension Parser {
  /// Whether the current token starts a unit of SANY's `Body()`.
  var atUnitStart: Bool {
    mutating get {
      if self.at(.separator) || self.atDefinitionBreak {
        return true
      }
      guard self.currentToken.rawTokenKind == .keyword else {
        return false
      }
      switch Keyword(self.currentToken.tokenText) {
      case .VARIABLE, .VARIABLES, .CONSTANT, .CONSTANTS, .LOCAL, .RECURSIVE, .INSTANCE, .ASSUME, .ASSUMPTION, .AXIOM,
        .THEOREM, .PROPOSITION, .LEMMA, .COROLLARY, .HIDE:
        return true
      case .USE:
        return !self.peek().isKeyword(.ONLY)
      default:
        return false
      }
    }
  }

  /// Parses one unit of SANY's `Body()`, or returns `nil` if the current
  /// token starts none.
  mutating func parseUnit() -> RawDeclSyntax? {
    if self.at(.separator) {
      if self.atModuleHeader {
        let module = self.parseModule()
        self.belchDEF()
        return RawDeclSyntax(module)
      }
      return RawDeclSyntax(RawSeparatorDeclSyntax(separator: self.consumeAnyToken(), arena: self.arena))
    }
    if self.atOperatorOrFunctionDefinition {
      return self.parseOperatorOrFunctionDefinition()
    }
    guard self.currentToken.rawTokenKind == .keyword else {
      return nil
    }
    switch Keyword(self.currentToken.tokenText) {
    case .VARIABLE, .VARIABLES:
      return RawDeclSyntax(self.parseVariableDeclaration())
    case .CONSTANT, .CONSTANTS:
      return RawDeclSyntax(self.parseConstantDeclaration())
    case .RECURSIVE:
      return RawDeclSyntax(self.parseRecursiveDeclaration())
    case .LOCAL:
      if self.peek().isKeyword(.INSTANCE) {
        return RawDeclSyntax(self.parseInstance())
      }
      return nil
    case .INSTANCE:
      return RawDeclSyntax(self.parseInstance())
    case .ASSUME, .ASSUMPTION, .AXIOM:
      return RawDeclSyntax(self.parseAssumption())
    case .THEOREM, .PROPOSITION, .LEMMA, .COROLLARY:
      return RawDeclSyntax(self.parseTheorem())
    case .USE:
      if self.peek().isKeyword(.ONLY) {
        return nil
      }
      return RawDeclSyntax(self.parseUseOrHide())
    case .HIDE:
      return RawDeclSyntax(self.parseUseOrHide())
    default:
      return nil
    }
  }

  /// SANY's `VariableDeclaration()`.
  mutating func parseVariableDeclaration() -> RawVariableDeclSyntax {
    let specifier = self.consumeAnyToken()
    return RawVariableDeclSyntax(
      variableSpecifier: specifier,
      names: self.parseNameList(),
      arena: self.arena
    )
  }

  /// `Identifier (, Identifier)*`.
  mutating func parseNameList(allowingFieldNames: Bool = false) -> RawNameListSyntax {
    var elements: [RawNameElementSyntax] = []
    var keepGoing: RawTokenSyntax? = nil
    var loopProgress = LoopProgressCondition()
    repeat {
      let (unexpectedBeforeName, name) = self.expectName(allowingFieldNames: allowingFieldNames)
      keepGoing = self.consume(if: .comma)
      elements.append(RawNameElementSyntax(unexpectedBeforeName, name: name, trailingComma: keepGoing, arena: self.arena))
    } while keepGoing != nil && self.hasProgressed(&loopProgress)
    return RawNameListSyntax(elements: elements, arena: self.arena)
  }

  /// SANY's `ParamDeclaration()`.
  mutating func parseConstantDeclaration() -> RawConstantDeclSyntax {
    let specifier = self.consumeAnyToken()
    return RawConstantDeclSyntax(
      constantSpecifier: specifier,
      items: self.parseConstantItemList(),
      arena: self.arena
    )
  }

  /// SANY's `Recursive()`.
  mutating func parseRecursiveDeclaration() -> RawRecursiveDeclSyntax {
    let recursiveKeyword = self.consumeAnyToken()
    return RawRecursiveDeclSyntax(
      recursiveKeyword: recursiveKeyword,
      items: self.parseConstantItemList(),
      arena: self.arena
    )
  }

  /// `ConstantDeclarationItems() (, ConstantDeclarationItems())*`.
  mutating func parseConstantItemList() -> RawConstantItemListSyntax {
    var elements: [RawConstantItemSyntax] = []
    var keepGoing: RawTokenSyntax? = nil
    var loopProgress = LoopProgressCondition()
    repeat {
      let declarator = self.parseConstantDeclarator()
      keepGoing = self.consume(if: .comma)
      elements.append(RawConstantItemSyntax(declarator: declarator, trailingComma: keepGoing, arena: self.arena))
    } while keepGoing != nil && self.hasProgressed(&loopProgress)
    return RawConstantItemListSyntax(elements: elements, arena: self.arena)
  }

  /// SANY's `ConstantDeclarationItems()`: an identifier with an optional
  /// arity, taken only if `(` is followed by `_`, or an operator declarator.
  mutating func parseConstantDeclarator() -> RawConstantItemSyntax.Declarator {
    switch self.parseDeclarator(arityNeedsUnderscore: true) {
    case .identifier(let node): return .identifier(node)
    case .prefixOperator(let node): return .prefixOperator(node)
    case .infixOperator(let node): return .infixOperator(node)
    case .postfixOperator(let node): return .postfixOperator(node)
    }
  }

  enum Declarator {
    case identifier(RawIdentifierDeclaratorSyntax)
    case prefixOperator(RawPrefixOperatorDeclaratorSyntax)
    case infixOperator(RawInfixOperatorDeclaratorSyntax)
    case postfixOperator(RawPostfixOperatorDeclaratorSyntax)
  }

  /// SANY's `IdentDecl()` or `SomeFixDecl()`.
  ///
  /// - Parameter arityNeedsUnderscore: `ConstantDeclarationItems()` takes the
  ///   `(` of an arity only if `_` follows it (`LOOKAHEAD(2)`).
  mutating func parseDeclarator(arityNeedsUnderscore: Bool = false) -> Declarator {
    if self.currentToken.isNEPrefixOpToken {
      // `op _`
      let op = self.consumeAnyToken(remapping: .prefixOperator)
      let (unexpectedBeforeUnderscore, underscore) = self.expect(.underscore)
      return .prefixOperator(
        RawPrefixOperatorDeclaratorSyntax(
          operator: op,
          unexpectedBeforeUnderscore,
          underscore: underscore,
          arena: self.arena
        )
      )
    }
    if self.at(.underscore), self.peek().isInfixOpToken || self.peek().isPostfixOpToken {
      let leftUnderscore = self.consumeAnyToken()
      if self.currentToken.isPostfixOpToken {
        // `_ op`
        return .postfixOperator(
          RawPostfixOperatorDeclaratorSyntax(underscore: leftUnderscore, operator: self.consumeAnyToken(), arena: self.arena)
        )
      }
      // `_ op _`
      let op = self.consumeAnyToken()
      let (unexpectedBeforeRightUnderscore, rightUnderscore) = self.expect(.underscore)
      return .infixOperator(
        RawInfixOperatorDeclaratorSyntax(
          leftUnderscore: leftUnderscore,
          operator: op,
          unexpectedBeforeRightUnderscore,
          rightUnderscore: rightUnderscore,
          arena: self.arena
        )
      )
    }
    return .identifier(self.parseIdentifierDeclarator(arityNeedsUnderscore: arityNeedsUnderscore))
  }

  /// SANY's `IdentDecl()`: `Identifier [( _ (, _)* )]`.
  mutating func parseIdentifierDeclarator(arityNeedsUnderscore: Bool = false) -> RawIdentifierDeclaratorSyntax {
    let (unexpectedBeforeName, name) = self.expectName()
    var arity: RawArityClauseSyntax? = nil
    if self.at(.leftParen), !arityNeedsUnderscore || self.peek(isAt: .underscore) {
      let leftParen = self.consumeAnyToken()
      var elements: [RawPlaceholderSyntax] = []
      var keepGoing: RawTokenSyntax? = nil
      var loopProgress = LoopProgressCondition()
      repeat {
        let (unexpectedBeforeUnderscore, underscore) = self.expect(.underscore)
        keepGoing = self.consume(if: .comma)
        elements.append(
          RawPlaceholderSyntax(
            unexpectedBeforeUnderscore,
            underscore: underscore,
            trailingComma: keepGoing,
            arena: self.arena
          )
        )
      } while keepGoing != nil && self.hasProgressed(&loopProgress)
      let (unexpectedBeforeRightParen, rightParen) = self.expect(.rightParen)
      arity = RawArityClauseSyntax(
        leftParen: leftParen,
        placeholders: RawPlaceholderListSyntax(elements: elements, arena: self.arena),
        unexpectedBeforeRightParen,
        rightParen: rightParen,
        arena: self.arena
      )
    }
    return RawIdentifierDeclaratorSyntax(unexpectedBeforeName, name: name, arity: arity, arena: self.arena)
  }
}

// MARK: Definitions

extension Parser {
  /// SANY's `LOOKAHEAD(2) OperatorOrFunctionDefinition()`: `[LOCAL] DEFBREAK`.
  var atOperatorOrFunctionDefinition: Bool {
    mutating get {
      if self.atDefinitionBreak {
        return true
      }
      if self.at(.keyword(.LOCAL)) {
        let next = self.peek()
        return self.definitionBreaks.contains(self.lexemes.offsetToStart(next))
      }
      return false
    }
  }

  /// The definitions SANY's `OperatorOrFunctionDefinition()` produces.
  enum Definition {
    case operatorDecl(RawOperatorDeclSyntax)
    case functionDecl(RawFunctionDeclSyntax)
    case moduleDefinitionDecl(RawModuleDefinitionDeclSyntax)
  }

  /// SANY's `OperatorOrFunctionDefinition()` as a unit.
  mutating func parseOperatorOrFunctionDefinition() -> RawDeclSyntax {
    switch self.parseDefinition() {
    case .operatorDecl(let node): return RawDeclSyntax(node)
    case .functionDecl(let node): return RawDeclSyntax(node)
    case .moduleDefinitionDecl(let node): return RawDeclSyntax(node)
    }
  }

  /// SANY's `OperatorOrFunctionDefinition()`: an operator, function or module
  /// definition.
  mutating func parseDefinition() -> Definition {
    let localKeyword = self.consume(if: .keyword(.LOCAL))
    self.consumeDefinitionBreak()

    let next = self.peek()
    if self.at(.identifier), next.rawTokenKind == .leftSquare {
      return .functionDecl(self.parseFunctionDefinition(localKeyword: localKeyword))
    }

    let signature: RawOperatorDeclSyntax.Signature
    if self.at(.identifier), next.isPostfixOpToken {
      signature = .postfixOperator(
        RawPostfixOperatorLHSSyntax(
          operand: self.rejectingAt(.atAsDeclaredIdentifier, self.consumeAnyToken()),
          operator: self.consumeAnyToken(), arena: self.arena)
      )
    } else if self.at(.identifier), next.isInfixOpToken {
      let leftOperand = self.rejectingAt(.atAsDeclaredIdentifier, self.consumeAnyToken())
      let op = self.consumeAnyToken()
      let (unexpectedBeforeRightOperand, rightOperand) = self.expectName()
      signature = .infixOperator(
        RawInfixOperatorLHSSyntax(
          leftOperand: leftOperand,
          operator: op,
          unexpectedBeforeRightOperand,
          rightOperand: rightOperand,
          arena: self.arena
        )
      )
    } else if self.currentToken.isNEPrefixOpToken {
      let op = self.consumeAnyToken(remapping: .prefixOperator)
      let (unexpectedBeforeOperand, operand) = self.expectName()
      signature = .prefixOperator(
        RawPrefixOperatorLHSSyntax(operator: op, unexpectedBeforeOperand, operand: operand, arena: self.arena)
      )
    } else {
      let lhs = self.parseIdentifierLHS()
      let (unexpectedBeforeDefineEquals, defineEquals) = self.expect(.defineEquals)
      self.belchDEF()
      if self.at(.keyword(.INSTANCE)) {
        return .moduleDefinitionDecl(
          RawModuleDefinitionDeclSyntax(
            localKeyword: localKeyword,
            signature: lhs,
            unexpectedBeforeDefineEquals,
            defineEquals: defineEquals,
            instantiation: self.parseInstantiation(),
            arena: self.arena
          )
        )
      }
      return .operatorDecl(
        RawOperatorDeclSyntax(
          localKeyword: localKeyword,
          signature: .identifier(lhs),
          unexpectedBeforeDefineEquals,
          defineEquals: defineEquals,
          body: self.parseExpression(),
          arena: self.arena
        )
      )
    }
    let (unexpectedBeforeDefineEquals, defineEquals) = self.expect(.defineEquals)
    self.belchDEF()
    return .operatorDecl(
      RawOperatorDeclSyntax(
        localKeyword: localKeyword,
        signature: signature,
        unexpectedBeforeDefineEquals,
        defineEquals: defineEquals,
        body: self.parseExpression(),
        arena: self.arena
      )
    )
  }

  /// `Identifier [ QuantBound (, QuantBound)* ] == Expression`.
  mutating func parseFunctionDefinition(localKeyword: RawTokenSyntax?) -> RawFunctionDeclSyntax {
    let name = self.rejectingAt(.atAsDeclaredIdentifier, self.consumeAnyToken())
    let leftSquare = self.consumeAnyToken()
    let bounds = self.parseQuantifierBoundList()
    let (unexpectedBeforeRightSquare, rightSquare) = self.expect(.rightSquare)
    let (unexpectedBeforeDefineEquals, defineEquals) = self.expect(.defineEquals)
    self.belchDEF()
    return RawFunctionDeclSyntax(
      localKeyword: localKeyword,
      name: name,
      leftSquare: leftSquare,
      bounds: bounds,
      unexpectedBeforeRightSquare,
      rightSquare: rightSquare,
      unexpectedBeforeDefineEquals,
      defineEquals: defineEquals,
      body: self.parseExpression(),
      arena: self.arena
    )
  }

  mutating func parseParameter() -> RawParameterSyntax {
    let declarator: RawParameterSyntax.Declarator
    switch self.parseDeclarator() {
    case .identifier(let node): declarator = .identifier(node)
    case .prefixOperator(let node): declarator = .prefixOperator(node)
    case .infixOperator(let node): declarator = .infixOperator(node)
    case .postfixOperator(let node): declarator = .postfixOperator(node)
    }
    return RawParameterSyntax(declarator: declarator, trailingComma: self.consume(if: .comma), arena: self.arena)
  }

  /// SANY's `IdentLHS()`: `Identifier [( (IdentDecl | SomeFixDecl) (, ...)* )]`.
  mutating func parseIdentifierLHS() -> RawIdentifierLHSSyntax {
    let unexpectedBeforeName: RawUnexpectedNodesSyntax?
    let name: RawTokenSyntax
    if let step = self.consume(if: .proofStepLabel) {
      // belchDEF can mark a step number as a definition head. Ordinary
      // name recovery stops before a step to preserve the next proof.
      unexpectedBeforeName = RawUnexpectedNodesSyntax([step], arena: self.arena)
      name = self.missingToken(.identifier)
    } else {
      (unexpectedBeforeName, name) = self.expectName()
    }
    var parameterClause: RawParameterClauseSyntax? = nil
    if let leftParen = self.consume(if: .leftParen) {
      var elements: [RawParameterSyntax] = []
      var loopProgress = LoopProgressCondition()
      repeat {
        elements.append(self.parseParameter())
      } while elements.last?.trailingComma != nil && self.hasProgressed(&loopProgress)
      let (unexpectedBeforeRightParen, rightParen) = self.expect(.rightParen)
      parameterClause = RawParameterClauseSyntax(
        leftParen: leftParen,
        parameters: RawParameterListSyntax(elements: elements, arena: self.arena),
        unexpectedBeforeRightParen,
        rightParen: rightParen,
        arena: self.arena
      )
    }
    return RawIdentifierLHSSyntax(
      unexpectedBeforeName,
      name: name,
      parameterClause: parameterClause,
      arena: self.arena
    )
  }
}

// MARK: Instances

extension Parser {
  /// SANY's `Instance()`: `[LOCAL] Instantiation()`.
  mutating func parseInstance() -> RawInstanceDeclSyntax {
    let localKeyword = self.consume(if: .keyword(.LOCAL))
    return RawInstanceDeclSyntax(
      localKeyword: localKeyword,
      instantiation: self.parseInstantiation(),
      arena: self.arena
    )
  }

  /// SANY's `Instantiation()`: `INSTANCE Name [WITH Substitution (, Substitution)*]`.
  mutating func parseInstantiation() -> RawInstantiationSyntax {
    let (unexpectedBeforeInstanceKeyword, instanceKeyword) = self.expect(.keyword(.INSTANCE))
    let (unexpectedBeforeModuleName, moduleName) = self.expectName(allowingFieldNames: true)
    var withClause: RawWithClauseSyntax? = nil
    if let withKeyword = self.consume(if: .keyword(.WITH)) {
      var elements: [RawSubstitutionSyntax] = []
      var keepGoing: RawTokenSyntax? = nil
      var loopProgress = LoopProgressCondition()
      repeat {
        let substitution = self.parseSubstitution()
        keepGoing = substitution.trailingComma
        elements.append(substitution)
      } while keepGoing != nil && self.hasProgressed(&loopProgress)
      withClause = RawWithClauseSyntax(
        withKeyword: withKeyword,
        substitutions: RawSubstitutionListSyntax(elements: elements, arena: self.arena),
        arena: self.arena
      )
    }
    return RawInstantiationSyntax(
      unexpectedBeforeInstanceKeyword,
      instanceKeyword: instanceKeyword,
      unexpectedBeforeModuleName,
      moduleName: moduleName,
      withClause: withClause,
      arena: self.arena
    )
  }

  /// SANY's `Substitution()`: `(Identifier | op) <- OpOrExpr`.
  mutating func parseSubstitution() -> RawSubstitutionSyntax {
    let unexpectedBeforeTarget: RawUnexpectedNodesSyntax?
    let target: RawTokenSyntax
    if self.currentToken.isNEPrefixOpToken {
      (unexpectedBeforeTarget, target) = (nil, self.consumeAnyToken(remapping: .prefixOperator))
    } else if self.currentToken.isInfixOpToken || self.currentToken.isPostfixOpToken {
      (unexpectedBeforeTarget, target) = (nil, self.consumeAnyToken())
    } else {
      (unexpectedBeforeTarget, target) = self.expectName()
    }
    let (unexpectedBeforeSubstitute, substitute) = self.expect(.substitute)
    let replacement: RawSubstitutionSyntax.Replacement
    switch self.parseOpOrExpr() {
    case .expression(let expr): replacement = .expression(expr)
    case .operator(let op): replacement = .operator(op)
    case .lambda(let lambda): replacement = .lambda(lambda)
    }
    // `LOOKAHEAD(3)`: a comma belongs to the list only if a substitution
    // `target <-` follows it.
    var trailingComma: RawTokenSyntax? = nil
    if self.at(.comma) {
      var lookahead = self.lookahead()
      lookahead.consumeAnyToken()
      let next = lookahead.currentToken
      lookahead.consumeAnyToken()
      if next.rawTokenKind == .identifier || next.isOperatorToken, lookahead.at(.substitute) {
        trailingComma = self.consumeAnyToken()
      }
    }
    return RawSubstitutionSyntax(
      unexpectedBeforeTarget,
      target: target,
      unexpectedBeforeSubstitute,
      substitute: substitute,
      replacement: replacement,
      trailingComma: trailingComma,
      arena: self.arena
    )
  }
}

// MARK: Assumptions and theorems

extension Parser {
  /// SANY's `Assumption()`: `(ASSUME | ASSUMPTION) [Identifier ==] Expression`.
  mutating func parseAssumption() -> RawAssumptionDeclSyntax {
    let assumeSpecifier = self.consumeAnyToken()
    var nameClause: RawNameClauseSyntax? = nil
    if self.at(.identifier), self.peek(isAt: .defineEquals) {
      self.consumeDefinitionBreak()
      nameClause = RawNameClauseSyntax(name: self.rejectingAt(.atAsDeclaredIdentifier, self.consumeAnyToken()), defineEquals: self.consumeAnyToken(), arena: self.arena)
    }
    self.belchDEF()
    return RawAssumptionDeclSyntax(
      assumeSpecifier: assumeSpecifier,
      nameClause: nameClause,
      body: self.parseExpression(),
      arena: self.arena
    )
  }

  /// SANY's `Theorem()`: `(THEOREM | PROPOSITION) [Identifier ==]
  /// (AssumeProve | Expression) [Proof]`.
  mutating func parseTheorem() -> RawTheoremDeclSyntax {
    let theoremSpecifier = self.consumeAnyToken()
    var nameClause: RawNameClauseSyntax? = nil
    if self.at(.identifier), self.peek(isAt: .defineEquals) {
      nameClause = RawNameClauseSyntax(name: self.rejectingAt(.atAsDeclaredIdentifier, self.consumeAnyToken()), defineEquals: self.consumeAnyToken(), arena: self.arena)
    }
    self.belchDEF()
    let body: RawTheoremDeclSyntax.Body
    if self.at(.keyword(.ASSUME), .boxAssume) {
      body = .assumeProve(self.parseAssumeProve())
    } else {
      body = .expression(self.parseExpression())
    }
    var proof: RawProofSyntax? = nil
    if self.beginsProof {
      proof = self.parseProof()
    }
    return RawTheoremDeclSyntax(
      theoremSpecifier: theoremSpecifier,
      nameClause: nameClause,
      body: body,
      proof: proof,
      arena: self.arena
    )
  }
}
