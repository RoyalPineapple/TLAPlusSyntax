//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
// The grammar is pcal's ParseAlgorithm.java at tlaplus 5e4bb0c (MIT License,
// LICENSES/TLAPlus.txt); the functions name the methods they port.
//
//===----------------------------------------------------------------------===//

#if compiler(>=6)
@_spi(RawSyntax) internal import TLAPlusSyntax
#else
@_spi(RawSyntax) import TLAPlusSyntax
#endif

extension Parser {
  /// Puts the lexer in PlusCal mode, as pcal's Tokenize lexes an algorithm.
  mutating func enterPlusCal() {
    guard !self.inPlusCal else { return }
    self.inPlusCal = true
    self.lexemes.perform(stateTransition: .push(newState: .plusCal), currentToken: &self.currentToken)
  }

  /// pcal's `getAlgorithm`: `--algorithm` or `--fair algorithm`, the name,
  /// declarations, definitions, macros, procedures, and processes or a body.
  mutating func parseAlgorithm(version15: Bool = false) -> RawAlgorithmSyntax {
    self.enterPlusCal()
    let (unexpectedBeforeDashes, dashes) = self.expectOperator("--")
    let fairKeyword = self.consume(if: .keyword(.fair))
    let (unexpectedBeforeAlgorithmKeyword, algorithmKeyword) = self.expect(.keyword(.algorithm))
    let (unexpectedBeforeName, name) = self.expectIdentifier()
    let leftBrace = self.consume(if: .leftBrace)
    self.plusCalUsesBraces = leftBrace != nil

    let variables = self.atPlusCalVariables ? self.parseAlgorithmVariables(stoppingAtProcedureBody: false) : nil
    let define = self.at(.keyword(.define)) ? self.parseDefineBlock() : nil
    var macros: [RawMacroDeclSyntax] = []
    var loopProgress = LoopProgressCondition()
    while self.at(.keyword(.macro)), self.hasProgressed(&loopProgress) {
      macros.append(self.parseMacroDeclaration())
    }
    var procedures: [RawProcedureDeclSyntax] = []
    while self.at(.keyword(.procedure)), self.hasProgressed(&loopProgress) {
      procedures.append(self.parseProcedureDeclaration())
    }
    var processes: [RawProcessDeclSyntax] = []
    var body: RawAlgorithmBodySyntax? = nil
    if self.atProcess {
      while self.atProcess, self.hasProgressed(&loopProgress) {
        processes.append(self.parseProcessDeclaration())
      }
    } else {
      // ParseAlgorithm.getAlgorithm permits fair and fair+ here only in 1.5.
      // Test for a process first, since it can have the same prefix.
      let bodyFair = version15 ? self.consume(if: .keyword(.fair)) : nil
      let fairnessPlus = bodyFair != nil && self.atOperator("+") ? self.consumeAnyToken() : nil
      let (unexpectedBeforeBodyStart, bodyStart) = self.expectBodyStart()
      let statements = self.parseStatementList()
      let (unexpectedBeforeRightBrace, rightBrace) =
        self.plusCalUsesBraces ? self.expect(.rightBrace) : (nil, nil)
      body = RawAlgorithmBodySyntax(
        bodyFair == nil ? unexpectedBeforeBodyStart : nil,
        fairKeyword: bodyFair,
        fairnessPlus: fairnessPlus,
        bodyFair == nil ? nil : unexpectedBeforeBodyStart,
        bodyStart: bodyStart,
        statements: statements,
        unexpectedBeforeRightBrace,
        rightBrace: rightBrace,
        arena: self.arena
      )
    }
    var unexpectedBeforeEnd: RawUnexpectedNodesSyntax? = nil
    var endKeyword: RawTokenSyntax? = nil
    var unexpectedBeforeEndAlgorithm: RawUnexpectedNodesSyntax? = nil
    var endAlgorithmKeyword: RawTokenSyntax? = nil
    var unexpectedBeforeRightBrace: RawUnexpectedNodesSyntax? = nil
    var rightBrace: RawTokenSyntax? = nil
    if self.plusCalUsesBraces {
      (unexpectedBeforeRightBrace, rightBrace) = self.expect(.rightBrace)
    } else {
      (unexpectedBeforeEnd, endKeyword) = self.expect(.keyword(.end))
      (unexpectedBeforeEndAlgorithm, endAlgorithmKeyword) = self.expect(.keyword(.algorithm))
    }
    return RawAlgorithmSyntax(
      unexpectedBeforeDashes,
      dashes: dashes,
      fairKeyword: fairKeyword,
      unexpectedBeforeAlgorithmKeyword,
      algorithmKeyword: algorithmKeyword,
      unexpectedBeforeName,
      name: name,
      leftBrace: leftBrace,
      variables: variables,
      define: define,
      macros: RawMacroDeclListSyntax(elements: macros, arena: self.arena),
      procedures: RawProcedureDeclListSyntax(elements: procedures, arena: self.arena),
      processes: RawProcessDeclListSyntax(elements: processes, arena: self.arena),
      body: body,
      unexpectedBeforeEnd,
      endKeyword: endKeyword,
      unexpectedBeforeEndAlgorithm,
      endAlgorithmKeyword: endAlgorithmKeyword,
      unexpectedBeforeRightBrace,
      rightBrace: rightBrace,
      arena: self.arena
    )
  }

