//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
// Ported from SANY's tla+.jj (tlaplus/tlaplus, MIT License): AssumeProve(),
// NewSymb(), Proof(), UseOrHideOrBy(), QEDStep(), Step(), DefStep(),
// HaveStep(), TakeStep(), WitnessStep(), PickStep(), CaseStep(),
// AssertStep(), and the proof level methods pushProofLevel(),
// popProofLevel(), beginsProof() and correctLevel().
//
// See LICENSES/TLAPlus.txt.
//
//===----------------------------------------------------------------------===//

#if compiler(>=6)
@_spi(RawSyntax) internal import TLAPlusSyntax
#else
@_spi(RawSyntax) import TLAPlusSyntax
#endif

// MARK: Proof levels

extension Parser {
  /// SANY's `pushProofLevel()`: begin a proof whose level is not known yet.
  mutating func pushProofLevel() {
    self.proofLevelStack.append(-1)
  }

  /// SANY's `popProofLevel()`.
  mutating func popProofLevel() {
    _ = self.proofLevelStack.popLast()
  }

  /// SANY's `beginsProof(getToken(1))`: the current token is `BY`, `PROOF`,
  /// `OBVIOUS`, `OMITTED`, a step number of a level higher than the current
  /// proof's, `<+>`, or `<*>` outside any proof.
  ///
  /// SANY looks at the second character of every token's image. Only a step
  /// number can begin a proof that way where this is asked, after an
  /// expression that could not continue, so only step numbers are checked.
  var beginsProof: Bool {
    mutating get {
      let token = self.currentToken
      switch token.rawTokenKind {
      case .keyword:
        switch Keyword(token.tokenText) {
        case .BY, .PROOF, .OBVIOUS, .OMITTED: return true
        default: return false
        }
      case .proofStepLabel:
        switch token.proofStepLevel {
        case -1:
          return self.proofLevelStack.isEmpty
        case -2, -3:
          return true
        case let level:
          guard let current = self.proofLevelStack.last else {
            return true
          }
          return current >= 0 && level > current
        }
      default:
        return false
      }
    }
  }

  /// SANY's `correctLevel(tok)`: whether `token` is a correct step number for
  /// the current proof. The first step of a proof sets the proof's level.
  ///
  /// SANY throws when this is false; the parser keeps the step and marks its
  /// number with `invalidStepLevel`.
  @discardableResult
  mutating func correctLevel(_ token: Lexer.Lexeme) -> Bool {
    guard let current = self.proofLevelStack.last else {
      return false
    }
    let depth = self.proofLevelStack.count - 1
    let lastLevel = depth > 0 ? self.proofLevelStack[depth - 1] : -1
    switch token.proofStepLevel {
    case -1:
      if current < 0 {
        self.proofLevelStack[depth] = lastLevel + 1
      }
      return true
    case -2:
      if current < 0 {
        self.proofLevelStack[depth] = lastLevel + 1
        return true
      }
      return false
    case let level:
      guard level >= 0 else { return false }
      if current < 0 {
        self.proofLevelStack[depth] = level
        return level > lastLevel
      }
      return current == level
    }
  }
}

// MARK: Proofs

extension Parser {
  /// SANY's `Proof()`: a `BY` proof, a terminal proof, or a structured proof
  /// ending in a `QED` step.
  mutating func parseProof() -> RawProofSyntax {
    self.pushProofLevel()
    defer { self.popProofLevel() }

    if self.at(.keyword(.BY)) || self.peek(isAt: .keyword(.BY)) {
      return RawProofSyntax(self.parseByProof())
    }
    if self.at(.keyword(.OBVIOUS), .keyword(.OMITTED))
      || (self.at(.keyword(.PROOF)) && self.peek(isAt: .keyword(.OBVIOUS), .keyword(.OMITTED)))
    {
      let proofKeyword = self.consume(if: .keyword(.PROOF))
      return RawProofSyntax(
        RawTerminalProofSyntax(proofKeyword: proofKeyword, specifier: self.consumeAnyToken(), arena: self.arena)
      )
    }

    let proofKeyword = self.consume(if: .keyword(.PROOF))
    var steps: [RawProofStepSyntax] = []
    var loopProgress = LoopProgressCondition()
    while self.hasProgressed(&loopProgress) {
      if self.at(.proofStepLabel), self.peek(isAt: .keyword(.QED)) {
        steps.append(self.parseQedStep())
        break
      }
      // SANY enters `Step()` whenever the second token is not `QED`. A step
      // number of a lower level than this proof's ends it without a `QED`
      // step.
      guard self.at(.proofStepLabel), !self.endsProofLevel(self.currentToken) else {
        steps.append(self.missingQedStep())
        break
      }
      steps.append(self.parseStep())
    }
    return RawProofSyntax(
      RawStructuredProofSyntax(
        proofKeyword: proofKeyword,
        steps: RawProofStepListSyntax(elements: steps, arena: self.arena),
        arena: self.arena
      )
    )
  }

