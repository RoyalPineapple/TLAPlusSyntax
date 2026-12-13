import TLAPlusSyntax

public enum PlusCalSyntaxError: Error, Equatable, Sendable {
  case incompleteAlgorithm
  case expectedLabel
  case expectedStatement
  case expectedVariableInitializer
  case expectedDefinitionBody
  case expectedAssignmentValue
  case expectedAssignmentIndex
  case expectedGuardCondition
  case expectedIfCondition
  case expectedWithDomain
  case expectedMultipleEitherClauses
  case expectedAssertCondition
  case expectedWhileCondition
  case expectedPrintValue
  case expectedGotoTarget
  case expectedInitializedWithBinding
  case expectedSingleBareStatement
  case inconsistentStatementDialect
  case invalidProcedureBinding
  case invalidThenSemicolon
  case expectedCallArgument
  case expectedMacroCallArgument
  case expectedProcedureParameterDefault
  case expectedProcessDomain
  case invalidPhysicalComment
  case invalidLayoutTrivia
  case expectedBracedBody
  case expectedAlternative
  case unscopedPreviousValue
  case unexpectedExpressionDelimiter
  case expectedTranslationRegion
  case invalidTranslationBody
}

/// A TLA+ document with an optional typed PlusCal view of one physical comment.
public struct SourceFileSyntax: CustomStringConvertible, Sendable {
  public enum TranslationStatus: Equatable, Sendable {
    /// No complete, uniquely paired translation is available.
    case absent
    /// The input contains a translation whose correspondence has not been checked.
    case unverified
    /// An algorithm or translation body edit changed the source revision.
    case stale
  }

  /// The physical marker lines and body of a uniquely paired translation.
  /// All ranges are half-open UTF-8 byte offsets in the current revision.
  public struct TranslationRegion: Equatable, Sendable {
    /// The entire opening line, including indentation, checksums and line ending.
    public let openingMarkerRange: Range<Int>
    /// The entire closing line, including indentation and line ending.
    public let closingMarkerRange: Range<Int>

    public var bodyRange: Range<Int> { openingMarkerRange.upperBound..<closingMarkerRange.lowerBound }
    public var range: Range<Int> { openingMarkerRange.lowerBound..<closingMarkerRange.upperBound }

    package init(openingMarkerRange: Range<Int>, closingMarkerRange: Range<Int>) {
      precondition(
        openingMarkerRange.lowerBound >= 0 && !openingMarkerRange.isEmpty && !closingMarkerRange.isEmpty
          && openingMarkerRange.upperBound <= closingMarkerRange.lowerBound
      )
      self.openingMarkerRange = openingMarkerRange
      self.closingMarkerRange = closingMarkerRange
    }

    fileprivate func shifted(by delta: Int) -> Self {
      Self(
        openingMarkerRange: (openingMarkerRange.lowerBound + delta)..<(openingMarkerRange.upperBound + delta),
        closingMarkerRange: (closingMarkerRange.lowerBound + delta)..<(closingMarkerRange.upperBound + delta)
      )
    }
  }

  private let root: Syntax
  public let diagnostics: [ParseDiagnostic]
  /// The UTF-8 byte range of the recognized algorithm comment in this revision.
  public let algorithmRange: Range<Int>?
  public let dialect: AlgorithmSyntax.Dialect?
  package let explicitAlgorithmEnd: AbsolutePosition?
  /// The UTF-8 byte range of the retained translation in this revision.
  public let translationRange: Range<Int>?
  /// The unique region after the algorithm in its module or in standalone headerless source.
  public let translationRegion: TranslationRegion?
  public let translationStatus: TranslationStatus

