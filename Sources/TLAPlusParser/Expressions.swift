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
// SANY's tla+.jj (github.com/tlaplus/tlaplus 5e4bb0c, MIT License), from
// `Expression()` down; each function names its SANY production.
//
//===----------------------------------------------------------------------===//

#if compiler(>=6)
@_spi(RawSyntax) internal import TLAPlusSyntax
#else
@_spi(RawSyntax) import TLAPlusSyntax
#endif

// MARK: Expression

extension Parser {
  /// SANY's `Expression()`: prefix operators, then an open expression or an
  /// extendable expression, reduced on a fresh operator stack. Every token
  /// must lie right of the current junction list's bullets.
  mutating func parseExpression() -> RawExprSyntax {
    if let remainingTokens = self.remainingTokensIfMaximumNestingLevelReached() {
      return RawExprSyntax(RawMissingExprSyntax(remainingTokens, placeholder: self.missingToken(.identifier), arena: self.arena))
    }
    if self.atDefinitionBreak {
      self.recoverInfixDefinitionBreak()
    }
    var stack = OperatorStack()
    self.parsePrefixOperators(on: &stack)
    if self.atOpenStart && self.isAboveCurrent {
      stack.elements.append(.expression(self.parseOpenExpression()))
    } else if self.isAboveCurrent {
      self.parseExtendableExpression(on: &stack)
    }
    return self.finalReduce(&stack)
  }

  /// The `( PrefixOp() | "-" )*` loop of `Expression()`. A `-` there is the
  /// prefix minus `-.`.
  mutating func parsePrefixOperators(on stack: inout OperatorStack) {
    var loopProgress = LoopProgressCondition()
    while (self.currentToken.isPrefixOpToken || self.currentToken.isMinus) && self.isAboveCurrent
      && self.hasProgressed(&loopProgress)
    {
      if self.currentToken.isMinus {
        // SANY reads this `-` with `InfixOp()` and pushes the infix operator;
        // `reduceStack` resolves it to its prefix reading `-.`, and reports a
        // precedence conflict with an infix operator before it.
        let op = self.consumeAnyToken(remapping: .prefixOperator)
        self.pushOperator(Operators.operator("-")!, .token(op), on: &stack)
      } else {
        self.pushOperator(token: self.consumeAnyToken(remapping: .prefixOperator), on: &stack)
      }
    }
  }

  /// SANY's `OpenStart()`.
  var atOpenStart: Bool {
    mutating get {
      switch self.currentToken.rawTokenKind {
      case .existentialQuantifier, .universalQuantifier, .temporalExistentialQuantifier, .temporalUniversalQuantifier:
        return true
      case .keyword:
        switch Keyword(self.currentToken.tokenText) {
        case .CASE, .CHOOSE, .IF, .LET: return true
        default: return false
        }
      default:
        return false
      }
    }
  }

  /// The tokens that can start an `Expression()`.
  var atExpressionStart: Bool {
    mutating get {
      switch self.currentToken.rawTokenKind {
      case .identifier, .integerLiteral, .stringLiteral, .prefixOperator, .infixOperator, .postfixOperator,
        .caseSeparator, .leftParen, .leftBrace, .leftSquare, .leftAngle, .existentialQuantifier, .universalQuantifier,
        .temporalExistentialQuantifier, .temporalUniversalQuantifier:
        return true
      case .proofStepLabel:
        return self.currentToken.isExpressionStepToken
      case .keyword:
        switch Keyword(self.currentToken.tokenText) {
        case .CASE, .CHOOSE, .IF, .LET, .WF_, .SF_: return true
        default: return false
        }
      default:
        return false
      }
    }
  }

  /// When an operand is required, SANY's DEFBREAK before an infix
  /// definition already means a syntax error. In `X == x +` followed by
  /// `Good == 42`, recover at Good instead of taking `x + Good` as a
  /// definition head. A complete preceding expression never gets here.
  private mutating func recoverInfixDefinitionBreak() {
    guard self.at(.identifier), self.peek().isInfixOpToken else { return }
    var lookahead = self.lookahead()
    lookahead.consumeAnyToken()
    lookahead.consumeAnyToken()
    guard lookahead.currentToken.isAtStartOfLine, lookahead.at(.identifier), lookahead.peek(isAt: .defineEquals)
    else { return }
    self.consumeDefinitionBreak()
    self.definitionBreaks.append(lookahead.lexemes.offsetToStart(lookahead.currentToken))
  }

  /// SANY's `ExtendableExpr()`. SANY recurses after each infix operator; the
  /// recursion is the tail of the production, so this loops instead.
  mutating func parseExtendableExpression(on stack: inout OperatorStack) {
    var loopProgress = LoopProgressCondition()
    while self.hasProgressed(&loopProgress) {
      // The operand: a junction list, a bracketed form or a primitive. At a
      // definition break SANY sees DEFBREAK, which starts no operand.
      if self.atDefinitionBreak {
        stack.elements.append(
          .expression(RawExprSyntax(RawMissingExprSyntax(placeholder: self.missingToken(.identifier), arena: self.arena)))
        )
        return
      } else if JunctionListContext.JunctionListType(self.currentToken) != nil, stack.preInEmptyTop {
        stack.elements.append(.expression(self.parseJunctions()))
      } else if self.atParenthesesExpressionStart {
        switch self.parseParenthesesExpression() {
        case .expression(let expr):
          stack.elements.append(.expression(expr))
        case .functionApplication(let leftSquare, let arguments, let unexpected, let rightSquare):
          // `[e]` where an operand starts: SANY pushes the N_FcnAppl node as
          // an operand; it has no function.
          let missing = RawExprSyntax(RawMissingExprSyntax(placeholder: self.missingToken(.identifier), arena: self.arena))
          stack.elements.append(
            .expression(
              RawExprSyntax(
                RawFunctionApplicationExprSyntax(
                  function: missing,
                  leftSquare: leftSquare,
                  arguments: arguments,
                  unexpected,
                  rightSquare: rightSquare,
                  arena: self.arena
                )
              )
            )
          )
        }
      } else {
        stack.elements.append(.expression(self.parsePrimitiveExpression()))
      }

      // Postfix operators, record fields and function applications.
      var postfixProgress = LoopProgressCondition()
      while self.hasProgressed(&postfixProgress) {
        if self.currentToken.isPostfixOpToken && self.isAboveCurrent {
          self.pushOperator(token: self.consumeAnyToken(), on: &stack)
        } else if self.at(.period) && self.isAboveCurrent {
          let period = self.consumeAnyToken()
          let unexpectedBeforeField: RawUnexpectedNodesSyntax?
          let field: RawTokenSyntax
          if self.isAboveCurrent {
            (unexpectedBeforeField, field) = self.expectFieldSelector()
          } else {
            (unexpectedBeforeField, field) = (nil, self.missingToken(.identifier))
          }
          self.reduceRecord(period: period, field: field, unexpectedBeforeField: unexpectedBeforeField, on: &stack)
        } else if self.at(.leftSquare) && self.isAboveCurrent {
          switch self.parseSquareBracketCases() {
          case .functionApplication(let leftSquare, let arguments, let unexpected, let rightSquare):
            self.pushOperator(
              Operators.functionApplication,
              .functionApplication(
                leftSquare: leftSquare,
                arguments: arguments,
                unexpectedBeforeRightSquare: unexpected,
                rightSquare: rightSquare
              ),
              on: &stack
            )
          case .expression(let expr):
            stack.elements.append(.expression(expr))
          }
        } else {
          break
        }
      }

      if self.currentToken.isInfixOpToken && self.isAboveCurrent {
        self.pushOperator(token: self.consumeAnyToken(), on: &stack)
        self.parsePrefixOperators(on: &stack)
        if self.atOpenStart && self.isAboveCurrent {
          stack.elements.append(.expression(self.parseOpenExpression()))
          return
        }
        if self.isAboveCurrent {
          continue
        }
        return
      }
      if self.at(.colonColon) && self.isAboveCurrent {
        self.parseLabel(on: &stack)
      }
      return
    }
  }