  /// Whether `token`, a step number, belongs to an enclosing proof.
  private func endsProofLevel(_ token: Lexer.Lexeme) -> Bool {
    guard let current = self.proofLevelStack.last, current >= 0 else {
      return false
    }
    let level = token.proofStepLevel
    return level >= 0 && level < current
  }

  /// A `QED` step the source leaves out.
  private mutating func missingQedStep() -> RawProofStepSyntax {
    return RawProofStepSyntax(
      label: self.missingToken(.proofStepLabel),
      body: .qed(RawQedStepSyntax(qedKeyword: self.missingToken(.keyword(.QED)), arena: self.arena)),
      proof: nil,
      arena: self.arena
    )
  }

  /// SANY's `QEDStep()`.
  mutating func parseQedStep() -> RawProofStepSyntax {
    let levelIsCorrect = self.correctLevel(self.currentToken)
    var label = self.consumeAnyToken()
    if !levelIsCorrect {
      // SANY: "QED step's number has bad level."
      label = self.withDiagnostic(.invalidStepLevel, on: label)
    }
    let qedKeyword = self.consumeAnyToken()
    var proof: RawProofSyntax? = nil
    if self.beginsProof {
      proof = self.parseProof()
    }
    return RawProofStepSyntax(
      label: label,
      body: .qed(RawQedStepSyntax(qedKeyword: qedKeyword, arena: self.arena)),
      proof: proof,
      arena: self.arena
    )
  }

  /// SANY's `Step()`. SANY rejects a proof after a step that takes none; the
  /// parser keeps it and marks its first token with `proofOfStepWithoutProof`.
  mutating func parseStep() -> RawProofStepSyntax {
    let levelIsCorrect = self.correctLevel(self.currentToken)
    var label = self.consumeAnyToken()
    if !levelIsCorrect {
      // SANY: "step's number has bad level."
      label = self.withDiagnostic(.invalidStepLevel, on: label)
    }

    let body: RawProofStepSyntax.Body
    switch self.currentToken.rawTokenKind {
    case .keyword where self.at(.keyword(.USE), .keyword(.HIDE)):
      body = .useOrHide(self.parseUseOrHide())
    case .keyword where self.at(.keyword(.INSTANCE)):
      body = .instantiation(self.parseInstantiation())
    case _ where self.atDefinitionBreak || self.at(.keyword(.DEFINE)):
      body = .define(self.parseDefineStep())
    case .keyword where self.at(.keyword(.HAVE)):
      body = .have(self.parseHaveStep())
    case .keyword where self.at(.keyword(.TAKE)):
      body = .take(self.parseTakeStep())
    case .keyword where self.at(.keyword(.WITNESS)):
      body = .witness(self.parseWitnessStep())
    case .keyword where self.at(.keyword(.PICK)):
      body = .pick(self.parsePickStep())
    case .keyword where self.at(.keyword(.CASE)):
      body = .case(self.parseCaseStep())
    default:
      body = .assert(self.parseAssertStep())
    }

    var proof: RawProofSyntax? = nil
    if self.beginsProof {
      proof = self.parseProof()
      switch body {
      case .pick, .case, .assert:
        break
      default:
        // SANY: "proof of step that does not take a proof."
        proof = proof.map { self.withDiagnosticOnFirstToken(.proofOfStepWithoutProof, $0) }
      }
    }
    return RawProofStepSyntax(label: label, body: body, proof: proof, arena: self.arena)
  }

  /// SANY's `UseOrHideOrBy()` for `BY`: `[PROOF] BY [ONLY] facts [DEF defs]`.
  mutating func parseByProof() -> RawByProofSyntax {
    let proofKeyword = self.consume(if: .keyword(.PROOF))
    let (unexpectedBeforeByKeyword, byKeyword) = self.expect(.keyword(.BY))
    let onlyKeyword = self.consume(if: .keyword(.ONLY))
    let facts = self.parseProofFactList()
    let definitions = self.parseDefinitionsClause()
    return RawByProofSyntax(
      proofKeyword: proofKeyword,
      unexpectedBeforeByKeyword,
      byKeyword: byKeyword,
      onlyKeyword: onlyKeyword,
      facts: facts,
      definitions: definitions,
      arena: self.arena
    )
  }