  package init(
    source: [UInt8],
    algorithm: RawSyntax?,
    algorithmRange: Range<Int>?,
    diagnostics: [ParseDiagnostic],
    translationRange: Range<Int>? = nil,
    translationRegion: TranslationRegion? = nil,
    dialect: AlgorithmSyntax.Dialect? = nil,
    explicitAlgorithmEnd: AbsolutePosition? = nil
  ) {
    let children: [RawSyntax]
    let typedDialect: AlgorithmSyntax.Dialect?
    var diagnostics = diagnostics
    let algorithmRange = algorithmRange.flatMap { range -> Range<Int>? in
      guard range.lowerBound >= 0, range.upperBound <= source.count, !range.isEmpty else { return nil }
      return range
    }
    if let algorithm, let algorithmRange,
      let overlay = AlgorithmSyntax(Syntax(root: algorithm)),
      source[algorithmRange].elementsEqual(overlay.syntaxTextBytes)
    {
      children = [
        Self.uninterpreted(source[..<algorithmRange.lowerBound]),
        algorithm,
        Self.uninterpreted(source[algorithmRange.upperBound...]),
      ]
      typedDialect = overlay.dialect
    } else {
      children = [Self.uninterpreted(source[...])]
      typedDialect = nil
      if algorithm != nil {
        diagnostics.append(
          ParseDiagnostic(
            code: "plusCal.overlayMismatch",
            message: "The PlusCal syntax does not reproduce its comment",
            range: algorithmRange ?? (0..<0)
          )
        )
      }
    }

    let translationRange = (translationRegion?.range ?? translationRange).flatMap { range -> Range<Int>? in
      guard range.lowerBound >= 0, range.upperBound <= source.count, !range.isEmpty,
        algorithmRange?.overlaps(range) != true
      else { return nil }
      return range
    }
    self.init(
      root: Syntax(root: RawSyntax(.plusCalSourceFile, children), diagnostics: diagnostics),
      diagnostics: diagnostics,
      algorithmRange: algorithmRange,
      dialect: typedDialect ?? dialect,
      explicitAlgorithmEnd: explicitAlgorithmEnd,
      translationRange: translationRange,
      translationRegion: translationRange == nil ? nil : translationRegion,
      translationStatus: translationRange == nil ? .absent : .unverified
    )
  }

  private init(
    root: Syntax,
    diagnostics: [ParseDiagnostic],
    algorithmRange: Range<Int>?,
    dialect: AlgorithmSyntax.Dialect?,
    explicitAlgorithmEnd: AbsolutePosition?,
    translationRange: Range<Int>?,
    translationRegion: TranslationRegion?,
    translationStatus: TranslationStatus
  ) {
    self.root = root
    self.diagnostics = diagnostics
    self.algorithmRange = algorithmRange
    self.dialect = dialect
    self.explicitAlgorithmEnd = explicitAlgorithmEnd
    self.translationRange = translationRange
    self.translationRegion = translationRegion
    self.translationStatus = translationStatus
  }

  public var syntaxTextBytes: [UInt8] { self.root.syntaxTextBytes }
  public var description: String { self.root.description }

  public var algorithm: AlgorithmSyntax? {
    let children = self.root.children(viewMode: .all)
    return children.count == 3 ? AlgorithmSyntax(children[1]) : nil
  }

  public func requireSingleCompleteAlgorithm() throws -> AlgorithmSyntax {
    if let first = self.diagnostics.first { throw first }
    guard let algorithm = self.algorithm, !Self.containsRecoverySyntax(Syntax(algorithm)) else {
      throw PlusCalSyntaxError.incompleteAlgorithm
    }
    return algorithm
  }

  fileprivate static func containsRecoverySyntax(_ syntax: Syntax) -> Bool {
    var pending = [syntax]
    while let node = pending.popLast() {
      if node.kind == .unexpectedNodes || node.kind == .expression(.missing)
        || TokenSyntax(node)?.presence == .missing || node.kind == .token(.unexpected)
      {
        return true
      }
      pending.append(contentsOf: node.children(viewMode: .all).reversed())
    }
    return false
  }

  /// Assemble a candidate for PlusCalParser's complete layout check.
  /// A nil result indicates that the caller supplied the selected occurrence itself.
  package func assemblingStatementReplacement(
    _ id: SyntaxIdentifier, with statement: StatementSyntax, discardingInternalComments: Bool
  ) throws -> Self? {
    let algorithm = try requireSingleCompleteAlgorithm()
    guard let target = root.node(at: id) else { throw SyntaxError.staleOccurrence }
    guard StatementSyntax(target) != nil, let parent = target.parent,
      [.plusCalStatementList, .plusCalLabeledStmt, .plusCalIfStmt].contains(parent.kind)
    else { throw PlusCalSyntaxError.expectedStatement }
    if statement.id == id { return nil }
    guard !Self.containsRecoverySyntax(Syntax(statement)) else { throw PlusCalSyntaxError.incompleteAlgorithm }
    try StatementSyntax.checkDialect(algorithm.dialect, in: [statement])
    try ModuleSyntax.checkRemoval(of: target, discardingInternalComments: discardingInternalComments)

    let donor = statement._syntaxNode.raw
    let trivia = try checkedExpressionTrivia(Trivia(bytes: target.raw.leadingTrivia + donor.leadingTrivia))
    let replacement = donor.withLeadingTrivia(trivia)
    guard let updated = algorithm._syntaxNode.replacingRawDescendant(target, with: replacement) else {
      throw SyntaxError.staleOccurrence
    }
    guard AlgorithmSyntax.isSinglePhysicalComment(Syntax(root: updated).syntaxTextBytes) else {
      throw PlusCalSyntaxError.invalidPhysicalComment
    }
    return replacingAlgorithm(
      with: updated, editedNode: target, byteDelta: Syntax(root: replacement).totalLength.utf8Length - target.totalLength.utf8Length
    )
  }

