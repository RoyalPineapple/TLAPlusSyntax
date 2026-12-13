import TLAPlusParser
import TLAPlusSyntax
import Testing

private struct ByteMutation {
  let original: [UInt8]
  let replacement: [UInt8]

  init(_ original: [UInt8], _ replacement: [UInt8]) {
    self.original = original
    self.replacement = replacement
  }

  init(_ original: String, _ replacement: String) {
    self.init(Array(original.utf8), Array(replacement.utf8))
  }

  func sourceEdit(in bytes: [UInt8]) throws -> SourceEdit {
    let matches = bytes.indices.filter { bytes[$0...].starts(with: original) }
    let spelling = String(decoding: original, as: UTF8.self)
    try #require(matches.count == 1, "Expected one byte anchor for \(spelling.debugDescription)")
    let start = AbsolutePosition(utf8Offset: matches[0])
    return SourceEdit(range: start..<start.advanced(by: original.count), replacement: replacement)
  }
}

private struct IncrementalSequence {
  private var result: IncrementalParseResult
  private let reuseDeclarations: Bool
  private(set) var reused: [Syntax] = []

  var tree: SourceFileSyntax { result.tree }

  init(_ source: String, reuseDeclarations: Bool) {
    self.reuseDeclarations = reuseDeclarations
    result = Parser.parseDocumentIncrementally(source: source)
    #expect(tree.diagnostics.isEmpty)
  }

  @discardableResult
  mutating func apply(_ mutations: ByteMutation...) throws -> SourceFileSyntax {
    let previous = result.tree
    var bytes = previous.syntaxTextBytes
    let edits = try mutations.map { try $0.sourceEdit(in: bytes) }.sorted { $0.range.lowerBound < $1.range.lowerBound }
    var callbacks: [Syntax] = []
    let transition = IncrementalParseTransition(
      previousIncrementalParseResult: result, edits: try ConcurrentEdits(concurrent: edits),
      reuseUnchangedDeclarations: reuseDeclarations
    ) { callbacks.append($0) }
    for edit in edits.reversed() {
      let range = edit.range.lowerBound.utf8Offset..<edit.range.upperBound.utf8Offset
      bytes.replaceSubrange(range, with: edit.replacementBytes)
    }

    result = Parser.parseDocumentIncrementally(source: bytes, parseTransition: transition)
    reused = callbacks
    compareWithFullParse(result, bytes: bytes)
    #expect(tree.tokens().flatMap { $0.leadingTrivia + $0.spelling } == bytes)
    #expect(tree.diagnostics.allSatisfy { $0.range.lowerBound >= 0 && $0.range.upperBound <= bytes.count })
    for node in reused {
      #expect(previous.node(at: node.id) != nil)
      #expect(tree.node(at: node.id) == nil)
    }
    if !previous.diagnostics.isEmpty { #expect(reused.isEmpty) }
    return tree
  }
}

@Test(arguments: [false, true])
func incrementalCompactSymbolAndRealMutationsChainThroughRecovery(_ reuseDeclarations: Bool) throws {
  let first = "---- MODULE Edited ----\r\nCompose == a\\o(dot(v))\r\nApply == F(x) - y\r\nReal == 1..2\r\n"
  let tail = "Repair == (42)\r\n\\* Keep λ\r\nKeep(z) == z + 1\r\n====\r\n---- MODULE Stable ----\r\nVal == TRUE\r\n====\r\n"
  var sequence = IncrementalSequence(first + tail, reuseDeclarations: reuseDeclarations)
  let stable = try #require(sequence.tree.modules.last)
  let keep = try #require(sequence.tree.modules.first?.operatorDeclarations.last)

  let compact = try sequence.apply(.init(#"a\o(dot(v))"#, #"a\odot(v)"#), .init("Real == 1..2", "Real == 001.030"))
  let declarations = try #require(compact.modules.first?.operatorDeclarations)
  #expect(declarations.map(\.body.expressionKind) == [
    .infix(.odot), .infix(.subtract), .realLiteral, .parentheses, .infix(.add),
  ])
  #expect(sequence.reused.contains { $0.id == stable.id })
  #expect(sequence.reused.contains { $0.id == keep.id } == reuseDeclarations)

  let merged = try sequence.apply(.init("F(x) - y", "F(+) - y"))
  #expect(merged.modules.first?.operatorDeclarations.first(where: { $0.name.text == "Apply" })?.body.expressionKind == .infix(.oplus))
  let broken = try sequence.apply(.init("Repair == (42)", "Repair == (42"))
  #expect(broken.diagnostics.map(\.code) == ["missingRightParen"])
  #expect(broken.tokens(viewMode: .all).filter { $0.presence == .missing }.map(\.text) == [")"])

  let repaired = try sequence.apply(.init("Repair == (42\r\n", "Repair == (42)\r\n"), .init("F(+) - y", "F(x) - y"))
  #expect(repaired.diagnostics.isEmpty)
  let spaced = try sequence.apply(.init("001.030", "12 (* λ *) . 34"))
  #expect(spaced.modules.first?.operatorDeclarations.first(where: { $0.name.text == "Real" })?.body.trimmedDescription
    == "12 (* λ *) . 34")
  #expect(sequence.reused.contains { $0.as(ModuleSyntax.self)?.name.text == "Stable" })
}