  /// The `<COLONCOLON>` branch of `ExtendableExpr()`: the operand on top of
  /// the stack is a label for the expression that follows.
  mutating func parseLabel(on stack: inout OperatorStack) {
    var unexpectedBeforeLabel: RawUnexpectedNodesSyntax? = nil
    var label: RawLabelExprSyntax.Label
    if case .expression(let top)? = stack.elements.last {
      stack.elements.removeLast()
      // SANY's isLabel checks the prefix of a bare name, or the
      // arguments (not the callee) of an operator application.
      if let name = top.as(RawGeneralIdentifierExprSyntax.self), name.prefixElements.elements.isEmpty {
        label = .name(name)
      } else if let application = top.as(RawOperatorApplicationExprSyntax.self),
        application.arguments.arguments.elements.allSatisfy({
          $0.value.as(RawGeneralIdentifierExprSyntax.self)?.prefixElements.elements.isEmpty == true
        })
      {
        label = .application(application)
      } else {
        // SANY: "`::' does not follow a label".
        unexpectedBeforeLabel = RawUnexpectedNodesSyntax([top], arena: self.arena)
        label = .name(self.missingGeneralIdentifier())
      }
    } else {
      label = .name(self.missingGeneralIdentifier())
    }
    label = self.rejectingAtLabel(label)
    var colonColon = self.consumeAnyToken()
    let body = self.parseExpression()
    // SANY's `labelDoesNotChangeParse`: an infix or postfix body whose last
    // operator would not bind tighter than the operator before the label.
    if body.is(RawInfixOperatorExprSyntax.self) || body.is(RawPostfixOperatorExprSyntax.self),
      case .operator(let stackOperator, _)? = stack.elements.last,
      let labelOperator = self.lastOperator,
      !Operator.prec(stackOperator, labelOperator)
    {
      colonColon = self.withDiagnostic(.labelChangesParse, on: colonColon)
    }
    stack.elements.append(
      .expression(
        RawExprSyntax(
          RawLabelExprSyntax(
            unexpectedBeforeLabel,
            label: label,
            colonColon: colonColon,
            body: body,
            arena: self.arena
          )
        )
      )
    )
  }

  mutating func missingGeneralIdentifier() -> RawGeneralIdentifierExprSyntax {
    return RawGeneralIdentifierExprSyntax(
      prefixElements: RawIdPrefixElementListSyntax(elements: [], arena: self.arena),
      name: self.missingToken(.identifier),
      arena: self.arena
    )
  }
}

// MARK: Junctions

extension Parser {
  /// SANY's `Junctions()`: a bulleted conjunction or disjunction list. Its
  /// items are the bullets of the same kind in the first bullet's column.
  mutating func parseJunctions() -> RawExprSyntax {
    let type = JunctionListContext.JunctionListType(self.currentToken)!
    let column = self.currentColumn
    self.junctionListContext.startNewJunctionList(column: column, type: type)
    defer { self.junctionListContext.terminateCurrentJunctionList() }

    var loopProgress = LoopProgressCondition()
    switch type {
    case .conjunction:
      var items: [RawConjunctionItemSyntax] = []
      repeat {
        let bullet = self.consumeAnyToken(remapping: .conjunctionBullet)
        let expression = self.checkingIndentation(self.parseExpression(), bullet: bullet, bulletColumn: column)
        items.append(RawConjunctionItemSyntax(conjunctionBullet: bullet, expression: expression, arena: self.arena))
      } while self.junctionListContext.isNewBullet(column: self.currentColumn, type: .init(self.currentToken))
        && self.hasProgressed(&loopProgress)
      return RawExprSyntax(
        RawConjunctionExprSyntax(items: RawConjunctionItemListSyntax(elements: items, arena: self.arena), arena: self.arena)
      )
    case .disjunction:
      var items: [RawDisjunctionItemSyntax] = []
      repeat {
        let bullet = self.consumeAnyToken(remapping: .disjunctionBullet)
        let expression = self.checkingIndentation(self.parseExpression(), bullet: bullet, bulletColumn: column)
        items.append(RawDisjunctionItemSyntax(disjunctionBullet: bullet, expression: expression, arena: self.arena))
      } while self.junctionListContext.isNewBullet(column: self.currentColumn, type: .init(self.currentToken))
        && self.hasProgressed(&loopProgress)
      return RawExprSyntax(
        RawDisjunctionExprSyntax(items: RawDisjunctionItemListSyntax(elements: items, arena: self.arena), arena: self.arena)
      )
    }
  }
}

extension Parser {
  /// SANY's `checkIndentation`, run by `JuncItem()` on the item's
  /// expression: every node outside nested junction lists must start right
  /// of the item's bullet. A node starts with its first token, so this
  /// checks the tokens. Most tokens that are not right of the bullet end the
  /// item before they are parsed; the ones a production requires (such as a
  /// closing parenthesis) do not, and SANY rejects them here. The first such
  /// token carries `junctionItemIndentation`.
  ///
  /// Columns are counted as ``Lexer/LexemeSequence/column(of:)`` counts
  /// them, from the end of the bullet.
  mutating func checkingIndentation(_ expression: RawExprSyntax, bullet: RawTokenSyntax, bulletColumn: Int) -> RawExprSyntax {
    var column = bulletColumn - 1
    func advance(over bytes: SyntaxText) {
      for byte in bytes {
        if byte == UInt8(ascii: "\n") || byte == UInt8(ascii: "\r") {
          column = 0
        } else if byte == UInt8(ascii: "\t") {
          column += 8 - (column % 8)
        } else if byte & 0xC0 != 0x80 {
          column += byte >= 0xF0 ? 2 : 1
        }
      }
    }
    advance(over: bullet.tokenText)
    bullet.tokenView.trailingTrivia { advance(over: $0) }

    /// `raw` with the diagnostic on its first misplaced token, or `nil`.
    func check(_ raw: RawSyntax, inNestedList: Bool) -> RawSyntax? {
      if let token = raw.as(RawTokenSyntax.self) {
        token.tokenView.leadingTrivia { advance(over: $0) }
        let misplaced = !inNestedList && token.presence == .present && column + 1 <= bulletColumn
        advance(over: token.tokenText)
        token.tokenView.trailingTrivia { advance(over: $0) }
        return misplaced ? RawSyntax(self.withDiagnostic(.junctionItemIndentation, on: token)) : nil
      }
      guard let layout = raw.layoutView else {
        return nil
      }
      let nested = inNestedList || raw.kind == .conjunctionExpr || raw.kind == .disjunctionExpr
      for (index, child) in layout.children.enumerated() {
        if let child, let marked = check(child, inNestedList: nested) {
          return layout.replacingChild(at: index, with: marked, arena: self.arena)
        }
      }
      return nil
    }
    return check(expression.raw, inNestedList: false).map { $0.cast(RawExprSyntax.self) } ?? expression
  }
}

// MARK: Primitive expressions