  /// Replace one label spelling and invalidate any retained translation.
  public func replacingLabel(_ id: SyntaxIdentifier, with label: IdentifierSyntax) throws -> Self {
    let algorithm = try self.requireSingleCompleteAlgorithm()
    guard let target = self.root.node(at: id) else { throw SyntaxError.staleOccurrence }
    guard let labelToken = target.parent?.as(LabeledStmtSyntax.self)?.labelToken, id == labelToken.id else {
      throw PlusCalSyntaxError.expectedLabel
    }
    guard label.text != labelToken.text else { return self }
    guard !StatementSyntax.statementKeywords.contains(label.text),
      !LabeledStmtSyntax.implicitLabels.contains(label.text)
    else {
      throw SyntaxError.reservedIdentifier(label.text)
    }

    return try self.replacingIdentifier(labelToken, with: label, in: algorithm)
  }

  /// Replace one goto destination spelling and invalidate any retained translation.
  /// Use the identifier of the statement's `targetToken` in this file revision.
  public func replacingGotoTarget(_ id: SyntaxIdentifier, with destination: IdentifierSyntax) throws -> Self {
    let algorithm = try self.requireSingleCompleteAlgorithm()
    guard let node = self.root.node(at: id) else { throw SyntaxError.staleOccurrence }
    guard let statement = node.parent?.as(GotoStmtSyntax.self), statement.targetToken.id == id else {
      throw PlusCalSyntaxError.expectedGotoTarget
    }
    guard !StatementSyntax.statementKeywords.contains(destination.text) else {
      throw SyntaxError.reservedIdentifier(destination.text)
    }
    let token = statement.targetToken
    let replacingGlyphWithASCII = IdentifierSyntax.isNumberSetIdentifier(token.text)
      && !IdentifierSyntax.isNumberSetIdentifier(destination.text)
    return try self.replacingIdentifier(
      token, with: destination, in: algorithm, separatingFromWords: token.tokenKind == .stringLiteral || replacingGlyphWithASCII
    )
  }

  private func replacingIdentifier(
    _ token: TokenSyntax, with identifier: IdentifierSyntax, in algorithm: AlgorithmSyntax, separatingFromWords: Bool = false
  ) throws -> Self {
    guard token.text != identifier.text else { return self }
    let leadingTrivia = separatingFromWords && token.leadingTrivia.isEmpty ? [UInt8(32)] : token.leadingTrivia
    let replacement = RawSyntax(
      RawTokenSyntax(kind: .identifier, spelling: Array(identifier.text.utf8), leadingTrivia: leadingTrivia)
    )
    var root = algorithm._syntaxNode
    var target = Syntax(token)
    if separatingFromWords, let following = Self.adjacentFollowingWord(after: target, in: algorithm) {
      guard let separated = root.replacingRawDescendant(Syntax(following), with: following._syntaxNode.raw.prefixed(" "))
      else { throw SyntaxError.staleOccurrence }
      root = Syntax(root: separated, offset: algorithm.position.utf8Offset)
      // Adding the separator after the original token leaves its occurrence position intact.
      guard let positioned = root.tokens().first(where: { $0.position == token.position }) else {
        throw SyntaxError.staleOccurrence
      }
      target = Syntax(positioned)
    }
    if IdentifierSyntax.isNumberSetIdentifier(token.text) {
      try target.checkTokenBoundaries(replacingWith: replacement, within: root.id)
    }
    guard let editedAlgorithm = root.replacingRawDescendant(target, with: replacement) else {
      throw SyntaxError.staleOccurrence
    }
    return self.replacingAlgorithm(
      with: editedAlgorithm,
      editedNode: token,
      byteDelta: Syntax(root: editedAlgorithm).totalLength.utf8Length - algorithm.totalLength.utf8Length
    )
  }

