import PlusCalParser
import PlusCalSyntax
import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func plusCalProjectsStandaloneBracesBelowTheSourceLabel() throws {
  let lines = [
    "---- MODULE CBlocks ----",
    "(* --algorithm CBlocks {",
    "  { (* before label λ *)",
    "    Entry: { { skip; }; skip };",
    "    { skip; }",
    "  }",
    "} *)",
    "====",
  ]
  let source = Array(lines.joined(separator: "\r\n").utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let statements = try #require(algorithm.statements)
  #expect(statements.map(\.kind) == [.plusCalLabeledStmt, .plusCalBlockStmt])
  let label = try #require(statements.first?.as(LabeledStmtSyntax.self))
  let group = try #require(label.statement.as(BlockStmtSyntax.self))
  let inner = try #require(group.statements.first?.as(BlockStmtSyntax.self))
  let last = try #require(statements.last?.as(BlockStmtSyntax.self))
  #expect(label.label.text == "Entry")
  #expect(label.labelToken.leadingTrivia == Array(" (* before label λ *)\r\n    ".utf8))
  #expect(group.parent?.id == label.id)
  #expect(group.statements.map(\.kind) == [.plusCalBlockStmt, .plusCalSkipStmt])
  #expect(group.trailingSemicolon?.parent?.id == group.id)
  #expect(inner.trailingSemicolon?.parent?.id == inner.id)
  #expect(last.trailingSemicolon == nil)
  let braceRange = group.leftBrace.trimmedRange
  #expect(source[braceRange.lowerBound.utf8Offset..<braceRange.upperBound.utf8Offset].elementsEqual("{".utf8))
  #expect(file.syntaxTextBytes == source)

  let visitor = BracedStatementVisitor()
  visitor.walk(algorithm)
  #expect(visitor.entered == [group.id, inner.id, last.id])
  #expect(visitor.exited == [inner.id, group.id, last.id])
}

private final class BracedStatementVisitor: PlusCalSyntaxVisitor {
  var entered: [SyntaxIdentifier] = []
  var exited: [SyntaxIdentifier] = []

  override func visit(_ node: BlockStmtSyntax) -> SyntaxVisitorContinueKind {
    entered.append(node.id)
    return .visitChildren
  }

  override func visitPost(_ node: BlockStmtSyntax) { exited.append(node.id) }
}

@Test func plusCalDistinguishesAdjacentBlocksFromARequiredStatementSeparator() throws {
  let good = Array("(* --algorithm CBlocks { { { skip; } { skip; }; skip; } } *)".utf8)
  let algorithm = try PlusCalParser.Parser.parse(source: good).requireSingleCompleteAlgorithm()
  #expect(algorithm.statements?.map(\.kind) == [.plusCalBlockStmt, .plusCalBlockStmt, .plusCalSkipStmt])
  #expect(algorithm.statements?.first?.trailingSemicolon == nil)

  let bad = Array("(* --algorithm CNoSeparator { { { skip; } skip; } } *)".utf8)
  let malformed = PlusCalParser.Parser.parse(source: bad)
  let diagnostic = try #require(malformed.diagnostics.first)
  #expect(diagnostic.code == "plusCal.missingStatementSeparator")
  #expect(bad[diagnostic.range].elementsEqual("skip".utf8))
  #expect(malformed.syntaxTextBytes == bad)
}

@Test func plusCalRetainsBracesInConstructionAndChecksTheDialect() throws {
  let inner = try BlockStmtSyntax(statements: [.skip(SkipStmtSyntax(trailingSemicolon: false))])
  let outer = try BlockStmtSyntax(statements: [.block(inner), .skip(SkipStmtSyntax())], trailingSemicolon: true)
  #expect(outer.trimmedDescription == "{ { skip }; skip; };")
  #expect(outer.trailingSemicolon?.parent?.id == outer.id)
  let name = try IdentifierSyntax(validating: "ConstructedBlocks")
  let composed = try AlgorithmSyntax(name: name, statements: [.block(outer)])
  let parsed = try PlusCalParser.Parser.parse(source: composed.syntaxTextBytes).requireSingleCompleteAlgorithm()
  #expect(parsed.syntaxTextBytes == composed.syntaxTextBytes)
  #expect(parsed.statements?.first?.as(BlockStmtSyntax.self)?.statements.first?.as(BlockStmtSyntax.self) != nil)
  #expect(throws: SyntaxError.emptyList) { try BlockStmtSyntax(statements: []) }
  #expect(throws: PlusCalSyntaxError.inconsistentStatementDialect) {
    try AlgorithmSyntax(name: name, statements: [.block(outer)], dialect: .p)
  }
  let pLoop = try WhileStmtSyntax(
    condition: .boolean(true), statements: [.skip(SkipStmtSyntax())], dialect: .p, trailingSemicolon: false
  )
  #expect(throws: PlusCalSyntaxError.inconsistentStatementDialect) {
    try BlockStmtSyntax(statements: [.whileLoop(pLoop)])
  }
}