extension Parser {
  /// SANY's `PrimitiveExp()`: a string, a number, or a possibly qualified
  /// name with optional arguments.
  mutating func parsePrimitiveExpression() -> RawExprSyntax {
    if self.at(.stringLiteral) {
      return RawExprSyntax(RawStringLiteralExprSyntax(literal: self.consumeAnyToken(), arena: self.arena))
    }
    if self.at(.integerLiteral) {
      return self.parseNumber()
    }
    let head: RawTokenSyntax
    if self.currentToken.isExpressionStepToken {
      let token = self.consumeAnyToken()
      if self.proofLevelStack.count <= 1 && (self.proofLevelStack.last ?? -1) < 0 {
        head = self.withDiagnostic(.stepOutsideProof, on: token)
      } else if token.tokenText[1] == UInt8(ascii: "+") {
        head = self.withDiagnostic(.plusStepInExpression, on: token)
      } else {
        head = token
      }
    } else if self.at(.identifier) || self.currentToken.isInfixOpToken
      || self.currentToken.isPostfixOpToken
    {
      head = self.consumeAnyToken()
    } else if self.currentToken.rawTokenKind == .prefixOperator && self.currentToken.tokenText == "-." {
      head = self.consumeAnyToken()
    } else {
      return RawExprSyntax(RawMissingExprSyntax(placeholder: self.missingToken(.identifier), arena: self.arena))
    }
    let headArguments = self.at(.leftParen) ? self.parseArgumentClause() : nil
    return self.parseBangExtensions(head: head, headArguments: headArguments)
  }

  /// SANY's `Number()`: `NUMBER [. NUMBER]`.
  mutating func parseNumber() -> RawExprSyntax {
    let integerPart = self.consumeAnyToken()
    if self.at(.period), self.peek(isAt: .integerLiteral) {
      return RawExprSyntax(
        RawRealLiteralExprSyntax(
          integerPart: integerPart,
          period: self.consumeAnyToken(),
          fractionPart: self.consumeAnyToken(),
          arena: self.arena
        )
      )
    }
    return RawExprSyntax(RawNumberLiteralExprSyntax(literal: integerPart, arena: self.arena))
  }

  /// The `BangExt()*` of `PrimitiveExp()` and the node SANY builds from it:
  /// each `name(args)!` before the last is an N_IdPrefixElement, and the last
  /// `name(args)` is the N_GeneralId's name and the N_OpApplication's
  /// arguments.
  mutating func parseBangExtensions(head: RawTokenSyntax?, headArguments: RawArgumentClauseSyntax?) -> RawExprSyntax {
    var segments: [(name: RawTokenSyntax?, arguments: RawArgumentClauseSyntax?)] = [(head, headArguments)]
    var bangs: [RawTokenSyntax] = []
    var loopProgress = LoopProgressCondition()
    while self.at(.bang) && self.hasProgressed(&loopProgress) {
      bangs.append(self.consumeAnyToken())
      segments.append(self.parseBangExtension())
    }
    return self.makeGeneralIdentifier(segments: segments, bangs: bangs)
  }

  /// SANY's `BangExt()` after its `!`.
  mutating func parseBangExtension() -> (name: RawTokenSyntax?, arguments: RawArgumentClauseSyntax?) {
    let name: RawTokenSyntax?
    if self.at(.identifier) && !self.currentToken.isAt {
      name = self.consumeAnyToken()
    } else if self.currentToken.isNEPrefixOpToken {
      name = self.consumeAnyToken(remapping: .prefixOperator)
    } else if self.currentToken.isInfixOpToken || self.currentToken.isPostfixOpToken {
      name = self.consumeAnyToken()
    } else if self.at(.leftParen) {
      return (nil, self.parseArgumentClause())
    } else if self.at(.leftAngle) || self.at(.rightAngle) || self.at(.colon) || self.at(.integerLiteral)
      || self.currentToken.isAt
    {
      // SANY's `StructOp()`.
      return (self.consumeAnyToken(), nil)
    } else {
      return (self.missingToken(.identifier), nil)
    }
    return (name, self.at(.leftParen) ? self.parseArgumentClause() : nil)
  }

  func makeGeneralIdentifierParts(
    segments: [(name: RawTokenSyntax?, arguments: RawArgumentClauseSyntax?)],
    bangs: [RawTokenSyntax]
  ) -> (RawGeneralIdentifierExprSyntax, RawArgumentClauseSyntax?) {
    var elements: [RawIdPrefixElementSyntax] = []
    for (segment, bang) in zip(segments.dropLast(), bangs) {
      elements.append(RawIdPrefixElementSyntax(name: segment.name, arguments: segment.arguments, bang: bang, arena: self.arena))
    }
    let last = segments.last!
    let generalIdentifier = RawGeneralIdentifierExprSyntax(
      prefixElements: RawIdPrefixElementListSyntax(elements: elements, arena: self.arena),
      name: last.name,
      arena: self.arena
    )
    return (generalIdentifier, last.arguments)
  }

  func makeGeneralIdentifier(
    segments: [(name: RawTokenSyntax?, arguments: RawArgumentClauseSyntax?)],
    bangs: [RawTokenSyntax]
  ) -> RawExprSyntax {
    let (generalIdentifier, arguments) = self.makeGeneralIdentifierParts(segments: segments, bangs: bangs)
    guard let arguments else {
      return RawExprSyntax(generalIdentifier)
    }
    return RawExprSyntax(
      RawOperatorApplicationExprSyntax(callee: generalIdentifier, arguments: arguments, arena: self.arena)
    )
  }

  /// SANY's `OpArgs()`: `( OpOrExpr (, OpOrExpr)* )`.
  mutating func parseArgumentClause() -> RawArgumentClauseSyntax {
    let leftParen = self.consumeAnyToken()
    var elements: [RawArgumentSyntax] = []
    var keepGoing: RawTokenSyntax? = nil
    var loopProgress = LoopProgressCondition()
    repeat {
      let value: RawArgumentSyntax.Value
      switch self.parseOpOrExpr() {
      case .expression(let expr): value = .expression(expr)
      case .operator(let op): value = .operator(op)
      case .lambda(let lambda): value = .lambda(lambda)
      }
      keepGoing = self.consume(if: .comma)
      elements.append(RawArgumentSyntax(value: value, trailingComma: keepGoing, arena: self.arena))
    } while keepGoing != nil && self.hasProgressed(&loopProgress)
    let (unexpectedBeforeRightParen, rightParen) = self.expect(.rightParen)
    return RawArgumentClauseSyntax(
      leftParen: leftParen,
      arguments: RawArgumentListSyntax(elements: elements, arena: self.arena),
      unexpectedBeforeRightParen,
      rightParen: rightParen,
      arena: self.arena
    )
  }

  enum OpOrExpr {
    case expression(RawExprSyntax)
    case `operator`(RawOperatorReferenceExprSyntax)
    case lambda(RawLambdaExprSyntax)
  }

  /// SANY's `OpOrExpr()`: an operator symbol passed as an argument, a
  /// `LAMBDA`, or an expression.
  mutating func parseOpOrExpr() -> OpOrExpr {
    if self.currentToken.isOperatorToken, self.isAboveCurrent, self.operatorReferenceEndsHere() {
      var op: RawTokenSyntax
      if self.currentToken.isNEPrefixOpToken {
        op = self.consumeAnyToken(remapping: .prefixOperator)
      } else {
        op = self.consumeAnyToken()
        // SANY: "\X may not be used as an infix operator", for exactly these
        // two spellings.
        if op.tokenText == "\\X" || op.tokenText == "\\times" {
          op = self.withDiagnostic(.timesAsInfixOperator, on: op)
        }
      }
      return .operator(RawOperatorReferenceExprSyntax(operator: op, arena: self.arena))
    }
    if self.at(.keyword(.LAMBDA)), self.isAboveCurrent {
      return .lambda(self.parseLambda())
    }
    return .expression(self.parseExpression())
  }