  /// SANY's `UseOrHideOrBy()` for `USE [ONLY]` and `HIDE`.
  mutating func parseUseOrHide() -> RawUseOrHideDeclSyntax {
    let isUse = self.at(.keyword(.USE))
    let specifier = self.consumeAnyToken()
    var onlyKeyword: RawTokenSyntax? = nil
    if isUse {
      onlyKeyword = self.consume(if: .keyword(.ONLY))
    }
    let facts = self.parseProofFactList()
    let definitions = self.parseDefinitionsClause()
    return RawUseOrHideDeclSyntax(
      specifier: specifier,
      onlyKeyword: onlyKeyword,
      facts: facts,
      definitions: definitions,
      arena: self.arena
    )
  }

  /// `(MODULE Identifier | Expression) (, (MODULE Identifier | Expression))*`,
  /// or nothing if no fact starts here.
  mutating func parseProofFactList() -> RawProofFactListSyntax {
    var elements: [RawProofFactSyntax] = []
    guard self.at(.keyword(.MODULE)) || self.atExpressionStart else {
      return RawProofFactListSyntax(elements: elements, arena: self.arena)
    }
    var keepGoing: RawTokenSyntax? = nil
    var loopProgress = LoopProgressCondition()
    repeat {
      let fact: RawProofFactSyntax.Fact
      if let moduleKeyword = self.consume(if: .keyword(.MODULE)) {
        let (unexpectedBeforeName, name) = self.expectName()
        fact = .module(
          RawModuleFactSyntax(moduleKeyword: moduleKeyword, unexpectedBeforeName, name: name, arena: self.arena)
        )
      } else {
        fact = .expression(self.parseExpression())
      }
      keepGoing = self.consume(if: .comma)
      elements.append(RawProofFactSyntax(fact: fact, trailingComma: keepGoing, arena: self.arena))
    } while keepGoing != nil && self.hasProgressed(&loopProgress)
    return RawProofFactListSyntax(elements: elements, arena: self.arena)
  }

  /// `DEF facts` (SANY's `<DF>`: `DEF` or `DEFS`).
  mutating func parseDefinitionsClause() -> RawDefinitionsClauseSyntax? {
    guard let defSpecifier = self.consume(if: .keyword(.DEF), .keyword(.DEFS)) else {
      return nil
    }
    var definitions = self.parseProofFactList()
    if definitions.elements.isEmpty {
      // SANY requires at least one definition after `DEF`.
      definitions = RawProofFactListSyntax(
        elements: [
          RawProofFactSyntax(
            fact: .expression(
              RawExprSyntax(RawMissingExprSyntax(placeholder: self.missingToken(.identifier), arena: self.arena))
            ),
            trailingComma: nil,
            arena: self.arena
          )
        ],
        arena: self.arena
      )
    }
    return RawDefinitionsClauseSyntax(defSpecifier: defSpecifier, definitions: definitions, arena: self.arena)
  }
}

// MARK: Steps

extension Parser {
  /// SANY's `DefStep()`: `[DEFINE] OperatorOrFunctionDefinition+`.
  mutating func parseDefineStep() -> RawDefineStepSyntax {
    let defineKeyword = self.consume(if: .keyword(.DEFINE))
    var definitions: [RawDefinitionListSyntax.Element] = []
    var loopProgress = LoopProgressCondition()
    repeat {
      switch self.parseDefinition() {
      case .operatorDecl(let node): definitions.append(.operatorDecl(node))
      case .functionDecl(let node): definitions.append(.functionDecl(node))
      case .moduleDefinitionDecl(let node): definitions.append(.moduleDefinitionDecl(node))
      }
    } while self.atOperatorOrFunctionDefinition && self.hasProgressed(&loopProgress)
    return RawDefineStepSyntax(
      defineKeyword: defineKeyword,
      definitions: RawDefinitionListSyntax(elements: definitions, arena: self.arena),
      arena: self.arena
    )
  }

  /// SANY's `HaveStep()`.
  mutating func parseHaveStep() -> RawHaveStepSyntax {
    let haveKeyword = self.consumeAnyToken()
    return RawHaveStepSyntax(haveKeyword: haveKeyword, expression: self.parseExpression(), arena: self.arena)
  }