  /// Replace one global, process-local or procedure-local initializer and invalidate any retained translation.
  /// Use the identifier of the binding's `initialValue` in this file revision.
  /// Leading trivia is preserved. Replacing an expression with internal comments requires opting in to their removal.
  public func replacingVariableInitializer(
    _ id: SyntaxIdentifier, with initialValue: ExprSyntax, discardingInternalComments: Bool = false
  ) throws -> Self {
    let algorithm = try self.requireSingleCompleteAlgorithm()
    guard let target = self.root.node(at: id) else { throw SyntaxError.staleOccurrence }
    guard let binding = target.parent?.as(VariableBindingSyntax.self), let value = binding.initialValue, value.id == id,
      let op = binding.initializerOperator,
      binding.parent?.parent?.kind == .plusCalVariableDecl
    else {
      throw PlusCalSyntaxError.expectedVariableInitializer
    }
    return try self.replacingExpression(
      value, with: initialValue, in: algorithm,
      separatingFromWord: op.text == #"\in"#,
      discardingInternalComments: discardingInternalComments
    )
  }

  /// Replace a TLA+ operator or indexed function body and invalidate any retained translation.
  /// Use an identifier from this file revision. Leading trivia is preserved, and removing internal comments requires opting in.
  public func replacingDefinitionBody(
    _ id: SyntaxIdentifier, with body: ExprSyntax, discardingInternalComments: Bool = false
  ) throws -> Self {
    let algorithm = try self.requireSingleCompleteAlgorithm()
    guard let target = self.root.node(at: id) else { throw SyntaxError.staleOccurrence }
    let declaration = target.parent
    let member = declaration?.parent?.kind == .localDeclaration ? declaration?.parent : declaration
    guard member?.parent?.kind == .plusCalDefinitionList, let definitionBody = member?.as(DefinitionSyntax.self)?.body,
      definitionBody.id == id
    else { throw PlusCalSyntaxError.expectedDefinitionBody }
    return try self.replacingExpression(
      definitionBody, with: body, in: algorithm, discardingInternalComments: discardingInternalComments
    )
  }

  /// Replace an assignment's `value` expression and invalidate any retained translation.
  /// Use an identifier from this file revision. Leading trivia is preserved, and removing internal comments requires opting in.
  public func replacingAssignmentValue(
    _ id: SyntaxIdentifier, with value: ExprSyntax, discardingInternalComments: Bool = false
  ) throws -> Self {
    let algorithm = try self.requireSingleCompleteAlgorithm()
    guard let target = self.root.node(at: id) else { throw SyntaxError.staleOccurrence }
    guard let assignment = target.parent?.as(AssignmentStmtSyntax.self), assignment.value.id == id else {
      throw PlusCalSyntaxError.expectedAssignmentValue
    }
    return try self.replacingExpression(
      assignment.value, with: value, in: algorithm, protecting: "||",
      allowingPreviousValue: assignment.path != nil,
      discardingInternalComments: discardingInternalComments
    )
  }

  /// Replace an indexed assignment's index expression and invalidate any retained translation.
  /// Use the identifier of the index in this file revision.
  public func replacingAssignmentIndex(
    _ id: SyntaxIdentifier, with index: ExprSyntax, discardingInternalComments: Bool = false
  ) throws -> Self {
    let algorithm = try self.requireSingleCompleteAlgorithm()
    guard let target = self.root.node(at: id) else { throw SyntaxError.staleOccurrence }
    guard let selector = target.parent?.as(AssignmentIndexSyntax.self), selector.parent?.kind == .plusCalAssignmentPath,
      let current = selector.indices.first(where: { $0.id == id })
    else { throw PlusCalSyntaxError.expectedAssignmentIndex }
    return try self.replacingExpression(
      current, with: index, in: algorithm, protecting: ":=",
      afterIndexSeparator: true, discardingInternalComments: discardingInternalComments
    )
  }

  /// Replace one procedure call argument and invalidate any retained translation.
  /// Use an identifier from this file revision.
  public func replacingCallArgument(
    _ id: SyntaxIdentifier, with argument: ExprSyntax, discardingInternalComments: Bool = false
  ) throws -> Self {
    let algorithm = try self.requireSingleCompleteAlgorithm()
    guard let target = self.root.node(at: id) else { throw SyntaxError.staleOccurrence }
    guard let call = target.parent?.parent?.as(CallStmtSyntax.self),
      let current = call.arguments.first(where: { $0.id == id })
    else { throw PlusCalSyntaxError.expectedCallArgument }
    return try self.replacingExpression(
      current, with: argument, in: algorithm, protecting: ",", discardingInternalComments: discardingInternalComments
    )
  }