  /// A statement on its own, as for `StmtSyntax("x := 1;")`. Use p-syntax
  /// unless the statement is explicitly enclosed in braces.
  mutating func parseStatement() -> RawStmtSyntax {
    self.enterPlusCal()
    return self.parsePlusCalStatement(standalone: true)
  }

  /// A braced statement sequence implies c-syntax even without the
  /// enclosing algorithm header that normally selects the dialect.
  mutating func parseStandaloneBlockStatement() -> RawBlockStmtSyntax {
    self.enterPlusCal()
    let previous = self.plusCalUsesBraces
    self.plusCalUsesBraces = true
    defer { self.plusCalUsesBraces = previous }
    return self.parseBlockStatement()
  }

  // MARK: - Declarations

  /// The `(c)` of pcal's `PeekAtAlgToken(1).equals(c)` for an operator.
  mutating func atOperator(_ text: SyntaxText) -> Bool {
    switch self.currentToken.rawTokenKind {
    case .infixOperator, .prefixOperator, .postfixOperator:
      return self.currentToken.tokenText == text
    default:
      return false
    }
  }

  mutating func expectOperator(_ text: SyntaxText) -> (RawUnexpectedNodesSyntax?, RawTokenSyntax) {
    if self.atOperator(text) {
      return (nil, self.consumeAnyToken())
    }
    return (nil, self.missingToken(.infixOperator, text: text))
  }

  /// pcal's `GobbleEqualOrIf`: `=` or `\in` (`∈`).
  mutating func expectBinder(allowingIn: Bool = true) -> (RawUnexpectedNodesSyntax?, RawTokenSyntax) {
    if self.atOperator("=") || (allowingIn && (self.atOperator("\\in") || self.atOperator("∈"))) {
      return (nil, self.consumeAnyToken())
    }
    return (nil, self.missingToken(.infixOperator, text: "="))
  }

  var atBinder: Bool {
    mutating get { self.atOperator("=") || self.atOperator("\\in") || self.atOperator("∈") }
  }

  var atPlusCalVariables: Bool {
    mutating get { self.at(.keyword(.variable)) || self.at(.keyword(.variables)) }
  }

  /// `fair process`, `fair + process` or `process`.
  var atProcess: Bool {
    mutating get {
      if self.at(.keyword(.process)) {
        return true
      }
      guard self.at(.keyword(.fair)) else {
        return false
      }
      var lookahead = self.lookahead()
      lookahead.consumeAnyToken()
      if lookahead.at(.keyword(.process)) {
        return true
      }
      guard lookahead.currentToken.tokenText == "+" else {
        return false
      }
      lookahead.consumeAnyToken()
      return lookahead.at(.keyword(.process))
    }
  }

  /// pcal's `GetVarDecls` (algorithm and process variables) and
  /// `GetPVarDecls` (procedure variables, initialized with `=` only).
  mutating func parseAlgorithmVariables(stoppingAtProcedureBody procedureVariables: Bool) -> RawAlgorithmVariablesSyntax {
    let variablesKeyword = self.consumeAnyToken()
    var elements: [RawAlgorithmVariableSyntax] = []
    var loopProgress = LoopProgressCondition()
    while !self.atVariablesEnd(procedureVariables: procedureVariables), self.hasProgressed(&loopProgress) {
      let (unexpectedBeforeName, name) = self.expectAlgorithmToken()
      var binder: RawTokenSyntax? = nil
      var initialValue: RawExprSyntax? = nil
      if procedureVariables ? self.atOperator("=") : self.atBinder {
        binder = self.consumeAnyToken()
        initialValue = self.parseExpression()
      }
      let separator = self.consumeCommaOrSemicolon()
      elements.append(
        RawAlgorithmVariableSyntax(
          unexpectedBeforeName,
          name: name,
          binder: binder,
          initialValue: initialValue,
          separator: separator,
          arena: self.arena
        )
      )
    }
    return RawAlgorithmVariablesSyntax(
      variablesSpecifier: variablesKeyword,
      variables: RawAlgorithmVariableListSyntax(elements: elements, arena: self.arena),
      arena: self.arena
    )
  }

  /// pcal's `GetAlgToken()` where a name is expected: pcal takes whatever
  /// token comes next as the name, so a token that is not an identifier is
  /// consumed as unexpected before a missing name.
  mutating func expectAlgorithmToken() -> (RawUnexpectedNodesSyntax?, RawTokenSyntax) {
    let (unexpected, name) = self.expectIdentifier()
    if unexpected != nil || !name.isMissing || self.at(.endOfFile) {
      return (unexpected, name)
    }
    return (RawUnexpectedNodesSyntax([self.consumeAnyToken()], arena: self.arena), name)
  }

  mutating func atVariablesEnd(procedureVariables: Bool) -> Bool {
    if self.at(.keyword(.begin)) || self.at(.leftBrace) || self.at(.endOfFile) {
      return true
    }
    if procedureVariables {
      return false
    }
    return self.at(.keyword(.procedure)) || self.at(.keyword(.process)) || self.at(.keyword(.fair))
      || self.at(.keyword(.define)) || self.at(.keyword(.macro))
  }

  /// pcal's `GobbleCommaOrSemicolon`.
  mutating func consumeCommaOrSemicolon() -> RawTokenSyntax? {
    if let comma = self.consume(if: .comma) {
      return comma
    }
    return self.consumeSemicolon()
  }