@Test func plusCalRecognizesSetExpressionsInPButRejectsStandaloneBraces() throws {
  let good = Array("(* --algorithm PSet variable x = {}; begin x := {1}; end algorithm; *)".utf8)
  let algorithm = try PlusCalParser.Parser.parse(source: good).requireSingleCompleteAlgorithm()
  #expect(algorithm.statements?.first?.as(AssignmentStmtSyntax.self)?.value.expressionKind == .setEnumeration)
  #expect(algorithm.syntaxTextBytes == good)

  let bad = Array("(* --algorithm PBareBlock begin { skip; }; end algorithm; *)".utf8)
  let malformed = PlusCalParser.Parser.parse(source: bad)
  #expect(malformed.dialect == .p)
  #expect(malformed.algorithm == nil)
  #expect(malformed.syntaxTextBytes == bad)
  #expect(throws: ParseDiagnostic.self) { try malformed.requireSingleCompleteAlgorithm() }
}

@Test func plusCalRecoversMissingGroupAndEnclosingBracesAtThePhysicalCommentEnd() throws {
  let prefix = "---- MODULE Missing ----\r\n(* --algorithm Missing { { { skip;\r\n"
  let suffix = "*)\r\nAfter == TRUE\r\n===="
  let source = Array((prefix + suffix).utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  let algorithm = try #require(file.algorithm)
  let group = try #require(algorithm.statements?.first?.as(BlockStmtSyntax.self))
  let missing = algorithm.tokens(viewMode: .all).filter { $0.presence == .missing }
  #expect(missing.map(\.text) == ["}", "}", "}"])
  #expect(group.rightBrace.id == missing.first?.id)
  #expect(group.statements.first?.kind == .plusCalSkipStmt)
  #expect(file.diagnostics.map(\.code) == Array(repeating: "plusCal.missingRightBrace", count: 3))
  #expect(file.diagnostics.map(\.range) == Array(repeating: prefix.utf8.count..<prefix.utf8.count, count: 3))
  #expect(file.algorithmRange?.upperBound == prefix.utf8.count + 2)
  #expect(file.syntaxTextBytes == source)
  #expect(throws: ParseDiagnostic.self) { try file.requireSingleCompleteAlgorithm() }
}

@Test func plusCalKeepsAnUnfinishedEmptyBlockButRejectsAClosedEmptyBlock() throws {
  let open = Array("(* --algorithm Incomplete { { { *)".utf8)
  let incomplete = PlusCalParser.Parser.parse(source: open)
  let block = try #require(incomplete.algorithm?.statements?.first?.as(BlockStmtSyntax.self))
  #expect(block.statements.isEmpty)
  #expect(block.rightBrace.presence == .missing)
  #expect(incomplete.syntaxTextBytes == open)

  let closed = Array("(* --algorithm Empty { { {} } } *)".utf8)
  let empty = PlusCalParser.Parser.parse(source: closed)
  #expect(empty.diagnostics.first?.code == "plusCal.unsupportedStatement")
  #expect(empty.algorithm == nil)
  #expect(empty.syntaxTextBytes == closed)
}

@Test(arguments: [127, 128])
func plusCalBoundsNestedStatementGroups(_ depth: Int) throws {
  let nested = String(repeating: "{ ", count: depth) + "skip;" + String(repeating: " }", count: depth)
  let source = Array("(* --algorithm Deep { { \(nested) } } *)".utf8)
  let file = PlusCalParser.Parser.parse(source: source)
  #expect(file.syntaxTextBytes == source)
  if depth == 128 {
    #expect(file.diagnostics.first?.code == "plusCal.maximumStatementNestingLevel")
  } else {
    let algorithm = try file.requireSingleCompleteAlgorithm()
    var statement = algorithm.statements?.first
    for _ in 0..<depth {
      let block = try #require(statement?.as(BlockStmtSyntax.self))
      statement = block.statements.first
    }
    #expect(statement?.kind == .plusCalSkipStmt)
  }
}

@Test func plusCalRecognizesAGroupBehindTheLabelOfABareConditionalArm() throws {
  let bytes = Array("(* --algorithm CIfGroup { { Outer: if (TRUE) Entry: { { skip; } } else skip; } } *)".utf8)
  let algorithm = try PlusCalParser.Parser.parse(source: bytes).requireSingleCompleteAlgorithm()
  let outer = try #require(algorithm.statements?.first?.as(LabeledStmtSyntax.self))
  let branch = try #require(outer.statement.as(IfStmtSyntax.self))
  let entry = try #require(branch.thenStatements.first?.as(LabeledStmtSyntax.self))
  let group = try #require(entry.statement.as(BlockStmtSyntax.self))
  #expect(outer.label.text == "Outer")
  #expect(entry.label.text == "Entry")
  #expect(group.statements.first?.kind == .plusCalBlockStmt)
  #expect(branch.elseStatements?.first?.kind == .plusCalSkipStmt)
  #expect(algorithm.syntaxTextBytes == bytes)
}

@Test(arguments: ["{ { skip; } }", "begin skip; end algorithm;"])
func plusCalLeavesSameLineTLAAfterThePhysicalCommentCloser(_ body: String) throws {
  let prelude = "---- MODULE Host ----\r\n"
  let comment = "(* --algorithm Host " + body + " *)"
  let bytes = Array((prelude + comment + " After == TRUE\r\n====\r\n").utf8)
  let file = PlusCalParser.Parser.parse(source: bytes)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let module = try TLAPlusParser.Parser.parse(source: bytes).requireSingleCompleteModule()
  #expect(file.algorithmRange == prelude.utf8.count..<(prelude.utf8.count + comment.utf8.count))
  #expect(algorithm.syntaxTextBytes == Array(comment.utf8))
  #expect(module.operatorDeclarations.map(\.name.text) == ["After"])
  #expect(file.syntaxTextBytes == bytes)
}