  /// The second token of `OpOrExpr()`'s `LOOKAHEAD(2)`: an operator symbol is
  /// an argument on its own if one of these follows it.
  private func operatorReferenceEndsHere() -> Bool {
    let next = self.peek()
    if self.definitionBreaks.contains(self.lexemes.offsetToStart(next)) {
      return true
    }
    switch next.rawTokenKind {
    case .comma, .rightParen, .moduleEnd, .separator:
      return true
    case .keyword:
      switch Keyword(next.tokenText) {
      case .LOCAL, .INSTANCE, .THEOREM, .ASSUME, .ASSUMPTION, .AXIOM, .CONSTANT, .CONSTANTS, .VARIABLE, .VARIABLES,
        .RECURSIVE:
        return true
      default:
        return false
      }
    default:
      return false
    }
  }

  /// SANY's `Lambda()`: `LAMBDA Identifier (, Identifier)* : Expression`.
  mutating func parseLambda() -> RawLambdaExprSyntax {
    let lambdaKeyword = self.consumeAnyToken()
    let parameters = self.parseNameList()
    let (unexpectedBeforeColon, colon) = self.expect(.colon)
    return RawLambdaExprSyntax(
      lambdaKeyword: lambdaKeyword,
      parameters: parameters,
      unexpectedBeforeColon,
      colon: colon,
      body: self.parseExpression(),
      arena: self.arena
    )
  }

  /// `Expression (, Expression)*`.
  mutating func parseExpressionList() -> RawExprListSyntax {
    var elements: [RawExpressionElementSyntax] = []
    var keepGoing: RawTokenSyntax? = nil
    var loopProgress = LoopProgressCondition()
    repeat {
      let expression = self.parseExpression()
      keepGoing = self.consume(if: .comma)
      elements.append(RawExpressionElementSyntax(expression: expression, trailingComma: keepGoing, arena: self.arena))
    } while keepGoing != nil && self.hasProgressed(&loopProgress)
    return RawExprListSyntax(elements: elements, arena: self.arena)
  }
}

// MARK: Open expressions

extension Parser {
  /// SANY's `OpenExpression()`.
  mutating func parseOpenExpression() -> RawExprSyntax {
    switch self.currentToken.rawTokenKind {
    case .existentialQuantifier, .universalQuantifier:
      return self.parseQuantifiedExpression()
    case .temporalExistentialQuantifier, .temporalUniversalQuantifier:
      let quantifier = self.consumeAnyToken()
      let names = self.parseNameList()
      let (unexpectedBeforeColon, colon) = self.expect(.colon)
      return RawExprSyntax(
        RawUnboundQuantifierExprSyntax(
          quantifier: quantifier,
          names: names,
          unexpectedBeforeColon,
          colon: colon,
          body: self.parseExpression(),
          arena: self.arena
        )
      )
    default:
      switch Keyword(self.currentToken.tokenText) {
      case .IF: return RawExprSyntax(self.parseIfThenElse())
      case .CASE: return RawExprSyntax(self.parseCase())
      case .LET: return RawExprSyntax(self.parseLetIn())
      default: return RawExprSyntax(self.parseChoose())
      }
    }
  }

  /// Whether the tokens ahead are `IDENTIFIER (, IDENTIFIER)*` followed by
  /// `terminator`.
  func atIdentifierList(followedBy terminator: (Lexer.Lexeme) -> Bool) -> Bool {
    var lookahead = self.lookahead()
    guard lookahead.at(.identifier) else {
      return false
    }
    lookahead.consumeAnyToken()
    var loopProgress = LoopProgressCondition()
    while lookahead.at(.comma) && lookahead.hasProgressed(&loopProgress) {
      lookahead.consumeAnyToken()
      guard lookahead.at(.identifier) else {
        return false
      }
      lookahead.consumeAnyToken()
    }
    return terminator(lookahead.currentToken)
  }

  /// SANY's `SomeQuant()`: `\E` or `\A` with names or bounds.
  mutating func parseQuantifiedExpression() -> RawExprSyntax {
    let quantifier = self.consumeAnyToken()
    if self.atIdentifierList(followedBy: { $0.rawTokenKind == .colon }) {
      let names = self.parseNameList()
      let colon = self.consumeAnyToken()
      return RawExprSyntax(
        RawUnboundQuantifierExprSyntax(
          quantifier: quantifier,
          names: names,
          colon: colon,
          body: self.parseExpression(),
          arena: self.arena
        )
      )
    }
    let bounds = self.parseQuantifierBoundList()
    let (unexpectedBeforeColon, colon) = self.expect(.colon)
    return RawExprSyntax(
      RawBoundQuantifierExprSyntax(
        quantifier: quantifier,
        bounds: bounds,
        unexpectedBeforeColon,
        colon: colon,
        body: self.parseExpression(),
        arena: self.arena
      )
    )
  }

  /// `QuantBound (, QuantBound)*`.
  mutating func parseQuantifierBoundList() -> RawQuantifierBoundListSyntax {
    var elements: [RawQuantifierBoundSyntax] = []
    var keepGoing: RawTokenSyntax? = nil
    var loopProgress = LoopProgressCondition()
    repeat {
      let binder: RawQuantifierBoundSyntax.Binder
      if self.at(.leftAngle) {
        binder = .tuple(self.parseIdentifierTuple())
      } else {
        binder = .names(self.parseNameList())
      }
      let (unexpectedBeforeInOperator, inOperator) = self.expectIn()
      let domain = self.parseExpression()
      keepGoing = self.consume(if: .comma)
      elements.append(
        RawQuantifierBoundSyntax(
          binder: binder,
          unexpectedBeforeInOperator,
          inOperator: inOperator,
          domain: domain,
          trailingComma: keepGoing,
          arena: self.arena
        )
      )
    } while keepGoing != nil && self.hasProgressed(&loopProgress)
    return RawQuantifierBoundListSyntax(elements: elements, arena: self.arena)
  }

  /// SANY's `<IN>` token.
  mutating func expectIn() -> (RawUnexpectedNodesSyntax?, RawTokenSyntax) {
    if self.currentToken.isIn {
      return (nil, self.consumeAnyToken())
    }
    return (nil, self.missingToken(.infixOperator, text: "\\in"))
  }

  /// SANY's `IdentifierTuple()`: `<< [Identifier (, Identifier)*] >>`.
  mutating func parseIdentifierTuple() -> RawIdentifierTupleSyntax {
    let leftAngle = self.consumeAnyToken()
    let names: RawNameListSyntax
    if self.at(.rightAngle) {
      names = RawNameListSyntax(elements: [], arena: self.arena)
    } else {
      names = self.parseNameList()
    }
    let (unexpectedBeforeRightAngle, rightAngle) = self.expect(.rightAngle)
    return RawIdentifierTupleSyntax(
      leftAngle: leftAngle,
      names: names,
      unexpectedBeforeRightAngle,
      rightAngle: rightAngle,
      arena: self.arena
    )
  }

  /// SANY's `IfThenElse()`.
  mutating func parseIfThenElse() -> RawIfExprSyntax {
    let ifKeyword = self.consumeAnyToken()
    let condition = self.parseExpression()
    let (unexpectedBeforeThenKeyword, thenKeyword) = self.expect(.keyword(.THEN))
    let thenBody = self.parseExpression()
    let (unexpectedBeforeElseKeyword, elseKeyword) = self.expect(.keyword(.ELSE))
    let elseBody = self.parseExpression()
    return RawIfExprSyntax(
      ifKeyword: ifKeyword,
      condition: condition,
      unexpectedBeforeThenKeyword,
      thenKeyword: thenKeyword,
      thenBody: thenBody,
      unexpectedBeforeElseKeyword,
      elseKeyword: elseKeyword,
      elseBody: elseBody,
      arena: self.arena
    )
  }

  /// SANY's `caseSep()`: a `[]` right of the current junction list.
  var atCaseSeparator: Bool {
    mutating get {
      return self.at(.caseSeparator) && self.isAboveCurrent
    }
  }

