import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test(arguments: [
  ("Nat", " == x"),
  ("(* domain λ *) M!Nat", " (* separator π\r\n continued *) == x"),
  ("Nat", " ==\r\n" + #"    /\ TRUE"# + "\r\n" + #"    /\ FALSE"#),
])
func diagnosticsInsertFunctionBracketBeforeTheDefiningOperator(_ domain: String, _ body: String) throws {
  let prefix = "---- MODULE FunctionBracketFixIt ----\r\n" + #"F[x \in "# + domain
  let suffix = body + "\r\nFollowing == TRUE\r\n====\r\n\\* tail λ\r\n"
  let source = Array((prefix + suffix).utf8)
  let file = Parser.parse(source: source)
  let reports = ParseDiagnosticsGenerator.diagnostics(for: file)
  #expect(reports.map(\.diagnostic) == file.diagnostics)
  #expect(reports.map(\.diagnostic.code) == ["missingRightBracket"])
  let report = try #require(reports.first)
  let anchor = prefix.utf8.count
  #expect(report.diagnostic.range == anchor..<anchor)
  try #require(report.fixIts.count == 1)
  #expect(report.fixIts.first?.message == "Insert ']'.")
  let edits = report.fixIts.flatMap(\.edits)
  #expect(edits.count == 1)
  let edit = try #require(edits.first)
  let insertion = AbsolutePosition(utf8Offset: anchor)
  #expect(edit == SourceEdit(range: insertion..<insertion, replacement: "]"))

  let function = try #require(file.module?.functionDeclarations.first)
  var repaired = source
  repaired.replaceSubrange(edit.range.lowerBound.utf8Offset..<edit.range.upperBound.utf8Offset, with: edit.replacementBytes)
  #expect(repaired == Array((prefix + "]" + suffix).utf8))
  let reparsed = Parser.parse(source: repaired)
  let module = try reparsed.requireSingleCompleteModule()
  let reread = try #require(module.functionDeclarations.first)
  #expect(reread.domain.syntaxTextBytes == function.domain.syntaxTextBytes)
  #expect(reread.body.syntaxTextBytes == function.body.syntaxTextBytes)
  #expect(reread.body.expressionKind == function.body.expressionKind)
  #expect(module.operatorDeclarations.map(\.name.text) == ["Following"])
  #expect(module.syntaxTextBytes == repaired)
  #expect(ParseDiagnosticsGenerator.diagnostics(for: reparsed).isEmpty)
}

@Test func declarationFragmentBracketFixKeepsItsEOFTrivia() throws {
  let prefix = #"F[x \in Nat"#
  let suffix = " == x \\* retained λ\r\n"
  let parsed = Parser.parseDeclaration(source: prefix + suffix)
  let reports = ParseDiagnosticsGenerator.diagnostics(for: parsed)
  let edit = try #require(reports.first?.fixIts.first?.edits.first)
  #expect(edit.range.lowerBound.utf8Offset == prefix.utf8.count)
  var repaired = parsed.syntaxTextBytes
  repaired.insert(contentsOf: edit.replacementBytes, at: edit.range.lowerBound.utf8Offset)
  let reread = Parser.parseDeclaration(source: repaired)
  _ = try reread.requireCompleteSyntax()
  #expect(reread.syntaxTextBytes == Array((prefix + "]" + suffix).utf8))
  #expect(reread.endOfFileToken.leadingTrivia == Array(" \\* retained λ\r\n".utf8))
}

@Test func functionBracketFixIsWithheldForMissingDomainOrSameLineTrailingSyntax() {
  let bodies = [
    #"F[x \in"# + "\r\nFollowing == TRUE",
    #"F[x \in Nat == x Following == TRUE"#,
    #"Value == LET F[x \in Nat == x IN F[1]"#,
  ]
  for body in bodies {
    let source = "---- MODULE AmbiguousFunctionBracket ----\r\n" + body + "\r\n====\r\n"
    let file = Parser.parse(source: source)
    let reports = ParseDiagnosticsGenerator.diagnostics(for: file)
    #expect(reports.contains { $0.diagnostic.code == "missingRightBracket" })
    #expect(reports.allSatisfy { $0.fixIts.isEmpty })
    #expect(file.syntaxTextBytes == Array(source.utf8))
  }
}

@Test func functionBracketFixDoesNotShiftTheFirstBulletOfAnInlineBody() throws {
  let head = #"F[x \in Nat == "#
  let body = head + #"/\ TRUE"# + "\r\n" + String(repeating: " ", count: head.utf8.count) + #"/\ FALSE"#
  let source = "---- MODULE InlineFunctionBody ----\r\n" + body + "\r\nFollowing == TRUE\r\n====\r\n"
  let file = Parser.parse(source: source)
  let function = try #require(file.module?.functionDeclarations.first)
  let originalBody = try #require(function.body.as(JunctionListExprSyntax.self))
  #expect(originalBody.bullets.count == 2)
  let reports = ParseDiagnosticsGenerator.diagnostics(for: file)
  #expect(reports.map(\.diagnostic.code) == ["missingRightBracket"])
  #expect(reports.allSatisfy { $0.fixIts.isEmpty })
  #expect(file.syntaxTextBytes == Array(source.utf8))
}
