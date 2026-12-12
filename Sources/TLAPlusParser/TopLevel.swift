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
    let name = expectIdentifier()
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
    if atAssumptionKeyword {
      var fields = [consumeAnyToken()]
      if atDefinitionStart {
        fields.append(expectIdentifier())
        fields.append(consumeAnyToken())
      }
      fields.append(parseSequenceExpression())
      return RawSyntax(.assumptionDeclaration, fields)
    }
    if let local = consume(if: .keyword, "LOCAL") {
      guard let declaration = parseDefinition() else {
        abandonParsing("unsupportedLocalDeclaration", "Expected a supported definition or INSTANCE after LOCAL.")
        return RawSyntax(.unexpectedNodes, [local])
      }
      return RawSyntax(.localDeclaration, [local, declaration])
    }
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

  mutating func parseDefinition() -> RawSyntax? {
    if let definition = parseUnaryOperatorDefinition() { return definition }
    if let definition = parseInfixDefinition() { return definition }
    if atDefinitionStart || atOperatorParameterList { return parseOperatorDefinition() }
    if atFunctionDefinitionStart { return parseFunctionDefinition() }
    if at(.keyword, "INSTANCE") { return parseInstance() }
    return nil
  }

  mutating func parseRecursiveDeclaration(after layoutColumn: Int = -1) -> RawSyntax {
    var fields = [consumeAnyToken()]
    repeat {
      if currentToken.column <= layoutColumn || atDefinitionStart || atParameterizedDefinitionStart
        || atFunctionDefinitionStart
      {
        diagnoseMissing("missingIdentifier", "Expected a name in the RECURSIVE declaration.")
        fields.append(RawSyntax(.operatorSignature, [missingToken(.identifier)]))
        break
      }
      if atSymbolicOperatorDeclaration {
        fields.append(RawSyntax(.operatorSignature, [missingToken(.identifier)]))
        abandonParsing("unsupportedDeclaration", "Symbolic RECURSIVE signatures are outside the supported grammar.")
        break
      }
      fields.append(parseOperatorDeclaration(wrappingBareName: true))
      guard let comma = consume(if: .punctuation, ",") else { break }
      fields.append(comma)
    } while true
    return RawSyntax(.recursiveDeclaration, fields)
  }

  private mutating func parseOperatorDeclaration(wrappingBareName: Bool = false) -> RawSyntax {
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
    if at(.keyword, "ASSUME") {
      fields.append(parseAssumeProve())
    } else {
      if atBoxedProofKeyword("ASSUME") {
        abandonParsing("unsupportedAssumeProve", "Boxed ASSUME/PROVE statements are outside the supported grammar.")
      }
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
        if start == .boxed {
          abandonParsing("unsupportedAssumeProve", "Boxed ASSUME/PROVE statements are outside the supported grammar.")
        } else if frames.count >= maximumNestingLevel {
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
    if !hasAbandonedParsing, atBoxedProofKeyword("PROVE") {
      abandonParsing("unsupportedAssumeProve", "Boxed ASSUME/PROVE statements are outside the supported grammar.")
    }
    if !hasAbandonedParsing, let prove = consume(if: .keyword, "PROVE") {
      fields.append(prove)
      fields.append(
        parseSequenceExpression(
          stoppingBefore: { nestingLevel > 0 && Self.isAssumeProveSeparator($0) }, nestingLevel: nestingLevel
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
    if !hasAbandonedParsing, atBoxedProofKeyword("PROVE") {
      abandonParsing("unsupportedAssumeProve", "Boxed ASSUME/PROVE statements are outside the supported grammar.")
    }
    if hasAbandonedParsing { return RawSyntax(.expression(.missing), []) }
    if at(.keyword, "NEW") || newProofSymbolQualifier != nil {
      return parseNewProofSymbol(nestingLevel: nestingLevel)
    }
    return parseSequenceExpression(stoppingBefore: Self.isAssumeProveSeparator, nestingLevel: nestingLevel)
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
      symbol = parseSymbolicProofSignature() ?? parseOperatorDeclaration()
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
    if at(.punctuation, "\\in") || at(.punctuation, "∈") {
      if role != .constant {
        diagnose("invalidNewSymbolDomain", "Only a constant declaration can have a membership domain.")
      } else if symbol.kind == .operatorSignature {
        diagnose("invalidNewSymbolDomain", "An operator signature cannot have a membership domain.")
      }
      fields.append(consumeAnyToken())
      fields.append(parseSequenceExpression(stoppingBefore: Self.isAssumeProveSeparator, nestingLevel: nestingLevel))
    }
    return RawSyntax(.newProofSymbol, fields)
  }

  private mutating func parseSymbolicProofSignature() -> RawSyntax? {
    if let left = consume(if: .punctuation, "_") {
      let spelling = currentToken.text
      if at(.punctuation), Self.isPostfixOperator(spelling) {
        return RawSyntax(.operatorSignature, [left, consumeAnyToken()])
      }
      if at(.punctuation), ExprSyntax.Operator(spelling: spelling) != nil || ["\\X", "\\times", "×"].contains(spelling) {
        let op = consumeAnyToken()
        return RawSyntax(.operatorSignature, [left, op, expect(.punctuation, "_", diagnostic: "missingOperatorPlaceholder")])
      }
      diagnoseMissing("missingProofSymbolOperator", "Expected an infix or postfix operator after '_'.")
      return RawSyntax(.operatorSignature, [left, missingToken(.punctuation)])
    }

    guard at(.punctuation) || at(.keyword) else { return nil }
    let spelling = currentToken.text
    guard spelling == "-." || spelling != "-" && ExprSyntax.PrefixOperator(spelling: spelling) != nil else { return nil }
    let op = consumeAnyToken()
    return RawSyntax(.operatorSignature, [op, expect(.punctuation, "_", diagnostic: "missingOperatorPlaceholder")])
  }

  private enum NestedAssumeProveStart: Equatable {
    case bare, labeled, boxed
  }

  private var nestedAssumeProveStart: NestedAssumeProveStart? {
    if at(.keyword, "ASSUME") { return .bare }
    if atBoxedProofKeyword("ASSUME") { return .boxed }
    guard at(.identifier), peek().text == "::" else { return nil }
    var lookahead = lexemes
    _ = lookahead.next()
    guard let next = lookahead.next() else { return nil }
    if next.tokenKind == .keyword && next.text == "ASSUME" { return .labeled }
    if next.tokenKind == .punctuation, ["[]", "□"].contains(next.text), lookahead.peek().text == "ASSUME" {
      return .boxed
    }
    return nil
  }

  func atBoxedProofKeyword(_ keyword: String) -> Bool {
    guard at(.punctuation, "[]") || at(.punctuation, "□") else { return false }
    let following = peek()
    return following.tokenKind == .keyword && following.text == keyword
  }

  private static func isAssumeProveSeparator(_ token: Lexer.Lexeme) -> Bool {
    token.tokenKind == .punctuation && token.text == "," || token.tokenKind == .keyword && token.text == "PROVE"
  }

  var atTerminalProofStart: Bool {
    isTerminalProofKeyword(currentToken) || at(.keyword, "PROOF") && isTerminalProofKeyword(peek())
  }

  private func isTerminalProofKeyword(_ token: Lexer.Lexeme) -> Bool {
    token.tokenKind == .keyword && ["BY", "OBVIOUS", "OMITTED"].contains(token.text)
  }

  mutating func parseTerminalProof(allowingStepReferences: Bool = false) -> RawSyntax {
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
      fields.append(parseProofUseBody(allowingStepReferences: allowingStepReferences))
    }
    return RawSyntax(.terminalProof, fields)
  }

  mutating func parseUseOrHide(inProof: Bool = false) -> RawSyntax {
    let allowsOnly = inProof && at(.keyword, "USE")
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
    let body = parseProofUseBody(allowingStepReferences: inProof)
    fields.append(unexpected.map { RawSyntax(.proofUseBody, [$0] + body.children) } ?? body)
    return RawSyntax(.useOrHideDeclaration, fields)
  }

  /// As in SANY's UseOrHideOrBy, the optional fact list precedes a DEF list.
  mutating func parseProofUseBody(allowingStepReferences: Bool = false) -> RawSyntax {
    var fields: [RawSyntax] = []
    if atProofUseBodyBoundary, !(allowingStepReferences && atProofStepReference) {
      diagnoseMissing("missingProofUseBody", "Expected proof facts or a DEF list.")
    } else if !Self.isProofDefinitionKeyword(currentToken) {
      let facts = parseProofReferenceList(isDefinition: false, allowingStepReferences: allowingStepReferences)
      fields.append(RawSyntax(.proofFactList, facts))
    }
    if !hasAbandonedParsing, Self.isProofDefinitionKeyword(currentToken) {
      let keyword = consumeAnyToken()
      let definitions = parseProofReferenceList(isDefinition: true, allowingStepReferences: false)
      fields.append(RawSyntax(.proofDefinitionList, [keyword] + definitions))
    }
    return RawSyntax(.proofUseBody, fields)
  }

  private mutating func parseProofReferenceList(isDefinition: Bool, allowingStepReferences: Bool) -> [RawSyntax] {
    var fields: [RawSyntax] = []
    repeat {
      fields.append(parseProofReference(isDefinition: isDefinition, allowingStepReferences: allowingStepReferences))
      guard !hasAbandonedParsing, let comma = consume(if: .punctuation, ",") else { break }
      fields.append(comma)
    } while true
    return fields
  }

  private mutating func parseProofReference(isDefinition: Bool, allowingStepReferences: Bool) -> RawSyntax {
    if allowingStepReferences, atProofStepReference {
      // Keep bare facts in their existing layout. A selector makes the
      // numbered reference the base of an expression instead.
      var lookahead = lexemes
      for _ in 0..<3 { _ = lookahead.next() }
      if lookahead.peek().text == "!" {
        return parseSequenceExpression(stoppingBefore: Self.isProofListSeparator, allowingProofStepReferences: true)
      }
      return parseProofStepReference()
    }
    if atProofUseBodyBoundary || Self.isProofListSeparator(currentToken) {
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
    if isDefinition, atStandaloneProofOperator {
      return RawSyntax(.proofOperatorReference, [consumeAnyToken()])
    }
    return parseSequenceExpression(stoppingBefore: Self.isProofListSeparator)
  }

  private static func isProofListSeparator(_ token: Lexer.Lexeme) -> Bool {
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

  private var atStandaloneProofOperator: Bool {
    guard at(.punctuation) || at(.keyword) else { return false }
    let spelling = currentToken.text
    guard ExprSyntax.Operator(spelling: spelling) != nil || ExprSyntax.PrefixOperator(spelling: spelling) != nil
      || ["-.", "^+", "^*", "^#", "'", "′"].contains(spelling)
    else { return false }

    // Prefix and junction operators can also start a full expression.
    var lookahead = self
    guard let next = lookahead.lexemes.next() else { return false }
    lookahead.currentToken = next
    return lookahead.atProofUseBodyBoundary || Self.isProofListSeparator(next)
  }

  private mutating func parseOperatorDefinition() -> RawSyntax {
    let name = expectIdentifier()
    var fields = [name] + parseOperatorParameters()
    if hasAbandonedParsing { return RawSyntax(.unexpectedNodes, fields) }
    fields.append(expect(.punctuation, "==", diagnostic: "missingDefiningOperator"))
    if at(.keyword, "INSTANCE") {
      return parseInstance(definitionHeader: fields)
    }
    fields.append(parseSequenceExpression())
    return RawSyntax(.operatorDeclaration, fields)
  }

  /// Reuse the module definition grammar inside a bounded embedded language region.
  package mutating func parseEmbeddedOperatorDefinition() -> RawSyntax? {
    guard !hasAbandonedParsing, atDefinitionStart || atOperatorParameterList else { return nil }
    return parseOperatorDefinition()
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
  mutating func parseOperatorParameters() -> [RawSyntax] {
    guard let open = consume(if: .punctuation, "(") else { return [] }
    var fields = [open]
    repeat {
      // A definition on the next line is a recovery boundary for the parameter list.
      if currentToken.leadingTrivia.contains(where: { $0 == 10 || $0 == 13 }),
        atDefinitionStart || atParameterizedDefinitionStart
      {
        diagnoseMissing("missingIdentifier", "Expected an operator parameter.")
        fields.append(missingToken(.identifier))
        break
      }
      if at(.punctuation, "_"), Self.isInfixOperatorParameterSymbol(peek()) {
        let left = consumeAnyToken()
        let symbol = consumeAnyToken()
        let right = expect(.punctuation, "_", diagnostic: "missingOperatorPlaceholder")
        fields.append(RawSyntax(.operatorSignature, [left, symbol, right]))
      } else {
        if atSymbolicOperatorDeclaration {
          abandonParsing("unsupportedDeclaration", "Expected a named or infix operator parameter.")
          return fields
        }
        fields.append(parseOperatorDeclaration())
      }
      guard let comma = consume(if: .punctuation, ",") else { break }
      fields.append(comma)
    } while true
    fields.append(expect(.punctuation, ")", diagnostic: "missingRightParen"))
    return fields
  }

  private mutating func parseFunctionDefinition() -> RawSyntax {
    var fields = [expectIdentifier(), consumeAnyToken()]
    repeat {
      let binding = parseBindingPrefix(after: -1, allowsMultipleNames: true, requiresDomain: true)
      // Before a missing bracket the domain can look like a definition head.
      // Keep definition heads on a later line as recovery boundaries.
      let domain = parseSequenceExpression(stoppingBefore: {
        $0.tokenKind == .punctuation && ($0.text == "," || $0.text == "]" || $0.text == "==")
      }, recoveringFunctionDomain: true)
      fields.append(RawSyntax(.quantifierBinding, binding.fields + [domain]))
      guard !hasAbandonedParsing, let comma = consume(if: .punctuation, ",") else { break }
      fields.append(comma)
    } while true
    if hasAbandonedParsing {
      fields += [missingToken(.punctuation, "]"), missingToken(.punctuation, "=="), RawSyntax(.expression(.missing), [])]
    } else {
      fields.append(expect(.punctuation, "]", diagnostic: "missingRightBracket"))
      fields.append(expect(.punctuation, "==", diagnostic: "missingDefiningOperator"))
      fields.append(parseSequenceExpression())
    }
    return RawSyntax(.functionDeclaration, fields)
  }

  private mutating func parseIdentifierList(_ kind: SyntaxKind) -> RawSyntax {
    var fields = [consumeAnyToken()]
    repeat {
      if atDefinitionStart || atParameterizedDefinitionStart || atFunctionDefinitionStart {
        diagnoseMissing("missingIdentifier", "Expected an identifier in the declaration list.")
        fields.append(missingToken(.identifier))
        break
      }
      if kind == .constantsDeclaration, atSymbolicOperatorDeclaration {
        abandonParsing("unsupportedDeclaration", "Symbolic operator constants are outside the supported grammar.")
        break
      }
      let item = kind == .constantsDeclaration ? parseOperatorDeclaration() : expectIdentifier()
      fields.append(item)
      guard let comma = consume(if: .punctuation, ",") else { break }
      fields.append(comma)
    } while true
    return RawSyntax(kind, fields)
  }

  var atDefinitionStart: Bool {
    guard at(.identifier) else { return false }
    let next = peek()
    return next.tokenKind == .punctuation && next.text == "=="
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
      } else if parameter.tokenKind == .punctuation, parameter.text == "_",
        let symbol = lookahead.next(), Self.isInfixOperatorParameterSymbol(symbol)
      {
        let next = lookahead.peek()
        if next.tokenKind == .punctuation, next.text == "_" { _ = lookahead.next() }
      } else {
        return false
      }
      guard let separator = lookahead.next(), separator.tokenKind == .punctuation else { return false }
      if separator.text == ")" {
        let equal = lookahead.peek()
        return equal.tokenKind == .punctuation && equal.text == "=="
      }
      guard separator.text == "," else { return false }
    } while true
  }

  private static func isInfixOperatorParameterSymbol(_ token: Lexer.Lexeme) -> Bool {
    token.tokenKind == .punctuation && ExprSyntax.Operator(spelling: token.text) != nil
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

  private var atSymbolicOperatorDeclaration: Bool {
    if at(.punctuation, "_") { return true }
    guard peek().text == "_" else { return false }
    return at(.punctuation)
      || at(.keyword) && ["DOMAIN", "ENABLED", "SUBSET", "UNCHANGED", "UNION"].contains(currentToken.text)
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
    if level.tokenKind == .integer { return level.spelling.allSatisfy { (48...57).contains($0) } }
    return level.tokenKind == .punctuation && ["*", "+"].contains(level.text)
  }

  private var atFunctionDefinitionStart: Bool {
    guard at(.identifier), peek().text == "[" else { return false }
    var lookahead = lexemes
    _ = lookahead.next()
    guard let binder = lookahead.next() else { return false }
    if binder.tokenKind == .punctuation, binder.text == "<<" { return true }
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