  /// SANY's `Case()`: `CASE CaseArm ([] CaseArm)* [[] OtherArm]`.
  mutating func parseCase() -> RawCaseExprSyntax {
    let caseKeyword = self.consumeAnyToken()
    var arms: [RawCaseArmListSyntax.Element] = [.caseArm(self.parseCaseArm(caseSeparator: nil))]
    var loopProgress = LoopProgressCondition()
    while self.atCaseSeparator && !self.peek().isKeyword(.OTHER) && self.hasProgressed(&loopProgress) {
      let separator = self.consumeAnyToken()
      arms.append(.caseArm(self.parseCaseArm(caseSeparator: separator)))
    }
    if self.atCaseSeparator {
      let separator = self.consumeAnyToken()
      let (unexpectedBeforeOtherKeyword, otherKeyword) = self.expect(.keyword(.OTHER))
      let (unexpectedBeforeArrow, arrow) = self.expect(.arrow)
      arms.append(
        .otherArm(
          RawOtherArmSyntax(
            caseSeparator: separator,
            unexpectedBeforeOtherKeyword,
            otherKeyword: otherKeyword,
            unexpectedBeforeArrow,
            arrow: arrow,
            value: self.parseExpression(),
            arena: self.arena
          )
        )
      )
    }
    return RawCaseExprSyntax(
      caseKeyword: caseKeyword,
      arms: RawCaseArmListSyntax(elements: arms, arena: self.arena),
      arena: self.arena
    )
  }

  /// SANY's `CaseArm()`: `Expression -> Expression`.
  mutating func parseCaseArm(caseSeparator: RawTokenSyntax?) -> RawCaseArmSyntax {
    let condition = self.parseExpression()
    let (unexpectedBeforeArrow, arrow) = self.expect(.arrow)
    return RawCaseArmSyntax(
      caseSeparator: caseSeparator,
      condition: condition,
      unexpectedBeforeArrow,
      arrow: arrow,
      value: self.parseExpression(),
      arena: self.arena
    )
  }

  /// SANY's `LetIn()`: `LET LetDefinitions IN Expression`.
  mutating func parseLetIn() -> RawLetExprSyntax {
    let letKeyword = self.consumeAnyToken()
    if !self.atOperatorOrFunctionDefinition {
      // In a module, SANY's belchDEF after the enclosing `==` has already
      // marked the head of the LET's first definition. A PlusCal statement
      // (which pcal.trans puts inside an action `Label ==`) or an expression
      // parsed on its own has no enclosing `==`, so mark it here. In a module
      // this finds the same head SANY's scan stopped at.
      self.belchDEF()
    }
    var definitions: [RawLetDefinitionListSyntax.Element] = []
    var loopProgress = LoopProgressCondition()
    while self.hasProgressed(&loopProgress) {
      if self.atOperatorOrFunctionDefinition {
        switch self.parseDefinition() {
        case .operatorDecl(let node): definitions.append(.operatorDecl(node))
        case .functionDecl(let node): definitions.append(.functionDecl(node))
        case .moduleDefinitionDecl(let node): definitions.append(.moduleDefinitionDecl(node))
        }
      } else if self.at(.keyword(.RECURSIVE)) {
        definitions.append(.recursiveDecl(self.parseRecursiveDeclaration()))
      } else {
        break
      }
    }
    let (unexpectedBeforeInKeyword, inKeyword) = self.expect(.keyword(.IN))
    return RawLetExprSyntax(
      letKeyword: letKeyword,
      definitions: RawLetDefinitionListSyntax(elements: definitions, arena: self.arena),
      unexpectedBeforeInKeyword,
      inKeyword: inKeyword,
      body: self.parseExpression(),
      arena: self.arena
    )
  }

  /// SANY's `UnboundOrBoundChoose()`.
  mutating func parseChoose() -> RawChooseExprSyntax {
    let chooseKeyword = self.consumeAnyToken()
    let binder: RawChooseExprSyntax.Binder
    if self.at(.leftAngle) {
      binder = .tuple(self.parseIdentifierTuple())
    } else {
      binder = .name(self.expectName().1)
    }
    let bound = self.parseMaybeBound()
    let (unexpectedBeforeColon, colon) = self.expect(.colon)
    return RawChooseExprSyntax(
      chooseKeyword: chooseKeyword,
      binder: binder,
      bound: bound,
      unexpectedBeforeColon,
      colon: colon,
      predicate: self.parseExpression(),
      arena: self.arena
    )
  }

  /// SANY's `MaybeBound()`: `[\in Expression]`.
  mutating func parseMaybeBound() -> RawBoundClauseSyntax? {
    guard self.currentToken.isIn else {
      return nil
    }
    let inOperator = self.consumeAnyToken()
    return RawBoundClauseSyntax(inOperator: inOperator, domain: self.parseExpression(), arena: self.arena)
  }
}

// MARK: Bracketed expressions

extension Parser {
  enum BracketedExpression {
    case expression(RawExprSyntax)
    /// SANY's N_FcnAppl from `SBracketCases()`: `[e, ...]`, a postfix
    /// function application operator.
    case functionApplication(
      leftSquare: RawTokenSyntax,
      arguments: RawExprListSyntax,
      unexpectedBeforeRightSquare: RawUnexpectedNodesSyntax?,
      rightSquare: RawTokenSyntax
    )
  }

  /// The tokens that start SANY's `ParenthesesExpression()`.
  var atParenthesesExpressionStart: Bool {
    mutating get {
      switch self.currentToken.rawTokenKind {
      case .leftParen, .leftBrace, .leftSquare, .leftAngle: return true
      case .keyword: return self.currentToken.isKeyword(.WF_) || self.currentToken.isKeyword(.SF_)
      default: return false
      }
    }
  }

  /// SANY's `ParenthesesExpression()`.
  mutating func parseParenthesesExpression() -> BracketedExpression {
    switch self.currentToken.rawTokenKind {
    case .leftParen: return .expression(RawExprSyntax(self.parseParenExpression()))
    case .leftBrace: return .expression(self.parseBraceCases())
    case .leftSquare: return self.parseSquareBracketCases()
    case .leftAngle: return .expression(self.parseTupleOrAction())
    default: return .expression(RawExprSyntax(self.parseFairnessExpression()))
    }
  }

  /// SANY's `ParenExpr()`.
  mutating func parseParenExpression() -> RawParenExprSyntax {
    let leftParen = self.consumeAnyToken()
    let expression = self.parseExpression()
    let (unexpectedBeforeRightParen, rightParen) = self.expect(.rightParen)
    return RawParenExprSyntax(
      leftParen: leftParen,
      expression: expression,
      unexpectedBeforeRightParen,
      rightParen: rightParen,
      arena: self.arena
    )
  }

  /// SANY's `matchFcnConst()`: whether the tokens after `{` or `[` begin
  /// `<< ... >> \in` or `Identifier (, Identifier)* \in`, with no `@`.
  func matchFcnConst() -> Bool {
    var lookahead = self.lookahead()
    if lookahead.at(.leftAngle) {
      var count = 1
      var sawAt = false
      lookahead.consumeAnyToken()
      while count != 0 {
        let t = lookahead.currentToken
        if t.rawTokenKind == .endOfFile { return false }
        if t.rawTokenKind == .leftAngle { count += 1 }
        if t.rawTokenKind == .rightAngle { count -= 1 }
        if t.isAt { sawAt = true }
        lookahead.consumeAnyToken()
      }
      if sawAt { return false }
      return lookahead.currentToken.isIn
    }
    guard lookahead.at(.identifier), !lookahead.currentToken.isAt else {
      return false
    }
    lookahead.consumeAnyToken()
    var loopProgress = LoopProgressCondition()
    while lookahead.at(.comma) && lookahead.hasProgressed(&loopProgress) {
      lookahead.consumeAnyToken()
      guard lookahead.at(.identifier), !lookahead.currentToken.isAt else {
        return false
      }
      lookahead.consumeAnyToken()
    }
    return lookahead.currentToken.isIn
  }