  /// SANY's `TakeStep()`: bounds if `IDENTIFIER (, IDENTIFIER)* \in` or `<<`
  /// follows, names otherwise.
  mutating func parseTakeStep() -> RawTakeStepSyntax {
    let takeKeyword = self.consumeAnyToken()
    let binders: RawTakeStepSyntax.Binders
    if self.at(.leftAngle) || self.atIdentifierList(followedBy: { $0.isIn }) {
      binders = .bounds(self.parseQuantifierBoundList())
    } else {
      binders = .names(self.parseNameList())
    }
    return RawTakeStepSyntax(takeKeyword: takeKeyword, binders: binders, arena: self.arena)
  }

  /// SANY's `WitnessStep()`.
  mutating func parseWitnessStep() -> RawWitnessStepSyntax {
    let witnessKeyword = self.consumeAnyToken()
    return RawWitnessStepSyntax(
      witnessKeyword: witnessKeyword,
      expressions: self.parseExpressionList(),
      arena: self.arena
    )
  }

  /// SANY's `PickStep()`: names if `IDENTIFIER (, IDENTIFIER)* :` follows,
  /// bounds otherwise.
  mutating func parsePickStep() -> RawPickStepSyntax {
    let pickKeyword = self.consumeAnyToken()
    let binders: RawPickStepSyntax.Binders
    if self.atIdentifierList(followedBy: { $0.rawTokenKind == .colon }) {
      binders = .names(self.parseNameList())
    } else {
      binders = .bounds(self.parseQuantifierBoundList())
    }
    let (unexpectedBeforeColon, colon) = self.expect(.colon)
    return RawPickStepSyntax(
      pickKeyword: pickKeyword,
      binders: binders,
      unexpectedBeforeColon,
      colon: colon,
      predicate: self.parseExpression(),
      arena: self.arena
    )
  }

  /// SANY's `CaseStep()`. Like SANY, `<1>2. CASE p -> e` is a case step
  /// whose expression is `p`.
  mutating func parseCaseStep() -> RawCaseStepSyntax {
    let caseKeyword = self.consumeAnyToken()
    return RawCaseStepSyntax(caseKeyword: caseKeyword, expression: self.parseExpression(), arena: self.arena)
  }

  /// SANY's `AssertStep()`: `[SUFFICES] (Expression | AssumeProve)`.
  mutating func parseAssertStep() -> RawAssertStepSyntax {
    let sufficesKeyword = self.consume(if: .keyword(.SUFFICES))
    let assertion: RawAssertStepSyntax.Assertion
    if self.at(.keyword(.ASSUME), .boxAssume) {
      assertion = .assumeProve(self.parseAssumeProve())
    } else {
      assertion = .expression(self.parseExpression())
    }
    return RawAssertStepSyntax(sufficesKeyword: sufficesKeyword, assertion: assertion, arena: self.arena)
  }
}

// MARK: ASSUME/PROVE

extension Parser {
  /// SANY's lookahead for a nested `AssumeProve()`: `ASSUME`, or
  /// `Identifier :: ASSUME`.
  var atAssumeProve: Bool {
    mutating get {
      if self.at(.keyword(.ASSUME), .boxAssume) {
        return true
      }
      var lookahead = self.lookahead()
      lookahead.consumeAnyToken()
      guard lookahead.at(.colonColon) else {
        return false
      }
      lookahead.consumeAnyToken()
      return lookahead.at(.keyword(.ASSUME), .boxAssume)
    }
  }

  /// SANY's `AssumeProve()` without a label: `(ASSUME | []ASSUME)
  /// hypotheses (PROVE | []PROVE) Expression`. SANY accepts either
  /// spelling of each keyword; the diagnostics pass reports a mismatch.
  mutating func parseAssumeProve() -> RawAssumeProveSyntax {
    let assumeKeyword = self.consumeAnyToken()
    var hypotheses: [RawHypothesisSyntax] = []
    var keepGoing: RawTokenSyntax? = nil
    var loopProgress = LoopProgressCondition()
    repeat {
      let hypothesis: RawHypothesisSyntax.Hypothesis
      if self.atAssumeProve {
        hypothesis = self.parseLabeledOrPlainAssumeProve()
      } else if self.atNewSymbol {
        hypothesis = .newSymbol(self.parseNewSymbol())
      } else {
        hypothesis = .expression(self.parseExpression())
      }
      keepGoing = self.consume(if: .comma)
      hypotheses.append(RawHypothesisSyntax(hypothesis: hypothesis, trailingComma: keepGoing, arena: self.arena))
    } while keepGoing != nil && self.hasProgressed(&loopProgress)

    let (unexpectedBeforeProveKeyword, proveKeyword) = self.expect(.keyword(.PROVE), .boxProve, default: .keyword(.PROVE))
    return RawAssumeProveSyntax(
      assumeKeyword: assumeKeyword,
      hypotheses: RawHypothesisListSyntax(elements: hypotheses, arena: self.arena),
      unexpectedBeforeProveKeyword,
      proveKeyword: proveKeyword,
      conclusion: self.parseExpression(),
      arena: self.arena
    )
  }