  /// pcal's `GobbleThis(";")`: a `;` may be left out before a token that
  /// cannot continue the previous statement.
  mutating func consumeSemicolon() -> RawTokenSyntax? {
    if let semicolon = self.consume(if: .semicolon) {
      return semicolon
    }
    if self.at(.leftBrace) || self.at(.rightBrace) || self.at(.endOfFile) {
      return nil
    }
    for keyword: Keyword in [.end, .begin, .else, .elsif, .or, .do, .macro, .procedure, .process, .fair, .define]
    where self.at(.keyword(keyword)) {
      return nil
    }
    return self.missingToken(.semicolon)
  }

  /// `define` and TLA+ definitions, up to `end define` or `}`.
  mutating func parseDefineBlock() -> RawDefineBlockSyntax {
    let defineKeyword = self.consumeAnyToken()
    let (unexpectedBeforeLeftBrace, leftBrace) = self.plusCalUsesBraces ? self.expect(.leftBrace) : (nil, nil)
    self.belchDEF()
    var units: [RawDeclSyntax] = []
    var loopProgress = LoopProgressCondition()
    while !self.at(.keyword(.end)), !self.at(.rightBrace), !self.at(.endOfFile), self.hasProgressed(&loopProgress) {
      let start = self.lexemes.offsetToStart(self.currentToken)
      if let unit = self.parseUnit(), self.lexemes.offsetToStart(self.currentToken) != start {
        units.append(unit)
      } else {
        // No unit starts here, or the definition head is a PlusCal keyword
        // (`Bound begin == 3`) that the definition does not consume.
        units.append(RawDeclSyntax(self.parseUnexpectedDefinitionTokens()))
      }
    }
    var unexpectedBeforeRightBrace: RawUnexpectedNodesSyntax? = nil
    var rightBrace: RawTokenSyntax? = nil
    var unexpectedBeforeEnd: RawUnexpectedNodesSyntax? = nil
    var endKeyword: RawTokenSyntax? = nil
    var unexpectedBeforeEndDefine: RawUnexpectedNodesSyntax? = nil
    var endDefineKeyword: RawTokenSyntax? = nil
    if self.plusCalUsesBraces {
      (unexpectedBeforeRightBrace, rightBrace) = self.expect(.rightBrace)
    } else {
      (unexpectedBeforeEnd, endKeyword) = self.expect(.keyword(.end))
      (unexpectedBeforeEndDefine, endDefineKeyword) = self.expect(.keyword(.define))
    }
    return RawDefineBlockSyntax(
      defineKeyword: defineKeyword,
      unexpectedBeforeLeftBrace,
      leftBrace: leftBrace,
      definitions: RawUnitListSyntax(elements: units, arena: self.arena),
      unexpectedBeforeRightBrace,
      rightBrace: rightBrace,
      unexpectedBeforeEnd,
      endKeyword: endKeyword,
      unexpectedBeforeEndDefine,
      endDefineKeyword: endDefineKeyword,
      semicolon: self.consumeSemicolon(),
      arena: self.arena
    )
  }

  /// Tokens in a `define` block that start no definition, up to one that
  /// does or the block's end.
  mutating func parseUnexpectedDefinitionTokens() -> RawMissingDeclSyntax {
    var unexpected: [RawTokenSyntax] = []
    var loopProgress = LoopProgressCondition()
    repeat {
      unexpected.append(self.consumeAnyToken())
    } while !self.at(.keyword(.end)) && !self.at(.rightBrace) && !self.at(.endOfFile)
      && !self.atOperatorOrFunctionDefinition && self.hasProgressed(&loopProgress)
    return RawMissingDeclSyntax(
      RawUnexpectedNodesSyntax(unexpected, arena: self.arena),
      placeholder: self.missingToken(.identifier),
      arena: self.arena
    )
  }

  /// `begin` in the p-syntax, `{` in the c-syntax.
  mutating func expectBodyStart() -> (RawUnexpectedNodesSyntax?, RawTokenSyntax) {
    self.plusCalUsesBraces ? self.expect(.leftBrace) : self.expect(.keyword(.begin))
  }

  /// pcal's `GobbleEndOrRightBrace`: `end kind` in the p-syntax, `}` in the
  /// c-syntax.
  mutating func expectBodyEnd(
    _ kind: Keyword
  ) -> (RawUnexpectedNodesSyntax?, RawTokenSyntax, RawUnexpectedNodesSyntax?, RawTokenSyntax?) {
    if self.plusCalUsesBraces {
      let (unexpected, rightBrace) = self.expect(.rightBrace)
      return (unexpected, rightBrace, nil, nil)
    }
    let (unexpectedBeforeEnd, endKeyword) = self.expect(.keyword(.end))
    let (unexpectedBeforeKind, kindKeyword) = self.expect(.keyword(kind))
    return (unexpectedBeforeEnd, endKeyword, unexpectedBeforeKind, kindKeyword)
  }