  /// Whether the tokens ahead are `IdentifierTuple()` or `IDENTIFIER`,
  /// followed by a token of `kind`.
  func atBinder(followedBy kind: RawTokenKind) -> Bool {
    var lookahead = self.lookahead()
    if lookahead.at(.identifier) {
      lookahead.consumeAnyToken()
      return lookahead.at(TokenSpec(kind))
    }
    guard lookahead.at(.leftAngle) else {
      return false
    }
    lookahead.consumeAnyToken()
    if lookahead.at(.identifier) {
      lookahead.consumeAnyToken()
      var loopProgress = LoopProgressCondition()
      while lookahead.at(.comma) && lookahead.hasProgressed(&loopProgress) {
        lookahead.consumeAnyToken()
        guard lookahead.at(.identifier) else { return false }
        lookahead.consumeAnyToken()
      }
    }
    guard lookahead.at(.rightAngle) else {
      return false
    }
    lookahead.consumeAnyToken()
    return lookahead.at(TokenSpec(kind))
  }

  /// SANY's `BraceCases()`: set enumeration, subset or set of all.
  mutating func parseBraceCases() -> RawExprSyntax {
    let leftBrace = self.consumeAnyToken()
    if self.at(.rightBrace) {
      return RawExprSyntax(
        RawSetEnumerationExprSyntax(
          leftBrace: leftBrace,
          elements: RawExprListSyntax(elements: [], arena: self.arena),
          rightBrace: self.consumeAnyToken(),
          arena: self.arena
        )
      )
    }

    if self.matchFcnConst() {
      // `{x \in S : P}`, or an enumeration starting with `x \in S`.
      let binderToken: RawTokenSyntax?
      let binderTuple: RawIdentifierTupleSyntax?
      if self.at(.leftAngle) {
        binderTuple = self.parseIdentifierTuple()
        binderToken = nil
      } else {
        binderToken = self.expectName().1
        binderTuple = nil
      }
      let (unexpectedBeforeInOperator, inOperator) = self.expectIn()
      let domain = self.parseExpression()
      if let colon = self.consume(if: .colon) {
        let predicate = self.parseExpression()
        let (unexpectedBeforeRightBrace, rightBrace) = self.expect(.rightBrace)
        let binder: RawSubsetOfExprSyntax.Binder = binderTuple.map { .tuple($0) } ?? .name(binderToken!)
        return RawExprSyntax(
          RawSubsetOfExprSyntax(
            leftBrace: leftBrace,
            binder: binder,
            unexpectedBeforeInOperator,
            inOperator: inOperator,
            domain: domain,
            colon: colon,
            predicate: predicate,
            unexpectedBeforeRightBrace,
            rightBrace: rightBrace,
            arena: self.arena
          )
        )
      }
      // SANY reassembles `x \in S` as an N_InfixExpr element.
      let binderExpr: RawExprSyntax
      if let binderTuple {
        binderExpr = RawExprSyntax(self.tupleExpression(binderTuple))
      } else {
        binderExpr = RawExprSyntax(
          RawGeneralIdentifierExprSyntax(
            prefixElements: RawIdPrefixElementListSyntax(elements: [], arena: self.arena),
            name: binderToken,
            arena: self.arena
          )
        )
      }
      let first = RawInfixOperatorExprSyntax(
        leftOperand: binderExpr,
        unexpectedBeforeInOperator,
        operator: inOperator,
        rightOperand: domain,
        arena: self.arena
      )
      var elements: [RawExpressionElementSyntax] = []
      var keepGoing = self.consume(if: .comma)
      elements.append(RawExpressionElementSyntax(expression: first, trailingComma: keepGoing, arena: self.arena))
      var loopProgress = LoopProgressCondition()
      while keepGoing != nil && self.hasProgressed(&loopProgress) {
        let expression = self.parseExpression()
        keepGoing = self.consume(if: .comma)
        elements.append(RawExpressionElementSyntax(expression: expression, trailingComma: keepGoing, arena: self.arena))
      }
      let (unexpectedBeforeRightBrace, rightBrace) = self.expect(.rightBrace)
      return RawExprSyntax(
        RawSetEnumerationExprSyntax(
          leftBrace: leftBrace,
          elements: RawExprListSyntax(elements: elements, arena: self.arena),
          unexpectedBeforeRightBrace,
          rightBrace: rightBrace,
          arena: self.arena
        )
      )
    }

    if !self.atBinder(followedBy: .comma) && self.atBinder(followedBy: .colon) {
      // `{e : x \in S}` whose element is a name or tuple of names.
      return self.parseSetOfAll(leftBrace: leftBrace, element: self.parseExpression())
    }

    let first = self.parseExpression()
    if !self.atBinder(followedBy: .comma) && self.at(.colon) {
      return self.parseSetOfAll(leftBrace: leftBrace, element: first)
    }
    var elements: [RawExpressionElementSyntax] = []
    var keepGoing = self.consume(if: .comma)
    elements.append(RawExpressionElementSyntax(expression: first, trailingComma: keepGoing, arena: self.arena))
    var loopProgress = LoopProgressCondition()
    while keepGoing != nil && self.hasProgressed(&loopProgress) {
      let expression = self.parseExpression()
      keepGoing = self.consume(if: .comma)
      elements.append(RawExpressionElementSyntax(expression: expression, trailingComma: keepGoing, arena: self.arena))
    }
    let (unexpectedBeforeRightBrace, rightBrace) = self.expect(.rightBrace)
    return RawExprSyntax(
      RawSetEnumerationExprSyntax(
        leftBrace: leftBrace,
        elements: RawExprListSyntax(elements: elements, arena: self.arena),
        unexpectedBeforeRightBrace,
        rightBrace: rightBrace,
        arena: self.arena
      )
    )
  }

  /// The rest of `{e : QuantBound (, QuantBound)*}`.
  mutating func parseSetOfAll(leftBrace: RawTokenSyntax, element: RawExprSyntax) -> RawExprSyntax {
    let (unexpectedBeforeColon, colon) = self.expect(.colon)
    let bounds = self.parseQuantifierBoundList()
    let (unexpectedBeforeRightBrace, rightBrace) = self.expect(.rightBrace)
    return RawExprSyntax(
      RawSetOfAllExprSyntax(
        leftBrace: leftBrace,
        element: element,
        unexpectedBeforeColon,
        colon: colon,
        bounds: bounds,
        unexpectedBeforeRightBrace,
        rightBrace: rightBrace,
        arena: self.arena
      )
    )
  }