  /// Replace one macro invocation argument and invalidate any retained translation.
  /// Use the identifier of an immediate argument in this file revision.
  public func replacingMacroCallArgument(
    _ id: SyntaxIdentifier, with argument: ExprSyntax, discardingInternalComments: Bool = false
  ) throws -> Self {
    let algorithm = try requireSingleCompleteAlgorithm()
    guard let target = root.node(at: id) else { throw SyntaxError.staleOccurrence }
    guard let call = target.parent?.parent?.as(MacroCallStmtSyntax.self),
      let current = call.arguments.first(where: { $0.id == id })
    else { throw PlusCalSyntaxError.expectedMacroCallArgument }
    return try replacingExpression(
      current, with: argument, in: algorithm, protecting: ",", discardingInternalComments: discardingInternalComments
    )
  }

  /// Replace one existing procedure parameter default and invalidate any retained translation.
  /// Use the identifier of the parameter binding's `initialValue` in this file revision.
  public func replacingProcedureParameterDefault(
    _ id: SyntaxIdentifier, with defaultValue: ExprSyntax, discardingInternalComments: Bool = false
  ) throws -> Self {
    let algorithm = try requireSingleCompleteAlgorithm()
    guard let target = root.node(at: id) else { throw SyntaxError.staleOccurrence }
    guard let parameter = target.parent?.as(VariableBindingSyntax.self), let current = parameter.initialValue,
      current.id == id, let parameters = parameter.parent,
      let procedure = parameters.parent?.as(ProcedureDeclSyntax.self), procedure.parameters.id == parameters.id
    else { throw PlusCalSyntaxError.expectedProcedureParameterDefault }
    return try replacingExpression(
      current, with: defaultValue, in: algorithm, protecting: ",", discardingInternalComments: discardingInternalComments
    )
  }

  /// Replace the expression in one process equality or membership binding, preserving the operator.
  /// Use the identifier of the process's `domain` in this file revision.
  public func replacingProcessDomain(
    _ id: SyntaxIdentifier, with domain: ExprSyntax, discardingInternalComments: Bool = false
  ) throws -> Self {
    let algorithm = try requireSingleCompleteAlgorithm()
    guard let target = root.node(at: id) else { throw SyntaxError.staleOccurrence }
    guard let process = target.parent?.as(ProcessDeclSyntax.self), process.domain.id == id else {
      throw PlusCalSyntaxError.expectedProcessDomain
    }
    return try replacingExpression(
      process.domain, with: domain, in: algorithm, separatingFromWord: process.bindingOperator.text == #"\in"#,
      discardingInternalComments: discardingInternalComments
    )
  }

  /// Replace an `await` or `when` condition and invalidate any retained translation.
  /// Use the identifier of the condition in this file revision.
  public func replacingGuardCondition(
    _ id: SyntaxIdentifier, with condition: ExprSyntax, discardingInternalComments: Bool = false
  ) throws -> Self {
    let algorithm = try self.requireSingleCompleteAlgorithm()
    guard let target = self.root.node(at: id) else { throw SyntaxError.staleOccurrence }
    guard let statement = target.parent?.as(GuardStmtSyntax.self), statement.condition.id == id else {
      throw PlusCalSyntaxError.expectedGuardCondition
    }
    return try self.replacingExpression(
      statement.condition, with: condition, in: algorithm, separatingFromWord: true,
      discardingInternalComments: discardingInternalComments
    )
  }

  /// Replace one `if` condition and invalidate any retained translation.
  /// Use the identifier of the condition in this file revision.
  public func replacingIfCondition(
    _ id: SyntaxIdentifier, with condition: ExprSyntax, discardingInternalComments: Bool = false
  ) throws -> Self {
    let algorithm = try self.requireSingleCompleteAlgorithm()
    guard let target = self.root.node(at: id) else { throw SyntaxError.staleOccurrence }
    let statement = target.parent?.as(IfStmtSyntax.self)
    let elsif = target.parent?.as(ElsifClauseSyntax.self)
    guard let current = statement?.condition ?? elsif?.condition, current.id == id else {
      throw PlusCalSyntaxError.expectedIfCondition
    }
    let thenKeyword = statement?.thenKeyword ?? elsif?.thenKeyword
    return try self.replacingExpression(
      current, with: condition, in: algorithm, separatingFromWord: thenKeyword != nil,
      discardingInternalComments: discardingInternalComments
    )
  }