  /// SANY's `AssumeProve()` with its optional `Identifier ::` label.
  private mutating func parseLabeledOrPlainAssumeProve() -> RawHypothesisSyntax.Hypothesis {
    if self.at(.keyword(.ASSUME), .boxAssume) {
      return .assumeProve(self.parseAssumeProve())
    }
    let (unexpectedBeforeLabel, label) = self.expectName()
    let colonColon = self.consumeAnyToken()
    return .labeledAssumeProve(
      RawLabeledAssumeProveSyntax(
        unexpectedBeforeLabel,
        label: label,
        colonColon: colonColon,
        assumeProve: self.parseAssumeProve(),
        arena: self.arena
      )
    )
  }

  /// The level keyword of a `NewSymb()` at the current token, if any.
  var newSymbolLevel: Keyword? {
    guard self.currentToken.rawTokenKind == .keyword else {
      return nil
    }
    switch Keyword(self.currentToken.tokenText) {
    case .CONSTANT, .CONSTANTS, .VARIABLE, .VARIABLES, .STATE, .ACTION, .ACTIONS, .TEMPORAL, .TEMPORALS:
      return Keyword(self.currentToken.tokenText)
    default:
      return nil
    }
  }

  /// The tokens that start SANY's `NewSymb()`.
  var atNewSymbol: Bool {
    return self.newSymbolLevel != nil
      || (self.currentToken.rawTokenKind == .keyword && Keyword(self.currentToken.tokenText) == .NEW)
  }

  /// SANY's `NewSymb()`:
  ///
  ///     (NEW | CONSTANT | NEW CONSTANT) (IdentDecl [\in Expression] | SomeFixDecl)
  ///   | [NEW] VARIABLE Identifier
  ///   | [NEW] (STATE | ACTION | TEMPORAL) (IdentDecl | SomeFixDecl)
  ///
  /// SANY rejects `\in` after a declarator with arguments; the parser keeps it
  /// and the diagnostics pass reports it.
  mutating func parseNewSymbol() -> RawNewSymbolSyntax {
    let newKeyword = self.consume(if: .keyword(.NEW))
    let level = self.newSymbolLevel
    let levelSpecifier = level != nil ? self.consumeAnyToken() : nil

    let declarator: RawNewSymbolSyntax.Declarator
    var bound: RawBoundClauseSyntax? = nil
    switch level {
    case .VARIABLE?, .VARIABLES?:
      let (unexpectedBeforeName, name) = self.expectName()
      declarator = .identifier(
        RawIdentifierDeclaratorSyntax(unexpectedBeforeName, name: name, arity: nil, arena: self.arena)
      )
    case .STATE?, .ACTION?, .ACTIONS?, .TEMPORAL?, .TEMPORALS?:
      declarator = self.parseNewSymbolDeclarator()
    default:
      declarator = self.parseNewSymbolDeclarator()
      if case .identifier(let identifier) = declarator {
        bound = self.parseMaybeBound()
        if let clause = bound, identifier.arity != nil {
          // SANY: "declared symbol with arguments before \\in".
          bound = RawBoundClauseSyntax(
            inOperator: self.withDiagnostic(.boundOnDeclaratorWithArguments, on: clause.inOperator),
            domain: clause.domain,
            arena: self.arena
          )
        }
      }
    }
    return RawNewSymbolSyntax(
      newKeyword: newKeyword,
      levelSpecifier: levelSpecifier,
      declarator: declarator,
      bound: bound,
      arena: self.arena
    )
  }

  private mutating func parseNewSymbolDeclarator() -> RawNewSymbolSyntax.Declarator {
    switch self.parseDeclarator() {
    case .identifier(let node): return .identifier(node)
    case .prefixOperator(let node): return .prefixOperator(node)
    case .infixOperator(let node): return .infixOperator(node)
    case .postfixOperator(let node): return .postfixOperator(node)
    }
  }
}