  /// SANY's `SBracketCases()`: function constructor, record constructor,
  /// record set, function application, function set, `EXCEPT`, or `[A]_v`.
  mutating func parseSquareBracketCases() -> BracketedExpression {
    let leftSquare = self.consumeAnyToken()

    if self.matchFcnConst() {
      let bounds = self.parseQuantifierBoundList()
      let (unexpectedBeforeMapsTo, mapsTo) = self.expect(.mapsTo)
      let body = self.parseExpression()
      let (unexpectedBeforeRightSquare, rightSquare) = self.expect(.rightSquare)
      return .expression(
        RawExprSyntax(
          RawFunctionConstructorExprSyntax(
            leftSquare: leftSquare,
            bounds: bounds,
            unexpectedBeforeMapsTo,
            mapsTo: mapsTo,
            body: body,
            unexpectedBeforeRightSquare,
            rightSquare: rightSquare,
            arena: self.arena
          )
        )
      )
    }

    let next = self.peek()
    if next.rawTokenKind == .mapsTo && (self.at(.identifier) || self.currentToken.isFieldNameToken) {
      // Only the first field name may be a re-kinded keyword.
      var elements: [RawRecordFieldSyntax] = []
      var keepGoing: RawTokenSyntax? = nil
      var isFirst = true
      var loopProgress = LoopProgressCondition()
      repeat {
        let (unexpectedBeforeName, name) = self.expectName(allowingFieldNames: isFirst)
        isFirst = false
        let (unexpectedBeforeMapsTo, mapsTo) = self.expect(.mapsTo)
        let value = self.parseExpression()
        keepGoing = self.consume(if: .comma)
        elements.append(
          RawRecordFieldSyntax(
            unexpectedBeforeName,
            name: name,
            unexpectedBeforeMapsTo,
            mapsTo: mapsTo,
            value: value,
            trailingComma: keepGoing,
            arena: self.arena
          )
        )
      } while keepGoing != nil && self.hasProgressed(&loopProgress)
      let (unexpectedBeforeRightSquare, rightSquare) = self.expect(.rightSquare)
      return .expression(
        RawExprSyntax(
          RawRecordConstructorExprSyntax(
            leftSquare: leftSquare,
            fields: RawRecordFieldListSyntax(elements: elements, arena: self.arena),
            unexpectedBeforeRightSquare,
            rightSquare: rightSquare,
            arena: self.arena
          )
        )
      )
    }

    if next.rawTokenKind == .colon && self.at(.identifier) {
      var elements: [RawRecordFieldSetSyntax] = []
      var keepGoing: RawTokenSyntax? = nil
      var loopProgress = LoopProgressCondition()
      repeat {
        let (unexpectedBeforeName, name) = self.expectName()
        let (unexpectedBeforeColon, colon) = self.expect(.colon)
        let domain = self.parseExpression()
        keepGoing = self.consume(if: .comma)
        elements.append(
          RawRecordFieldSetSyntax(
            unexpectedBeforeName,
            name: name,
            unexpectedBeforeColon,
            colon: colon,
            domain: domain,
            trailingComma: keepGoing,
            arena: self.arena
          )
        )
      } while keepGoing != nil && self.hasProgressed(&loopProgress)
      let (unexpectedBeforeRightSquare, rightSquare) = self.expect(.rightSquare)
      return .expression(
        RawExprSyntax(
          RawRecordSetExprSyntax(
            leftSquare: leftSquare,
            fields: RawRecordFieldSetListSyntax(elements: elements, arena: self.arena),
            unexpectedBeforeRightSquare,
            rightSquare: rightSquare,
            arena: self.arena
          )
        )
      )
    }

    let first = self.parseExpression()
    if let arrow = self.consume(if: .arrow) {
      let codomain = self.parseExpression()
      let (unexpectedBeforeRightSquare, rightSquare) = self.expect(.rightSquare)
      return .expression(
        RawExprSyntax(
          RawFunctionSetExprSyntax(
            leftSquare: leftSquare,
            domain: first,
            arrow: arrow,
            codomain: codomain,
            unexpectedBeforeRightSquare,
            rightSquare: rightSquare,
            arena: self.arena
          )
        )
      )
    }
    if let exceptKeyword = self.consume(if: .keyword(.EXCEPT)) {
      var elements: [RawExceptSpecSyntax] = []
      var keepGoing: RawTokenSyntax? = nil
      var loopProgress = LoopProgressCondition()
      repeat {
        let spec = self.parseExceptSpec()
        keepGoing = self.consume(if: .comma)
        elements.append(
          RawExceptSpecSyntax(
            spec.bang.0,
            bang: spec.bang.1,
            components: spec.components,
            spec.equal.0,
            equal: spec.equal.1,
            value: spec.value,
            trailingComma: keepGoing,
            arena: self.arena
          )
        )
      } while keepGoing != nil && self.hasProgressed(&loopProgress)
      let (unexpectedBeforeRightSquare, rightSquare) = self.expect(.rightSquare)
      return .expression(
        RawExprSyntax(
          RawExceptExprSyntax(
            leftSquare: leftSquare,
            base: first,
            exceptKeyword: exceptKeyword,
            updates: RawExceptSpecListSyntax(elements: elements, arena: self.arena),
            unexpectedBeforeRightSquare,
            rightSquare: rightSquare,
            arena: self.arena
          )
        )
      )
    }
    if let rightDelimiter = self.consume(if: .rightSquareUnderscore) {
      let actions = RawExprListSyntax(
        elements: [RawExpressionElementSyntax(expression: first, trailingComma: nil, arena: self.arena)],
        arena: self.arena
      )
      return .expression(
        RawExprSyntax(
          RawActionExprSyntax(
            leftDelimiter: leftSquare,
            actions: actions,
            rightDelimiter: rightDelimiter,
            subscript: self.parseReducedExpression(),
            arena: self.arena
          )
        )
      )
    }

    // N_FcnAppl: `[e (, e)*]`.
    var elements: [RawExpressionElementSyntax] = []
    var keepGoing = self.consume(if: .comma)
    elements.append(RawExpressionElementSyntax(expression: first, trailingComma: keepGoing, arena: self.arena))
    var loopProgress = LoopProgressCondition()
    while keepGoing != nil && self.hasProgressed(&loopProgress) {
      let expression = self.parseExpression()
      keepGoing = self.consume(if: .comma)
      elements.append(RawExpressionElementSyntax(expression: expression, trailingComma: keepGoing, arena: self.arena))
    }
    let (unexpectedBeforeRightSquare, rightSquare) = self.expect(.rightSquare)
    return .functionApplication(
      leftSquare: leftSquare,
      arguments: RawExprListSyntax(elements: elements, arena: self.arena),
      unexpectedBeforeRightSquare: unexpectedBeforeRightSquare,
      rightSquare: rightSquare
    )
  }

  /// SANY's `ExceptSpec()`: `! ExceptComponent+ = Expression`.
  mutating func parseExceptSpec() -> (
    bang: (RawUnexpectedNodesSyntax?, RawTokenSyntax), components: RawExceptComponentListSyntax,
    equal: (RawUnexpectedNodesSyntax?, RawTokenSyntax), value: RawExprSyntax
  ) {
    let bang = self.expect(.bang)
    var components: [RawExceptComponentListSyntax.Element] = []
    var loopProgress = LoopProgressCondition()
    repeat {
      if let period = self.consume(if: .period) {
        let (unexpectedBeforeField, field) = self.expectFieldSelector()
        components.append(
          .exceptFieldComponent(
            RawExceptFieldComponentSyntax(period: period, unexpectedBeforeField, field: field, arena: self.arena)
          )
        )
      } else if let leftSquare = self.consume(if: .leftSquare) {
        let indices = self.parseExpressionList()
        let (unexpectedBeforeRightSquare, rightSquare) = self.expect(.rightSquare)
        components.append(
          .exceptIndexComponent(
            RawExceptIndexComponentSyntax(
              leftSquare: leftSquare,
              indices: indices,
              unexpectedBeforeRightSquare,
              rightSquare: rightSquare,
              arena: self.arena
            )
          )
        )
      } else {
        // `ExceptComponent()+` needs one component.
        if components.isEmpty {
          components.append(
            .exceptIndexComponent(
              RawExceptIndexComponentSyntax(
                leftSquare: self.missingToken(.leftSquare),
                indices: RawExprListSyntax(elements: [], arena: self.arena),
                rightSquare: self.missingToken(.rightSquare),
                arena: self.arena
              )
            )
          )
        }
        break
      }
    } while self.hasProgressed(&loopProgress)
    let equal: (RawUnexpectedNodesSyntax?, RawTokenSyntax)
    if self.currentToken.isEquals {
      equal = (nil, self.consumeAnyToken())
    } else {
      equal = (nil, self.missingToken(.infixOperator, text: "="))
    }
    return (bang, RawExceptComponentListSyntax(elements: components, arena: self.arena), equal, self.parseExpression())
  }