  /// Replace one `with` binding's value and invalidate any retained translation.
  /// Use the identifier of that binding's `initialValue` in this file revision.
  public func replacingWithDomain(
    _ id: SyntaxIdentifier, with expression: ExprSyntax, discardingInternalComments: Bool = false
  ) throws -> Self {
    let algorithm = try self.requireSingleCompleteAlgorithm()
    guard let target = self.root.node(at: id) else { throw SyntaxError.staleOccurrence }
    guard let binding = target.parent?.as(VariableBindingSyntax.self), let value = binding.initialValue, value.id == id,
      let op = binding.initializerOperator,
      binding.parent?.parent?.kind == .plusCalWithStmt
    else { throw PlusCalSyntaxError.expectedWithDomain }
    return try self.replacingExpression(
      value, with: expression, in: algorithm,
      separatingFromWord: op.text == #"\in"#,
      discardingInternalComments: discardingInternalComments
    )
  }

  /// Replace the condition of a single loop, preserving its dialect and body.
  public func replacingWhileCondition(
    _ id: SyntaxIdentifier, with condition: ExprSyntax, discardingInternalComments: Bool = false
  ) throws -> Self {
    let algorithm = try requireSingleCompleteAlgorithm()
    guard let target = root.node(at: id) else { throw SyntaxError.staleOccurrence }
    guard let loop = target.parent?.as(WhileStmtSyntax.self), loop.condition.id == id else {
      throw PlusCalSyntaxError.expectedWhileCondition
    }
    return try replacingExpression(
      loop.condition, with: condition, in: algorithm, separatingFromWord: loop.doKeyword != nil,
      discardingInternalComments: discardingInternalComments
    )
  }

  /// Replace the operand of one print statement without changing its terminator.
  public func replacingPrintValue(
    _ id: SyntaxIdentifier, with value: ExprSyntax, discardingInternalComments: Bool = false
  ) throws -> Self {
    let algorithm = try requireSingleCompleteAlgorithm()
    guard let target = root.node(at: id) else { throw SyntaxError.staleOccurrence }
    guard let statement = target.parent?.as(PrintStmtSyntax.self), statement.value.id == id else {
      throw PlusCalSyntaxError.expectedPrintValue
    }
    return try replacingExpression(
      statement.value, with: value, in: algorithm, separatingFromWord: true,
      discardingInternalComments: discardingInternalComments
    )
  }

  /// Replace one assertion condition and invalidate any retained translation.
  /// Use the identifier of the condition in this file revision.
  public func replacingAssertCondition(
    _ id: SyntaxIdentifier, with condition: ExprSyntax, discardingInternalComments: Bool = false
  ) throws -> Self {
    let algorithm = try self.requireSingleCompleteAlgorithm()
    guard let target = self.root.node(at: id) else { throw SyntaxError.staleOccurrence }
    guard let statement = target.parent?.as(AssertStmtSyntax.self), statement.condition.id == id else {
      throw PlusCalSyntaxError.expectedAssertCondition
    }
    return try self.replacingExpression(
      statement.condition, with: condition, in: algorithm, separatingFromWord: true,
      discardingInternalComments: discardingInternalComments
    )
  }