  /// pcal's `GetMacro`.
  mutating func parseMacroDeclaration() -> RawMacroDeclSyntax {
    let macroKeyword = self.consumeAnyToken()
    let (unexpectedBeforeName, name) = self.expectIdentifier()
    let (unexpectedBeforeLeftParen, leftParen) = self.expect(.leftParen)
    let parameters = self.at(.rightParen) ? RawNameListSyntax(elements: [], arena: self.arena) : self.parseNameList()
    let (unexpectedBeforeRightParen, rightParen) = self.expect(.rightParen)
    let (unexpectedBeforeBodyStart, bodyStart) = self.expectBodyStart()
    let statements = self.parseStatementList()
    let (unexpectedBeforeBodyEnd, bodyEnd, unexpectedBeforeEndMacro, endMacroKeyword) = self.expectBodyEnd(.macro)
    return RawMacroDeclSyntax(
      macroKeyword: macroKeyword,
      unexpectedBeforeName,
      name: name,
      unexpectedBeforeLeftParen,
      leftParen: leftParen,
      parameters: parameters,
      unexpectedBeforeRightParen,
      rightParen: rightParen,
      unexpectedBeforeBodyStart,
      bodyStart: bodyStart,
      statements: statements,
      unexpectedBeforeBodyEnd,
      bodyEnd: bodyEnd,
      unexpectedBeforeEndMacro,
      endMacroKeyword: endMacroKeyword,
      semicolon: self.consume(if: .semicolon),
      arena: self.arena
    )
  }

  /// pcal's `GetProcedure`.
  mutating func parseProcedureDeclaration() -> RawProcedureDeclSyntax {
    let procedureKeyword = self.consumeAnyToken()
    let (unexpectedBeforeName, name) = self.expectIdentifier()
    let (unexpectedBeforeLeftParen, leftParen) = self.expect(.leftParen)
    var parameters: [RawProcedureParameterSyntax] = []
    var loopProgress = LoopProgressCondition()
    while !self.at(.rightParen), !self.at(.endOfFile), self.hasProgressed(&loopProgress) {
      let (unexpectedBeforeParameter, parameterName) = self.expectIdentifier()
      var equals: RawTokenSyntax? = nil
      var initialValue: RawExprSyntax? = nil
      if self.atOperator("=") {
        equals = self.consumeAnyToken()
        initialValue = self.parseExpression()
      }
      let trailingComma = self.consume(if: .comma)
      parameters.append(
        RawProcedureParameterSyntax(
          unexpectedBeforeParameter,
          name: parameterName,
          equal: equals,
          initialValue: initialValue,
          trailingComma: trailingComma,
          arena: self.arena
        )
      )
      if trailingComma == nil {
        break
      }
    }
    let (unexpectedBeforeRightParen, rightParen) = self.expect(.rightParen)
    let variables = self.atPlusCalVariables ? self.parseAlgorithmVariables(stoppingAtProcedureBody: true) : nil
    let (unexpectedBeforeBodyStart, bodyStart) = self.expectBodyStart()
    let statements = self.parseStatementList()
    let (unexpectedBeforeBodyEnd, bodyEnd, unexpectedBeforeEndProcedure, endProcedureKeyword) =
      self.expectBodyEnd(.procedure)
    return RawProcedureDeclSyntax(
      procedureKeyword: procedureKeyword,
      unexpectedBeforeName,
      name: name,
      unexpectedBeforeLeftParen,
      leftParen: leftParen,
      parameters: RawProcedureParameterListSyntax(elements: parameters, arena: self.arena),
      unexpectedBeforeRightParen,
      rightParen: rightParen,
      variables: variables,
      unexpectedBeforeBodyStart,
      bodyStart: bodyStart,
      statements: statements,
      unexpectedBeforeBodyEnd,
      bodyEnd: bodyEnd,
      unexpectedBeforeEndProcedure,
      endProcedureKeyword: endProcedureKeyword,
      semicolon: self.consume(if: .semicolon),
      arena: self.arena
    )
  }

  /// pcal's `GetProcess`, with the fairness that `getAlgorithm` reads.
  mutating func parseProcessDeclaration() -> RawProcessDeclSyntax {
    let fairKeyword = self.consume(if: .keyword(.fair))
    let fairnessPlus = fairKeyword != nil && self.atOperator("+") ? self.consumeAnyToken() : nil
    let (unexpectedBeforeProcessKeyword, processKeyword) = self.expect(.keyword(.process))
    let (unexpectedBeforeLeftParen, leftParen) = self.plusCalUsesBraces ? self.expect(.leftParen) : (nil, nil)
    let (unexpectedBeforeName, name) = self.expectIdentifier()
    let (unexpectedBeforeBinder, binder) = self.expectBinder()
    let identifier = self.parseExpression()
    let (unexpectedBeforeRightParen, rightParen) = self.plusCalUsesBraces ? self.expect(.rightParen) : (nil, nil)
    let variables = self.atPlusCalVariables ? self.parseAlgorithmVariables(stoppingAtProcedureBody: false) : nil
    let (unexpectedBeforeBodyStart, bodyStart) = self.expectBodyStart()
    let statements = self.parseStatementList()
    let (unexpectedBeforeBodyEnd, bodyEnd, unexpectedBeforeEndProcess, endProcessKeyword) = self.expectBodyEnd(.process)
    return RawProcessDeclSyntax(
      fairKeyword: fairKeyword,
      fairnessPlus: fairnessPlus,
      unexpectedBeforeProcessKeyword,
      processKeyword: processKeyword,
      unexpectedBeforeLeftParen,
      leftParen: leftParen,
      unexpectedBeforeName,
      name: name,
      unexpectedBeforeBinder,
      binder: binder,
      value: identifier,
      unexpectedBeforeRightParen,
      rightParen: rightParen,
      variables: variables,
      unexpectedBeforeBodyStart,
      bodyStart: bodyStart,
      statements: statements,
      unexpectedBeforeBodyEnd,
      bodyEnd: bodyEnd,
      unexpectedBeforeEndProcess,
      endProcessKeyword: endProcessKeyword,
      semicolon: self.consume(if: .semicolon),
      arena: self.arena
    )
  }