  /// SANY's `TupleOrAction()`: `<< [e (, e)*] >>` or `<< ... >>_ ReducedExpression`.
  mutating func parseTupleOrAction() -> RawExprSyntax {
    let leftAngle = self.consumeAnyToken()
    let elements: RawExprListSyntax
    if self.at(.rightAngle) || self.at(.rightAngleUnderscore) {
      elements = RawExprListSyntax(elements: [], arena: self.arena)
    } else {
      elements = self.parseExpressionList()
    }
    if let rightDelimiter = self.consume(if: .rightAngleUnderscore) {
      return RawExprSyntax(
        RawActionExprSyntax(
          leftDelimiter: leftAngle,
          actions: elements,
          rightDelimiter: rightDelimiter,
          subscript: self.parseReducedExpression(),
          arena: self.arena
        )
      )
    }
    let (unexpectedBeforeRightAngle, rightAngle) = self.expect(.rightAngle)
    return RawExprSyntax(
      RawTupleExprSyntax(
        leftAngle: leftAngle,
        elements: elements,
        unexpectedBeforeRightAngle,
        rightAngle: rightAngle,
        arena: self.arena
      )
    )
  }

  /// SANY's `NoOpExtension()`: `Identifier [OpArgs] [! NoOpExtension]`. SANY
  /// keeps the last arguments aside as its `FairnessHook`; they are returned
  /// separately.
  mutating func parseNoOpExtension() -> (RawGeneralIdentifierExprSyntax, RawArgumentClauseSyntax?) {
    var segments: [(name: RawTokenSyntax?, arguments: RawArgumentClauseSyntax?)] = []
    var bangs: [RawTokenSyntax] = []
    var loopProgress = LoopProgressCondition()
    repeat {
      let name = self.expectIdentifier().1
      let arguments = self.at(.leftParen) ? self.parseArgumentClause() : nil
      segments.append((name, arguments))
      guard let bang = self.consume(if: .bang) else {
        break
      }
      bangs.append(bang)
    } while self.hasProgressed(&loopProgress)
    return self.makeGeneralIdentifierParts(segments: segments, bangs: bangs)
  }

  /// SANY's `ReducedExpression()`: the subscript of an action or fairness
  /// expression.
  mutating func parseReducedExpression() -> RawExprSyntax {
    switch self.currentToken.rawTokenKind {
    case .identifier:
      let (generalIdentifier, arguments) = self.parseNoOpExtension()
      guard let arguments else {
        return RawExprSyntax(generalIdentifier)
      }
      return RawExprSyntax(
        RawOperatorApplicationExprSyntax(callee: generalIdentifier, arguments: arguments, arena: self.arena)
      )
    case .leftParen:
      return RawExprSyntax(self.parseParenExpression())
    case .leftBrace:
      return self.parseBraceCases()
    case .leftSquare:
      switch self.parseSquareBracketCases() {
      case .expression(let expr):
        return expr
      case .functionApplication(let leftSquare, let arguments, let unexpected, let rightSquare):
        let missing = RawExprSyntax(RawMissingExprSyntax(placeholder: self.missingToken(.identifier), arena: self.arena))
        return RawExprSyntax(
          RawFunctionApplicationExprSyntax(
            function: missing,
            leftSquare: leftSquare,
            arguments: arguments,
            unexpected,
            rightSquare: rightSquare,
            arena: self.arena
          )
        )
      }
    case .leftAngle:
      return self.parseTupleOrAction()
    default:
      return RawExprSyntax(RawMissingExprSyntax(placeholder: self.missingToken(.identifier), arena: self.arena))
    }
  }

  /// SANY's FairnessHook can come from the last NoOpExtension in a
  /// chain of action subscripts, as in WF_[A]_v(B). Only follow that
  /// chain, never calls inside the action body or a parenthesized term.
  private func takeFairnessHook(from expr: inout RawExprSyntax) -> RawArgumentClauseSyntax? {
    if let application = expr.as(RawOperatorApplicationExprSyntax.self) {
      expr = RawExprSyntax(application.callee)
      return application.arguments
    }
    guard let action = expr.as(RawActionExprSyntax.self) else { return nil }
    var frame = action.subscript
    guard let hook = takeFairnessHook(from: &frame) else { return nil }
    expr = RawExprSyntax(
      RawActionExprSyntax(
        leftDelimiter: action.leftDelimiter,
        actions: action.actions,
        rightDelimiter: action.rightDelimiter,
        subscript: frame,
        arena: self.arena
      )
    )
    return hook
  }

  /// SANY's `FairnessExpr()`: `(WF_ | SF_) ReducedExpression [( Expression )]`.
  mutating func parseFairnessExpression() -> RawFairnessExprSyntax {
    let fairnessSpecifier = self.consumeAnyToken()
    var subscriptExpr = self.parseReducedExpression()
    if self.at(.leftParen) {
      let leftParen = self.consumeAnyToken()
      let action = self.parseExpression()
      let (unexpectedBeforeRightParen, rightParen) = self.expect(.rightParen)
      return RawFairnessExprSyntax(
        fairnessSpecifier: fairnessSpecifier,
        subscript: subscriptExpr,
        leftParen: leftParen,
        action: action,
        unexpectedBeforeRightParen,
        rightParen: rightParen,
        arena: self.arena
      )
    }

    let hook = self.takeFairnessHook(from: &subscriptExpr)
    if let hook, let argument = hook.arguments.elements.first, hook.arguments.elements.count == 1,
      let action = argument.value.as(RawExprSyntax.self)
    {
      return RawFairnessExprSyntax(
        fairnessSpecifier: fairnessSpecifier,
        subscript: subscriptExpr,
        leftParen: hook.leftParen,
        action: action,
        hook.unexpectedBetweenArgumentsAndRightParen,
        rightParen: hook.rightParen,
        arena: self.arena
      )
    }
    // SANY: "Ill-structured fairness expression".
    var unexpected: RawUnexpectedNodesSyntax? = nil
    if let hook {
      unexpected = RawUnexpectedNodesSyntax([hook], arena: self.arena)
    }
    return RawFairnessExprSyntax(
      fairnessSpecifier: fairnessSpecifier,
      subscript: subscriptExpr,
      unexpected,
      leftParen: self.missingToken(.leftParen),
      action: RawMissingExprSyntax(placeholder: self.missingToken(.identifier), arena: self.arena),
      rightParen: self.missingToken(.rightParen),
      arena: self.arena
    )
  }
}

extension Parser {
  /// The tuple expression `<<a, b>>` spelled by an identifier tuple binder,
  /// for SANY's reassembled `<<a, b>> \in S` set element.
  func tupleExpression(_ tuple: RawIdentifierTupleSyntax) -> RawTupleExprSyntax {
    let elements = tuple.names.elements.map { element in
      RawExpressionElementSyntax(
        expression: RawGeneralIdentifierExprSyntax(
          prefixElements: RawIdPrefixElementListSyntax(elements: [], arena: self.arena),
          element.unexpectedBeforeName,
          name: element.name,
          arena: self.arena
        ),
        trailingComma: element.trailingComma,
        arena: self.arena
      )
    }
    return RawTupleExprSyntax(
      tuple.unexpectedBeforeLeftAngle,
      leftAngle: tuple.leftAngle,
      tuple.unexpectedBetweenLeftAngleAndNames,
      elements: RawExprListSyntax(elements: elements, arena: self.arena),
      tuple.unexpectedBetweenNamesAndRightAngle,
      rightAngle: tuple.rightAngle,
      tuple.unexpectedAfterRightAngle,
      arena: self.arena
    )
  }
}