  private func replacingExpression(
    _ current: ExprSyntax, with donor: ExprSyntax, in algorithm: AlgorithmSyntax,
    protecting delimiter: String? = nil, separatingFromWord: Bool = false,
    allowingPreviousValue: Bool = false, afterIndexSeparator: Bool = false, discardingInternalComments: Bool
  ) throws -> Self {
    let source = Syntax(donor)
    if let issue = source.overlappingParseDiagnostic { throw issue }
    guard !Self.containsRecoverySyntax(source) else { throw PlusCalSyntaxError.incompleteAlgorithm }
    let expression = afterIndexSeparator ? groupEmbeddedExpression(donor, protecting: ",") : donor
    switch expression.expressionKind {
    case .operatorReference, .lambda, .assumeProve, .proofStepReference:
      throw SyntaxError.expectedExpression
    default:
      break
    }
    guard !expression.containsPreviousFact else { throw SyntaxError.expectedExpression }
    guard allowingPreviousValue || !Self.containsUnscopedPreviousValue(expression) else {
      throw PlusCalSyntaxError.unscopedPreviousValue
    }
    let currentRaw = current._syntaxNode.raw
    let expressionForProtection: ExprSyntax
    if case .junctionList = expression.expressionKind {
      // Capture the first bullet's column before detaching a positioned expression.
      expressionForProtection = ExprSyntax(node: try JunctionListExprSyntax.placingElement(expression, below: -2))
    } else {
      expressionForProtection = delimiter == nil ? expression : expression.trimmed
    }
    let protectedExpression =
      delimiter.map { groupEmbeddedExpression(expressionForProtection, protecting: $0) } ?? expressionForProtection
    let checkFirstToken = separatingFromWord && currentRaw.leadingTrivia.isEmpty
    let checkLastToken = Self.adjacentFollowingWord(after: Syntax(current), in: algorithm) != nil
    let tokens = checkFirstToken || checkLastToken ? protectedExpression.tokens() : []
    let joinsPreviousWord = checkFirstToken && tokens.first.map(Self.isWordToken) == true
    let joinsFollowingWord = checkLastToken && tokens.last.map(Self.isWordToken) == true
    let adjustedExpression: ExprSyntax
    if joinsPreviousWord || joinsFollowingWord {
      if case .junctionList = protectedExpression.expressionKind {
        adjustedExpression = .parentheses(protectedExpression)
      } else {
        adjustedExpression = .parentheses(protectedExpression.trimmed)
      }
    } else {
      adjustedExpression = protectedExpression
    }
    guard PlusCalExpressionBoundary.firstDelimiter(in: adjustedExpression, afterIndexSeparator: afterIndexSeparator) == nil
    else {
      throw PlusCalSyntaxError.unexpectedExpressionDelimiter
    }
    let replacement = adjustedExpression._syntaxNode.raw.withExpressionTrivia(currentRaw.leadingTrivia)
    let currentBytes = current.syntaxTextBytes
    let replacementBytes = Syntax(root: replacement).syntaxTextBytes
    if currentBytes == replacementBytes { return self }
    if !discardingInternalComments,
      current.tokens().dropFirst().contains(where: { $0.leadingTrivia.contains(40) || $0.leadingTrivia.contains(92) })
    {
      throw SyntaxError.wouldDiscardComments
    }

    try current._syntaxNode.checkTokenBoundaries(replacingWith: replacement, within: algorithm.id)
    guard let editedAlgorithm = algorithm._syntaxNode.replacingRawDescendant(Syntax(current), with: replacement) else {
      throw SyntaxError.staleOccurrence
    }
    guard AlgorithmSyntax.isSinglePhysicalComment(Syntax(root: editedAlgorithm).syntaxTextBytes) else {
      throw PlusCalSyntaxError.invalidPhysicalComment
    }
    return self.replacingAlgorithm(
      with: editedAlgorithm,
      editedNode: current,
      byteDelta: replacementBytes.count - currentBytes.count
    )
  }

  private static func containsUnscopedPreviousValue(_ expression: ExprSyntax) -> Bool {
    var pending = [expression._syntaxNode.raw]
    while let node = pending.popLast() {
      if node.kind == .expression(.previousValue) { return true }
      if node.kind == .exceptUpdate {
        // EXCEPT binds @ only in the update value, after the path and equals sign.
        pending.append(contentsOf: node.children.dropLast())
      } else {
        pending.append(contentsOf: node.children)
      }
    }
    return false
  }

  private static func adjacentFollowingWord(after occurrence: Syntax, in algorithm: AlgorithmSyntax) -> TokenSyntax? {
    var cursor = occurrence
    while cursor.id != algorithm.id, let parent = cursor.parent {
      let children = parent.children(viewMode: .sourceAccurate)
      guard let offset = children.firstIndex(where: { $0.id == cursor.id }) else { return nil }
      if var following = children.dropFirst(offset + 1).first(where: { $0.totalLength.utf8Length > 0 }) {
        while true {
          if let token = TokenSyntax(following) { return token.leadingTrivia.isEmpty && Self.isWordToken(token) ? token : nil }
          guard let child = following.children(viewMode: .sourceAccurate).first(where: { $0.totalLength.utf8Length > 0 })
          else { return nil }
          following = child
        }
      }
      cursor = parent
    }
    return nil
  }

  private static func isWordToken(_ token: TokenSyntax) -> Bool {
    switch token.tokenKind {
    case .identifier, .keyword, .integer: true
    default: false
    }
  }

  private func replacingAlgorithm(with algorithm: RawSyntax, editedNode: some SyntaxProtocol, byteDelta: Int) -> Self {
    var documentChildren = self.root.raw.children
    documentChildren[1] = algorithm

    let translationRange = self.translationRange.map { range in
      guard range.lowerBound >= editedNode.endPosition.utf8Offset else { return range }
      return (range.lowerBound + byteDelta)..<(range.upperBound + byteDelta)
    }
    let translationRegion = self.translationRegion.map { region in
      region.range.lowerBound >= editedNode.endPosition.utf8Offset ? region.shifted(by: byteDelta) : region
    }
    return Self(
      root: Syntax(root: RawSyntax(.plusCalSourceFile, documentChildren)),
      diagnostics: self.diagnostics,
      algorithmRange: self.algorithmRange.map { $0.lowerBound..<($0.upperBound + byteDelta) },
      dialect: self.dialect,
      explicitAlgorithmEnd: self.explicitAlgorithmEnd?.advanced(by: byteDelta),
      translationRange: translationRange,
      translationRegion: translationRegion,
      translationStatus: translationRange == nil ? .absent : .stale
    )
  }

