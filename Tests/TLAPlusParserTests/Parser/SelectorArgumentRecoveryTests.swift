import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func insertsTheOneMissingSelectorCloserBeforeANestedQed() throws {
  let depth = 96
  let head = "---- MODULE DeepSelectorProof ----\r\nTHEOREM T == TRUE\r\n<1>root. TRUE\r\n  <2>inner. "
  let prefix = head + String(repeating: "P!02!(", count: depth) + "7" + String(repeating: ")", count: depth - 1)
  let suffix = " (* retain λ *)\r\n  <2>. QED BY <2>inner\r\n<1>. QED BY <1>root\r\nTail == 42\r\n====\r\n"
  let bytes = Array((prefix + suffix).utf8)
  let parsed = Parser.parse(source: bytes)
  let module = try #require(parsed.module)
  let root = try #require(module.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  let child = try #require(root.steps.first?.proof?.as(StructuredProofSyntax.self))
  #expect(root.steps.map(\.isQed) == [false, true])
  #expect(child.steps.map(\.isQed) == [false, true])
  #expect(child.steps.last?.proof?.as(TerminalProofSyntax.self)?.useBody?.facts.map(\.trimmedDescription) == ["<2>inner"])
  #expect(module.operatorDeclarations.map(\.name.text) == ["Tail"])
  #expect(parsed.syntaxTextBytes == bytes)

  var expression = try #require(child.steps.first?.statement)
  for index in 0..<depth {
    let selector = try #require(expression.as(SubexpressionApplicationExprSyntax.self))
    #expect(selector.base.as(SubexpressionIndexExprSyntax.self)?.index.text == "02")
    #expect(selector.rightParen.presence == (index == 0 ? .missing : .present))
    try #require(selector.arguments.count == 1)
    expression = selector.arguments[0]
  }
  #expect(expression.trimmedDescription == "7")

  let reports = ParseDiagnosticsGenerator.diagnostics(for: parsed)
  #expect(reports.map(\.diagnostic.code) == ["missingRightParen"])
  let edit = try #require(reports.first?.fixIts.first?.edits.first)
  let position = AbsolutePosition(utf8Offset: prefix.utf8.count)
  #expect(edit == SourceEdit(range: position..<position, replacement: ")"))
  var repaired = bytes
  repaired.insert(contentsOf: edit.replacementBytes, at: position.utf8Offset)
  #expect(repaired == Array((prefix + ")" + suffix).utf8))
  let reread = Parser.parse(source: repaired)
  let repairedModule = try reread.requireSingleCompleteModule()
  let repairedProof = try #require(repairedModule.theoremDeclarations.first?.proof?.as(StructuredProofSyntax.self))
  #expect(repairedProof.steps.last?.proof?.as(TerminalProofSyntax.self)?.useBody?.facts.map(\.trimmedDescription) == ["<1>root"])
  #expect(repairedModule.operatorDeclarations.map(\.name.text) == ["Tail"])
  #expect(reread.syntaxTextBytes == repaired)
}

@Test func withholdsSelectorFixItsForCoincidentMissingClosers() {
  let prefix = "P!2!(Q!3!(7"
  let source = prefix + " (* retain λ *)\r\n"
  let parsed = Parser.parseExpression(source: source)
  let anchor = prefix.utf8.count
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
  #expect(parsed.diagnostics.map(\.code) == ["missingRightParen", "missingRightParen"])
  #expect(parsed.diagnostics.map(\.range) == [anchor..<anchor, anchor..<anchor])
  #expect(ParseDiagnosticsGenerator.diagnostics(for: parsed).flatMap(\.fixIts).isEmpty)
}

@Test(arguments: ["", " "])
func guardsSelectorRepairsAgainstCompactOperatorTokens(_ gap: String) throws {
  let source = "P!(" + gap + "+"
  let parsed = Parser.parseExpression(source: source)
  #expect(parsed.diagnostics.map(\.code) == ["missingRightParen"])
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
  let fixes = ParseDiagnosticsGenerator.diagnostics(for: parsed).flatMap(\.fixIts)
  if gap.isEmpty {
    // Inserting ')' here would relex the original '(' and '+' as '(+)'.
    #expect(fixes.isEmpty)
  } else {
    let edit = try #require(fixes.first?.edits.first)
    let position = AbsolutePosition(utf8Offset: source.utf8.count)
    #expect(edit == SourceEdit(range: position..<position, replacement: ")"))
    let reread = Parser.parseExpression(source: parsed.syntaxTextBytes + edit.replacementBytes)
    let selector = try #require(try reread.requireCompleteSyntax().as(SubexpressionApplicationExprSyntax.self))
    #expect(selector.arguments.first?.as(OperatorReferenceExprSyntax.self)?.trimmedDescription == "+")
  }
}

@Test func boundsSelectorArgumentNestingAndKeepsTheEntireSource() {
  let depth = 136
  let prefix = "---- MODULE SelectorLimit ----\r\nValue == "
  let opening = "P!02!("
  let source = prefix + String(repeating: opening, count: depth) + "7" + String(repeating: ")", count: depth)
    + " (* retain λ *)\r\nTail == TRUE\r\n====\r\n"
  let bytes = Array(source.utf8)
  let parsed = Parser.parse(source: bytes)
  #expect(throws: ParseDiagnostic.self) { try parsed.requireSingleCompleteModule() }
  #expect(parsed.diagnostics.map(\.code) == ["maximumNestingLevel"])
  let rejectedBang = prefix.utf8.count + opening.utf8.count * 128 + "P!02".utf8.count
  #expect(parsed.diagnostics.first?.range == rejectedBang..<(rejectedBang + 1))
  #expect(parsed.tokens().flatMap { $0.leadingTrivia + $0.spelling } == bytes)
  #expect(parsed.syntaxTextBytes == bytes)
}