  // MARK: - Statements

  /// pcal's `GetStmtSeq`: statements up to `end`, `else`, `elsif` or `or` in
  /// the p-syntax, or `}` in the c-syntax.
  mutating func parseStatementList(standalone: Bool = false) -> RawStmtListSyntax {
    var statements: [RawStmtSyntax] = []
    var loopProgress = LoopProgressCondition()
    while !self.atStatementListEnd, self.hasProgressed(&loopProgress) {
      statements.append(self.parsePlusCalStatement(standalone: standalone))
    }
    return RawStmtListSyntax(elements: statements, arena: self.arena)
  }

  var atStatementListEnd: Bool {
    mutating get {
      if self.at(.endOfFile) {
        return true
      }
      if self.plusCalUsesBraces {
        return self.at(.rightBrace)
      }
      return self.at(.keyword(.end)) || self.at(.keyword(.else)) || self.at(.keyword(.elsif))
        || self.at(.keyword(.or))
    }
  }

  /// pcal's `GetCStmt`: in the c-syntax, the body of `if`, `while`, `with`
  /// and the clauses of `either` are one statement, maybe a braced sequence.
  /// In the p-syntax, they are a statement sequence.
  mutating func parseStatementBody() -> RawStmtListSyntax {
    if self.plusCalUsesBraces {
      // pcal's `GetCStmt`: one statement, where a `call` takes a following
      // `return` or `goto` with it (`GetCallOrCallReturnOrCallGoto`).
      let statement = self.parsePlusCalStatement()
      var elements = [statement]
      let call = statement.as(RawLabeledStmtSyntax.self)?.statement ?? statement
      if call.is(RawCallStmtSyntax.self), self.at(.keyword(.return)) || self.at(.keyword(.goto)) {
        elements.append(self.parseUnlabeledStatement())
      }
      return RawStmtListSyntax(elements: elements, arena: self.arena)
    }
    return self.parseStatementList()
  }

  /// pcal's `IsLabelNext`: an identifier followed by `:` (and not `:=`).
  var atLabel: Bool {
    mutating get { self.at(.identifier) && self.peek(isAt: .colon) }
  }

  /// pcal's `GetLabel` and `GetStmt` (or `GetCStmtSeq` for a braced
  /// sequence in the c-syntax).
  mutating func parsePlusCalStatement(standalone: Bool = false) -> RawStmtSyntax {
    guard self.atLabel else {
      return self.parseUnlabeledStatement(standalone: standalone)
    }
    let label = self.consumeAnyToken()
    let colon = self.consumeAnyToken()
    let fairness = self.atOperator("+") || self.atOperator("-") ? self.consumeAnyToken() : nil
    return RawStmtSyntax(
      RawLabeledStmtSyntax(
        label: label,
        colon: colon,
        fairness: fairness,
        statement: self.parseUnlabeledStatement(standalone: standalone),
        arena: self.arena
      )
    )
  }

  mutating func parseUnlabeledStatement(standalone: Bool = false) -> RawStmtSyntax {
    if self.at(.leftBrace) {
      return RawStmtSyntax(standalone ? self.parseStandaloneBlockStatement() : self.parseBlockStatement())
    }
    if self.at(.keyword(.if)) {
      return RawStmtSyntax(self.parseIfStatement())
    }
    if self.at(.keyword(.either)) {
      return RawStmtSyntax(self.parseEitherStatement())
    }
    if self.at(.keyword(.with)) {
      return RawStmtSyntax(self.parseWithStatement())
    }
    if self.at(.keyword(.when)) || self.at(.keyword(.await)) {
      let awaitKeyword = self.consumeAnyToken(remapping: .keyword)
      return RawStmtSyntax(
        RawAwaitStmtSyntax(
          awaitSpecifier: awaitKeyword,
          condition: self.parseExpression(),
          semicolon: self.consumeSemicolon(),
          arena: self.arena
        )
      )
    }
    if self.at(.keyword(.print)) {
      let printKeyword = self.consumeAnyToken()
      return RawStmtSyntax(
        RawPrintStmtSyntax(
          printKeyword: printKeyword,
          value: self.parseExpression(),
          semicolon: self.consumeSemicolon(),
          arena: self.arena
        )
      )
    }
    if self.at(.keyword(.assert)) {
      let assertKeyword = self.consumeAnyToken()
      return RawStmtSyntax(
        RawAssertStmtSyntax(
          assertKeyword: assertKeyword,
          condition: self.parseExpression(),
          semicolon: self.consumeSemicolon(),
          arena: self.arena
        )
      )
    }
    if self.at(.keyword(.skip)) {
      let skipKeyword = self.consumeAnyToken()
      return RawStmtSyntax(
        RawSkipStmtSyntax(skipKeyword: skipKeyword, semicolon: self.consumeSemicolon(), arena: self.arena)
      )
    }
    if self.at(.keyword(.call)) {
      return RawStmtSyntax(self.parseCallStatement())
    }
    if self.at(.keyword(.return)) {
      let returnKeyword = self.consumeAnyToken()
      return RawStmtSyntax(
        RawReturnStmtSyntax(returnKeyword: returnKeyword, semicolon: self.consumeSemicolon(), arena: self.arena)
      )
    }
    if self.at(.keyword(.goto)) {
      let gotoKeyword = self.consumeAnyToken()
      let (unexpectedBeforeLabel, label) = self.expectIdentifier()
      return RawStmtSyntax(
        RawGotoStmtSyntax(
          gotoKeyword: gotoKeyword,
          unexpectedBeforeLabel,
          label: label,
          semicolon: self.consumeSemicolon(),
          arena: self.arena
        )
      )
    }
    if self.at(.keyword(.while)) {
      return RawStmtSyntax(self.parseWhileStatement())
    }
    if self.at(.identifier), self.peek(isAt: .leftParen) {
      return RawStmtSyntax(self.parseMacroCallStatement())
    }
    if self.at(.identifier) {
      return RawStmtSyntax(self.parseAssignmentStatement())
    }
    // No statement starts here: the token is unexpected.
    return RawStmtSyntax(
      RawMissingStmtSyntax(
        RawUnexpectedNodesSyntax([self.consumeAnyToken()], arena: self.arena),
        placeholder: self.missingToken(.identifier),
        arena: self.arena
      )
    )
  }