  /// Install a region already checked against the edited source by PlusCalParser.
  package func recordingTranslationBodyEdit(source: [UInt8], region: TranslationRegion) throws -> Self {
    var documentChildren = root.raw.children
    guard let algorithmRange, translationRegion != nil, documentChildren.count == 3,
      algorithmRange.upperBound <= region.range.lowerBound, region.range.upperBound <= source.count
    else { throw PlusCalSyntaxError.expectedTranslationRegion }
    documentChildren[2] = Self.uninterpreted(source[algorithmRange.upperBound...])
    return Self(
      root: Syntax(root: RawSyntax(.plusCalSourceFile, documentChildren)),
      diagnostics: diagnostics,
      algorithmRange: algorithmRange,
      dialect: dialect,
      explicitAlgorithmEnd: explicitAlgorithmEnd,
      translationRange: region.range,
      translationRegion: region,
      translationStatus: .stale
    )
  }

  private static func uninterpreted(_ bytes: ArraySlice<UInt8>) -> RawSyntax {
    // Outside the overlay, the original TLA+ bytes are retained as source.
    RawSyntax(RawTokenSyntax(kind: .unexpected, spelling: Array(bytes)))
  }
}

extension AlgorithmSyntax {
  /// The complete algorithm comment, including its delimiters and internal trivia.
  ///
  /// This operation validates the physical block comment and retains its exact
  /// bytes. Callers supply any whitespace before or after it.
  public func commentTrivia() throws -> Trivia {
    guard !SourceFileSyntax.containsRecoverySyntax(Syntax(self)) else {
      throw PlusCalSyntaxError.incompleteAlgorithm
    }
    let bytes = syntaxTextBytes
    guard Self.isSinglePhysicalComment(bytes) else {
      throw PlusCalSyntaxError.invalidPhysicalComment
    }
    return Trivia(bytes: bytes)
  }

  /// Insert the complete algorithm comment immediately before the module footer.
  public func embedded(in module: ModuleSyntax) -> SourceFileSyntax {
    let footer = module.children(viewMode: .all)[5]
    let offset = footer.positionAfterSkippingLeadingTrivia.utf8Offset - module.position.utf8Offset
    var source = module.syntaxTextBytes
    let comment = self.syntaxTextBytes
    source.insert(contentsOf: comment + [UInt8(ascii: "\n")], at: offset)
    let commentRange = offset..<(offset + comment.count)
    guard Self.isSinglePhysicalComment(comment) else {
      return SourceFileSyntax(
        source: source,
        algorithm: nil,
        algorithmRange: nil,
        diagnostics: [
          ParseDiagnostic(
            code: "plusCal.invalidPhysicalComment",
            message: "Expected the algorithm bytes to form one complete block comment.",
            range: commentRange
          )
        ],
        dialect: self.dialect
      )
    }
    return SourceFileSyntax(
      source: source,
      algorithm: self._syntaxNode.raw,
      algorithmRange: commentRange,
      diagnostics: []
    )
  }

  fileprivate static func isSinglePhysicalComment(_ bytes: [UInt8]) -> Bool {
    let open = (UInt8(ascii: "("), UInt8(ascii: "*"))
    let close = (UInt8(ascii: "*"), UInt8(ascii: ")"))
    guard bytes.count >= 4, (bytes[0], bytes[1]) == open else { return false }

    // Inside a TLA+ block comment, delimiter pairs count even in quoted text.
    var depth = 1
    var index = 2
    while index < bytes.count - 1 {
      let pair = (bytes[index], bytes[index + 1])
      if pair == open {
        depth += 1
        index += 2
      } else if pair == close {
        depth -= 1
        index += 2
        if depth == 0 { return index == bytes.count }
      } else {
        index += 1
      }
    }
    return false
  }
}

extension Trivia {
  /// The standalone line comment that opens a retained PlusCal translation.
  /// Supply a newline on each side when adding it to a module.
  public static var beginTranslation: Self { .lineComment(#"\* BEGIN TRANSLATION"#) }

  /// The standalone line comment that closes a retained PlusCal translation.
  /// Supply a newline on each side when adding it to a module.
  public static var endTranslation: Self { .lineComment(#"\* END TRANSLATION"#) }
}