@Test(arguments: [false, true])
func incrementalEmbeddedPlusCalCommentMutationsRecheckSiblingVisibility(_ reuseDeclarations: Bool) throws {
  let prelude = "intro λ\r\n---- MODULE Host ----\r\n(* --algorithm Example { { skip; } }\r\n ***\r\n"
  let comment = " (* nested λ\r\n---- MODULE Hidden ----\r\n====\r\n *)\r\n*)\r\n"
  let suffix = "HostValue == TRUE\r\n====\r\n---- MODULE Sibling ----\r\nSiblingValue == 1\r\n====\r\n"
  var sequence = IncrementalSequence(prelude + comment + suffix, reuseDeclarations: reuseDeclarations)
  #expect(sequence.tree.modules.map(\.name.text) == ["Host", "Sibling"])

  let inside = try sequence.apply(.init("{ skip; }", "{ print 1; skip; }"))
  let leading = inside.modules.first?.operatorDeclarations.first?.nameToken.leadingTrivia
  #expect(leading?.starts(with: "\r\n(* --algorithm Example { { print 1; skip; } }".utf8) == true)
  #expect(sequence.reused.contains { $0.as(ModuleSyntax.self)?.name.text == "Sibling" })

  let unterminated = try sequence.apply(.init("\r\n*)\r\nHostValue", "\r\n* \r\nHostValue"))
  #expect(unterminated.modules.map(\.name.text) == ["Host"])
  #expect(unterminated.diagnostics.contains { $0.code == "lexer.unterminatedBlockComment" })
  let restored = try sequence.apply(.init("\r\n* \r\nHostValue", "\r\n*)\r\nHostValue"))
  #expect(restored.modules.map(\.name.text) == ["Host", "Sibling"])
  #expect(restored.diagnostics.isEmpty)

  let joined = try sequence.apply(.init("====\r\n---- MODULE Sibling", "====---- MODULE Sibling"))
  #expect(joined.modules.map(\.name.text) == ["Host"])
  let separated = try sequence.apply(.init("====---- MODULE Sibling", "====\r---- MODULE Sibling"))
  #expect(separated.modules.map(\.name.text) == ["Host", "Sibling"])
  #expect(separated.diagnostics.isEmpty)
}