  /// pcal's `GetCStmtSeq`.
  mutating func parseBlockStatement() -> RawBlockStmtSyntax {
    let (unexpectedBeforeLeftBrace, leftBrace) = self.expect(.leftBrace)
    let statements = self.parseStatementList()
    let (unexpectedBeforeRightBrace, rightBrace) = self.expect(.rightBrace)
    return RawBlockStmtSyntax(
      unexpectedBeforeLeftBrace,
      leftBrace: leftBrace,
      statements: statements,
      unexpectedBeforeRightBrace,
      rightBrace: rightBrace,
      semicolon: self.consumeSemicolon(),
      arena: self.arena
    )
  }

  /// The condition of `if` and `while`: in parentheses in the c-syntax.
  mutating func parseStatementCondition() -> (
    RawUnexpectedNodesSyntax?, RawTokenSyntax?, RawExprSyntax, RawUnexpectedNodesSyntax?, RawTokenSyntax?
  ) {
    guard self.plusCalUsesBraces else {
      return (nil, nil, self.parseExpression(), nil, nil)
    }
    let (unexpectedBeforeLeftParen, leftParen) = self.expect(.leftParen)
    let condition = self.parseExpression()
    let (unexpectedBeforeRightParen, rightParen) = self.expect(.rightParen)
    return (unexpectedBeforeLeftParen, leftParen, condition, unexpectedBeforeRightParen, rightParen)
  }

  /// pcal's `GetIf`: `if`, or `elsif` at a depth above 0.
  mutating func parseIfStatement() -> RawIfStmtSyntax {
    let ifKeyword = self.consumeAnyToken()
    let isElsif = ifKeyword.tokenText == "elsif"
    let (unexpectedBeforeLeftParen, leftParen, condition, unexpectedBeforeRightParen, rightParen) =
      self.parseStatementCondition()
    let (unexpectedBeforeThen, thenKeyword) = self.plusCalUsesBraces ? (nil, nil) : self.expect(.keyword(.then))
    let body = self.parseStatementBody()
    var elseBody: RawIfStmtSyntax.ElseBody? = nil
    if let elseKeyword = self.consume(if: .keyword(.else)) {
      elseBody = .else(
        RawElseClauseSyntax(elseKeyword: elseKeyword, statements: self.parseStatementBody(), arena: self.arena)
      )
    } else if !self.plusCalUsesBraces, self.at(.keyword(.elsif)) {
      elseBody = .elsif(self.parseIfStatement())
    }
    var unexpectedBeforeEnd: RawUnexpectedNodesSyntax? = nil
    var endKeyword: RawTokenSyntax? = nil
    var unexpectedBeforeEndIf: RawUnexpectedNodesSyntax? = nil
    var endIfKeyword: RawTokenSyntax? = nil
    var semicolon: RawTokenSyntax? = nil
    if !self.plusCalUsesBraces, !isElsif {
      (unexpectedBeforeEnd, endKeyword) = self.expect(.keyword(.end))
      (unexpectedBeforeEndIf, endIfKeyword) = self.expect(.keyword(.if))
      semicolon = self.consumeSemicolon()
    }
    return RawIfStmtSyntax(
      ifSpecifier: ifKeyword,
      unexpectedBeforeLeftParen,
      leftParen: leftParen,
      condition: condition,
      unexpectedBeforeRightParen,
      rightParen: rightParen,
      unexpectedBeforeThen,
      thenKeyword: thenKeyword,
      statements: body,
      elseBody: elseBody,
      unexpectedBeforeEnd,
      endKeyword: endKeyword,
      unexpectedBeforeEndIf,
      endIfKeyword: endIfKeyword,
      semicolon: semicolon,
      arena: self.arena
    )
  }

