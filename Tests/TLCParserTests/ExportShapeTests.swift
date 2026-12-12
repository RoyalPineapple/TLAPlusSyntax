import TLCParser
import TLCSyntax
import Testing
import TLAPlusSyntax

private let exportConfiguration = #"""
  \* Configuration λ
  SPECIFICATION Behavior
  CHECK_DEADLOCK FALSE
  CONSTANT Limit <- LimitDefinition
  CONSTANT Copies = 2
  CONSTANT Enabled = TRUE
  CONSTANT Caption = "ready"
  CONSTANT Marker = Ready
  CONSTANT Flags = {Ready, Spare}
  CONSTANT Buckets = {{Ready}, {Spare}}
  CONSTANT DependencyBudget <- [ConfigDependency] BudgetDefinition
  INVARIANT TypeOK
  INVARIANT ConfigOK
  CONSTRAINT StayBounded
  ACTION_CONSTRAINT AllowedStep
  VIEW ShowState
  \* final comment
  """#

@Test func configExportShapePreservesDirectivesBindingsAndPhysicalRanges() throws {
  let source = exportConfiguration.split(separator: "\n").joined(separator: "\r\n") + "\r\n"
  let bytes = Array(source.utf8)
  let config = TLCParser.Parser.parse(source: bytes)
  #expect(config.diagnostics.isEmpty)
  #expect(config.kind == .tlcConfiguration)
  #expect(config.directives.map(\.keyword.text) == [
    "SPECIFICATION", "CHECK_DEADLOCK",
    "CONSTANT", "CONSTANT", "CONSTANT", "CONSTANT", "CONSTANT", "CONSTANT", "CONSTANT", "CONSTANT",
    "INVARIANT", "INVARIANT", "CONSTRAINT", "ACTION_CONSTRAINT", "VIEW",
  ])
  try #require(config.directives.count == 15)
  #expect(config.directives[1].values.map(\.valueKind) == [.boolean])
  #expect(config.directives[1].values.first?.literal?.text == "FALSE")

  let bindings = config.directives.flatMap(\.bindings)
  try #require(bindings.map(\.name.text) == [
    "Limit", "Copies", "Enabled", "Caption", "Marker", "Flags", "Buckets", "DependencyBudget",
  ])
  #expect(bindings.allSatisfy { $0.kind == .tlcConstantBinding })
  #expect(bindings.map(\.value.valueKind) == [.identifier, .integer, .boolean, .string, .identifier, .set, .set, .identifier])
  #expect(bindings[0].assignmentOperator.text == "<-")
  #expect(bindings[1].value.literal?.text == "2")
  #expect(bindings[3].value.literal?.text == #""ready""#)
  #expect(bindings[5].value.elements.map(\.trimmedDescription) == ["Ready", "Spare"])
  #expect(bindings[6].value.elements.map(\.valueKind) == [.set, .set])
  #expect(bindings[6].value.elements.map { $0.elements.map(\.trimmedDescription) } == [["Ready"], ["Spare"]])
  #expect(bindings[7].assignmentOperator.text == "<-")
  #expect(bindings[7].module?.text == "ConfigDependency")
  #expect(bindings[7].value.literal?.text == "BudgetDefinition")

  let firstKeyword = config.directives[0].keyword
  let prefix = #"\* Configuration λ"# + "\r\n"
  #expect(firstKeyword.trimmedRange.lowerBound.utf8Offset == prefix.utf8.count)
  #expect(firstKeyword.leadingTrivia == Array(prefix.utf8))
  #expect(config.endOfFileToken.tokenKind == .endOfFile)
  #expect(config.endOfFileToken.leadingTrivia == Array(("\r\n" + #"\* final comment"# + "\r\n").utf8))
  #expect(config.endOfFileToken.positionAfterSkippingLeadingTrivia.utf8Offset == bytes.count)
  #expect(config.tokens().flatMap { $0.leadingTrivia + $0.spelling } == bytes)
  #expect(config.syntaxTextBytes == bytes)
}

@Test func configGroupedDirectivesPreserveUnambiguousListAndValueShapes() throws {
  let source = #"""
    INIT Initialize
    NEXT Advance
    CONSTANTS
      Bounds = {{1, 2}, {}}
      Note = "literal (* *) \\*"
      Enabled = FALSE
      DependencyBudget = [ConfigDependency] 3
    INVARIANTS TypeOK ConfigOK
    PROPERTIES MaintainsType
    CONSTRAINTS StayBounded
    ACTION_CONSTRAINTS AllowedStep
    VIEW ShowState
    """# + "\n"
  let config = TLCParser.Parser.parse(source: source)
  #expect(config.diagnostics.isEmpty)
  #expect(config.directives.map(\.keyword.text) == [
    "INIT", "NEXT", "CONSTANTS", "INVARIANTS", "PROPERTIES", "CONSTRAINTS", "ACTION_CONSTRAINTS", "VIEW",
  ])
  try #require(config.directives.count == 8)
  let bindings = config.directives[2].bindings
  try #require(bindings.map(\.name.text) == ["Bounds", "Note", "Enabled", "DependencyBudget"])
  #expect(bindings[0].value.elements.map { $0.elements.map(\.trimmedDescription) } == [["1", "2"], []])
  #expect(bindings[1].value.literal?.text == #""literal (* *) \\*""#)
  #expect(bindings[2].value.valueKind == .boolean)
  #expect(bindings[3].assignmentOperator.text == "=")
  #expect(bindings[3].module?.text == "ConfigDependency")
  #expect(config.directives[3].values.map(\.trimmedDescription) == ["TypeOK", "ConfigOK"])
  #expect(config.directives[4].values.map(\.trimmedDescription) == ["MaintainsType"])
  #expect(config.syntaxTextBytes == Array(source.utf8))
}

@Test func configConstructionCanBeReadAsTheSameTypedConfiguration() throws {
  let initialize = try DirectiveSyntax(.initial, values: [ConfigValueSyntax(identifier: "Initialize")])
  let advance = try DirectiveSyntax(.next, values: [ConfigValueSyntax(identifier: "Advance")])
  let tuning = try ConstantBindingSyntax(name: IdentifierSyntax(validating: "Tuning"), value: ConfigValueSyntax(integer: -2))
  let flags = try ConstantBindingSyntax(
    name: IdentifierSyntax(validating: "Flags"),
    value: ConfigValueSyntax(elements: [ConfigValueSyntax(identifier: "Ready"), ConfigValueSyntax(identifier: "Spare")])
  )
  let constants = try DirectiveSyntax(.constants, bindings: [tuning, flags])
  let invariants = try DirectiveSyntax(.invariants, values: [
    ConfigValueSyntax(identifier: "TypeOK"), ConfigValueSyntax(identifier: "ConfigOK"),
  ])
  let configuration = ConfigurationSyntax(directives: [initialize, advance, constants, invariants])
  let reparsed = TLCParser.Parser.parse(source: configuration.syntaxTextBytes)
  #expect(reparsed.diagnostics.isEmpty)
  #expect(reparsed.syntaxTextBytes == configuration.syntaxTextBytes)
  try #require(reparsed.directives.map(\.keyword.text) == ["INIT", "NEXT", "CONSTANTS", "INVARIANTS"])
  let bindings = reparsed.directives[2].bindings
  try #require(bindings.map(\.name.text) == ["Tuning", "Flags"])
  #expect(bindings[0].value.valueKind == .integer)
  #expect(bindings[0].value.minusToken?.text == "-")
  #expect(bindings[0].value.trimmedDescription == "-2")
  #expect(bindings[1].value.elements.map(\.trimmedDescription) == ["Ready", "Spare"])
  #expect(reparsed.directives[3].values.map(\.trimmedDescription) == ["TypeOK", "ConfigOK"])
}

@Test func configNestedValueEditKeepsTriviaAndInvalidatesEarlierOccurrences() throws {
  let prefix = "CONSTANT Seeds = {Hot, (* λ *) "
  let suffix = "}\nINVARIANT TypeOK\n" + #"\* keep"# + "\n"
  let source = prefix + "Cold" + suffix
  let config = TLCParser.Parser.parse(source: source)
  #expect(config.diagnostics.isEmpty)
  let set = try #require(config.directives.first?.bindings.first?.value)
  let cold = try #require(set.elements.last)
  let replacement = try ConfigValueSyntax(identifier: "Warm")
  let edited = try config.replacing(cold.id, with: replacement)
  #expect(edited.syntaxTextBytes == Array((prefix + "Warm" + suffix).utf8))
  #expect(edited.node(at: cold.id) == nil)
  #expect(throws: SyntaxError.staleOccurrence) { try edited.replacing(cold.id, with: replacement) }
  #expect(throws: SyntaxError.wouldDiscardComments) { try config.replacing(set.id, with: replacement) }
  let discarded = try config.replacing(set.id, with: replacement, discardingInternalComments: true)
  #expect(discarded.description == "CONSTANT Seeds = Warm\nINVARIANT TypeOK\n" + #"\* keep"# + "\n")

  let reparsed = TLCParser.Parser.parse(source: edited.syntaxTextBytes)
  #expect(reparsed.diagnostics.isEmpty)
  let warm = try #require(reparsed.directives.first?.bindings.first?.value.elements.last?.literal)
  #expect(warm.text == "Warm")
  #expect(warm.leadingTrivia == Array(" (* λ *) ".utf8))
  #expect(warm.trimmedRange.lowerBound.utf8Offset == prefix.utf8.count)
  #expect(reparsed.endOfFileToken.leadingTrivia == config.endOfFileToken.leadingTrivia)
}

@Test func configMalformedSetRecoversAtTheNextDirective() {
  let prefix = "CONSTANT Limits = {1,"
  let source = prefix + "\nINVARIANT TypeOK\nCHECK_DEADLOCK FALSE\n"
  let config = TLCParser.Parser.parse(source: source)
  #expect(config.directives.map(\.keyword.text) == ["CONSTANT", "INVARIANT", "CHECK_DEADLOCK"])
  #expect(config.diagnostics.map(\.code) == ["tlc.expectedValue", "tlc.missingRightBrace"])
  #expect(config.diagnostics.allSatisfy { $0.range.lowerBound == prefix.utf8.count })
  #expect(config.syntaxTextBytes == Array(source.utf8))
}