@Test(arguments: [false, true])
func incrementalInvalidUTF8AndCRLFMutationsMatchFullDiagnostics(_ reuseDeclarations: Bool) throws {
  let source = "---- MODULE Bytes ----\r\nValue == \"λ\"\r\nKeep == TRUE\r\n====\r\n---- MODULE Following ----\r\nOther == 1\r\n====\r\n"
  var sequence = IncrementalSequence(source, reuseDeclarations: reuseDeclarations)
  let invalid = try sequence.apply(.init(Array("λ".utf8), [0xFF]))
  let token = try #require(invalid.tokens().first { $0.spelling == [34, 0xFF, 34] })
  let byte = token.positionAfterSkippingLeadingTrivia.utf8Offset + 1
  #expect(invalid.diagnostics.filter { $0.code == "lexer.invalidUTF8" }.map(\.range) == [byte..<(byte + 1)])

  let recovered = try sequence.apply(.init([0xFF], Array("μ".utf8)), .init("Keep == TRUE\r\n", "Keep == TRUE\n"))
  #expect(recovered.diagnostics.isEmpty)
  let unclosed = try sequence.apply(.init("Value == \"μ\"\r\n", "Value == \"μ\r\n"))
  #expect(unclosed.diagnostics.map(\.code) == ["lexer.unterminatedStringLiteral"])
  let healed = try sequence.apply(.init("Value == \"μ\r\n", "Value == \"μ\"\r"))
  #expect(healed.modules.map(\.name.text) == ["Bytes", "Following"])
  #expect(healed.diagnostics.isEmpty)
  let keep = try #require(healed.modules.first?.operatorDeclarations.last)
  #expect(keep.nameToken.leadingTrivia == [13])
}

@Test func incrementalUnicodeInfixHeadConsumesAPreviouslyReusableDeclarationName() throws {
  let prefix = "---- MODULE Ownership ----\r\nGuard == TRUE\r\n"
  let between = "\r\n(* keep λ with this token *)\r\n"
  let source = prefix + "Seed == 0" + between + "ℕ ≜ ⟨ℤ, ℝ⟩\r\nKeep == TRUE\r\n====\r\n"
  var sequence = IncrementalSequence(source, reuseDeclarations: true)
  let original = try #require(sequence.tree.modules.first?.operatorDeclarations)
  try #require(original.map(\.name.text) == ["Guard", "Seed", "ℕ", "Keep"])

  // The byte-identical suffix begins with a name that now belongs to the infix head.
  let joined = try sequence.apply(.init("Seed == 0", "x ×"))
  let module = try #require(joined.modules.first)
  #expect(joined.diagnostics.isEmpty)
  #expect(module.operatorDeclarations.map(\.name.text) == ["Guard", "Keep"])
  #expect(sequence.reused.map(\.id) == [original[3].id])
  let infix = try #require(module.declarations.positionedElements.compactMap { $0.as(InfixOperatorDeclSyntax.self) }.first)
  #expect(infix.operator.text == "×")
  #expect(infix.equalEqual.text == "≜")
  #expect(infix.rightParameter.text == "ℕ")
  #expect(infix.rightParameter.parent?.id == infix.id)
  #expect(infix.rightParameter.leadingTrivia == Array(between.utf8))
  #expect(infix.rightParameter.positionAfterSkippingLeadingTrivia.utf8Offset == (prefix + "x ×" + between).utf8.count)
  #expect(infix.body.expressionKind == .tuple)
  #expect(infix.body.operands.map(\.trimmedDescription) == ["ℤ", "ℝ"])

  let damaged = try sequence.apply(.init("⟩", ""))
  #expect(damaged.diagnostics.map(\.code) == ["missingRightAngle"])
  #expect(damaged.tokens(viewMode: .all).filter { $0.presence == .missing }.map(\.text) == ["⟩"])
  #expect(damaged.modules.first?.operatorDeclarations.map(\.name.text) == ["Guard", "Keep"])
  #expect(sequence.reused.isEmpty)

  let repaired = try sequence.apply(.init("ℝ\r\n", "ℝ⟩\r\n"))
  #expect(repaired.diagnostics.isEmpty)
  #expect(repaired.syntaxTextBytes == joined.syntaxTextBytes)
  let repairedKeep = try #require(repaired.modules.first?.operatorDeclarations.last)

  let split = try sequence.apply(.init("x ×", "Seed == 0"))
  #expect(split.diagnostics.isEmpty)
  #expect(split.syntaxTextBytes == Array(source.utf8))
  let splitDeclarations = try #require(split.modules.first?.operatorDeclarations)
  #expect(splitDeclarations.map(\.name.text) == original.map(\.name.text))
  #expect(splitDeclarations.first(where: { $0.name.text == "ℕ" })?.nameToken.leadingTrivia == Array(between.utf8))
  #expect(sequence.reused.map(\.id) == [repairedKeep.id])
}