  /// pcal's `GetEither`.
  mutating func parseEitherStatement() -> RawEitherStmtSyntax {
    let eitherKeyword = self.consumeAnyToken()
    let body = self.parseStatementBody()
    var clauses: [RawOrClauseSyntax] = []
    var loopProgress = LoopProgressCondition()
    while let orKeyword = self.consume(if: .keyword(.or)), self.hasProgressed(&loopProgress) {
      clauses.append(RawOrClauseSyntax(orKeyword: orKeyword, statements: self.parseStatementBody(), arena: self.arena))
    }
    var unexpectedBeforeEnd: RawUnexpectedNodesSyntax? = nil
    var endKeyword: RawTokenSyntax? = nil
    var unexpectedBeforeEndEither: RawUnexpectedNodesSyntax? = nil
    var endEitherKeyword: RawTokenSyntax? = nil
    var semicolon: RawTokenSyntax? = nil
    if !self.plusCalUsesBraces {
      (unexpectedBeforeEnd, endKeyword) = self.expect(.keyword(.end))
      (unexpectedBeforeEndEither, endEitherKeyword) = self.expect(.keyword(.either))
      semicolon = self.consumeSemicolon()
    }
    return RawEitherStmtSyntax(
      eitherKeyword: eitherKeyword,
      statements: body,
      orClauses: RawOrClauseListSyntax(elements: clauses, arena: self.arena),
      unexpectedBeforeEnd,
      endKeyword: endKeyword,
      unexpectedBeforeEndEither,
      endEitherKeyword: endEitherKeyword,
      semicolon: semicolon,
      arena: self.arena
    )
  }

  /// pcal's `GetWith` and `InnerGetWith`, whose nested `with`s for several
  /// bindings are one binding list here.
  mutating func parseWithStatement() -> RawWithStmtSyntax {
    let withKeyword = self.consumeAnyToken()
    let (unexpectedBeforeLeftParen, leftParen) = self.plusCalUsesBraces ? self.expect(.leftParen) : (nil, nil)
    var bindings: [RawWithBindingSyntax] = []
    var keepGoing = true
    var loopProgress = LoopProgressCondition()
    repeat {
      let (unexpectedBeforeName, name) = self.expectIdentifier()
      let (unexpectedBeforeBinder, binder) = self.expectBinder()
      let value = self.parseExpression()
      let separator: RawTokenSyntax?
      if self.plusCalUsesBraces && self.at(.rightParen) {
        separator = nil
      } else {
        separator = self.consumeCommaOrSemicolon()
      }
      keepGoing = separator?.isMissing == false
      bindings.append(
        RawWithBindingSyntax(
          unexpectedBeforeName,
          name: name,
          unexpectedBeforeBinder,
          binder: binder,
          value: value,
          separator: separator,
          arena: self.arena
        )
      )
    } while keepGoing && !(self.plusCalUsesBraces ? self.at(.rightParen) : self.at(.keyword(.do)))
      && !self.at(.endOfFile) && self.hasProgressed(&loopProgress)
    let (unexpectedBeforeRightParen, rightParen) = self.plusCalUsesBraces ? self.expect(.rightParen) : (nil, nil)
    let (unexpectedBeforeDo, doKeyword) = self.plusCalUsesBraces ? (nil, nil) : self.expect(.keyword(.do))
    let body = self.parseStatementBody()
    var unexpectedBeforeEnd: RawUnexpectedNodesSyntax? = nil
    var endKeyword: RawTokenSyntax? = nil
    var unexpectedBeforeEndWith: RawUnexpectedNodesSyntax? = nil
    var endWithKeyword: RawTokenSyntax? = nil
    var semicolon: RawTokenSyntax? = nil
    if !self.plusCalUsesBraces {
      (unexpectedBeforeEnd, endKeyword) = self.expect(.keyword(.end))
      (unexpectedBeforeEndWith, endWithKeyword) = self.expect(.keyword(.with))
      semicolon = self.consumeSemicolon()
    }
    return RawWithStmtSyntax(
      withKeyword: withKeyword,
      unexpectedBeforeLeftParen,
      leftParen: leftParen,
      bindings: RawWithBindingListSyntax(elements: bindings, arena: self.arena),
      unexpectedBeforeRightParen,
      rightParen: rightParen,
      unexpectedBeforeDo,
      doKeyword: doKeyword,
      statements: body,
      unexpectedBeforeEnd,
      endKeyword: endKeyword,
      unexpectedBeforeEndWith,
      endWithKeyword: endWithKeyword,
      semicolon: semicolon,
      arena: self.arena
    )
  }

  /// pcal's `GetWhile`.
  mutating func parseWhileStatement() -> RawWhileStmtSyntax {
    let whileKeyword = self.consumeAnyToken()
    let (unexpectedBeforeLeftParen, leftParen, condition, unexpectedBeforeRightParen, rightParen) =
      self.parseStatementCondition()
    let (unexpectedBeforeDo, doKeyword) = self.plusCalUsesBraces ? (nil, nil) : self.expect(.keyword(.do))
    let body = self.parseStatementBody()
    var unexpectedBeforeEnd: RawUnexpectedNodesSyntax? = nil
    var endKeyword: RawTokenSyntax? = nil
    var unexpectedBeforeEndWhile: RawUnexpectedNodesSyntax? = nil
    var endWhileKeyword: RawTokenSyntax? = nil
    var semicolon: RawTokenSyntax? = nil
    if !self.plusCalUsesBraces {
      (unexpectedBeforeEnd, endKeyword) = self.expect(.keyword(.end))
      (unexpectedBeforeEndWhile, endWhileKeyword) = self.expect(.keyword(.while))
      semicolon = self.consumeSemicolon()
    }
    return RawWhileStmtSyntax(
      whileKeyword: whileKeyword,
      unexpectedBeforeLeftParen,
      leftParen: leftParen,
      condition: condition,
      unexpectedBeforeRightParen,
      rightParen: rightParen,
      unexpectedBeforeDo,
      doKeyword: doKeyword,
      statements: body,
      unexpectedBeforeEnd,
      endKeyword: endKeyword,
      unexpectedBeforeEndWhile,
      endWhileKeyword: endWhileKeyword,
      semicolon: semicolon,
      arena: self.arena
    )
  }

  /// The arguments of a call or macro call, up to `)`.
  mutating func parseCallArguments() -> RawExprListSyntax {
    var elements: [RawExpressionElementSyntax] = []
    var loopProgress = LoopProgressCondition()
    while !self.at(.rightParen), !self.at(.endOfFile), self.hasProgressed(&loopProgress) {
      let expression = self.parseExpression()
      let trailingComma = self.consume(if: .comma)
      elements.append(RawExpressionElementSyntax(expression: expression, trailingComma: trailingComma, arena: self.arena))
      if trailingComma == nil {
        break
      }
    }
    return RawExprListSyntax(elements: elements, arena: self.arena)
  }

  /// pcal's `GetCall`.
  mutating func parseCallStatement() -> RawCallStmtSyntax {
    let callKeyword = self.consumeAnyToken()
    let (unexpectedBeforeProcedure, procedure) = self.expectIdentifier()
    let (unexpectedBeforeLeftParen, leftParen) = self.expect(.leftParen)
    let arguments = self.parseCallArguments()
    let (unexpectedBeforeRightParen, rightParen) = self.expect(.rightParen)
    return RawCallStmtSyntax(
      callKeyword: callKeyword,
      unexpectedBeforeProcedure,
      procedure: procedure,
      unexpectedBeforeLeftParen,
      leftParen: leftParen,
      arguments: arguments,
      unexpectedBeforeRightParen,
      rightParen: rightParen,
      semicolon: self.consumeSemicolon(),
      arena: self.arena
    )
  }

  /// pcal's `GetMacroCall`.
  mutating func parseMacroCallStatement() -> RawMacroCallStmtSyntax {
    let macro = self.consumeAnyToken()
    let leftParen = self.consumeAnyToken()
    let arguments = self.parseCallArguments()
    let (unexpectedBeforeRightParen, rightParen) = self.expect(.rightParen)
    return RawMacroCallStmtSyntax(
      macro: macro,
      leftParen: leftParen,
      arguments: arguments,
      unexpectedBeforeRightParen,
      rightParen: rightParen,
      semicolon: self.consumeSemicolon(),
      arena: self.arena
    )
  }

  /// pcal's `GetAssign`: single assignments separated by `||`.
  mutating func parseAssignmentStatement() -> RawAssignmentStmtSyntax {
    var assignments: [RawSingleAssignmentSyntax] = []
    var loopProgress = LoopProgressCondition()
    repeat {
      let assignment = self.parseSingleAssignment()
      assignments.append(assignment)
      if assignment.trailingBar == nil {
        break
      }
    } while self.hasProgressed(&loopProgress)
    return RawAssignmentStmtSyntax(
      assignments: RawSingleAssignmentListSyntax(elements: assignments, arena: self.arena),
      semicolon: self.consumeSemicolon(),
      arena: self.arena
    )
  }

  /// pcal's `GetSingleAssign` and `GetLhs`: a variable, subscripts and
  /// fields, `:=` and the value.
  mutating func parseSingleAssignment() -> RawSingleAssignmentSyntax {
    let (unexpectedBeforeVariable, variable) = self.expectIdentifier()
    var selectors: [RawAssignmentSelectorListSyntax.Element] = []
    var loopProgress = LoopProgressCondition()
    while self.hasProgressed(&loopProgress) {
      if let leftSquare = self.consume(if: .leftSquare) {
        let indices = self.parseCallArgumentsUpTo(.rightSquare)
        let (unexpectedBeforeRightSquare, rightSquare) = self.expect(.rightSquare)
        selectors.append(
          .indexSelector(
            RawIndexSelectorSyntax(
              leftSquare: leftSquare,
              indices: indices,
              unexpectedBeforeRightSquare,
              rightSquare: rightSquare,
              arena: self.arena
            )
          )
        )
      } else if let period = self.consume(if: .period) {
        let (unexpectedBeforeField, field) = self.expectName(allowingFieldNames: true)
        selectors.append(
          .fieldSelector(
            RawFieldSelectorSyntax(period: period, unexpectedBeforeField, field: field, arena: self.arena)
          )
        )
      } else {
        break
      }
    }
    let (unexpectedBeforeColonEquals, colonEquals) = self.expect(.colonEquals)
    let value = self.parseExpression()
    return RawSingleAssignmentSyntax(
      unexpectedBeforeVariable,
      variable: variable,
      selectors: RawAssignmentSelectorListSyntax(elements: selectors, arena: self.arena),
      unexpectedBeforeColonEquals,
      colonEquals: colonEquals,
      value: value,
      trailingBar: self.consume(if: .doubleBar),
      arena: self.arena
    )
  }

  /// Comma-separated expressions up to `closer`.
  mutating func parseCallArgumentsUpTo(_ closer: RawTokenKind) -> RawExprListSyntax {
    var elements: [RawExpressionElementSyntax] = []
    var loopProgress = LoopProgressCondition()
    repeat {
      let expression = self.parseExpression()
      let trailingComma = self.consume(if: .comma)
      elements.append(RawExpressionElementSyntax(expression: expression, trailingComma: trailingComma, arena: self.arena))
      if trailingComma == nil {
        break
      }
    } while !self.at(TokenSpec(closer)) && self.hasProgressed(&loopProgress)
    return RawExprListSyntax(elements: elements, arena: self.arena)
  }
}
