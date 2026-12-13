import TLAPlusSyntax

struct DocumentBenchmarkFailure: Error, CustomStringConvertible {
  let description: String
}

/// The clean tree must already have been checked against the expected source.
func verifyPositionedDocument(
  _ tree: SourceFileSyntax, against clean: SourceFileSyntax, source: [UInt8], context: String
) throws {
  guard tree.syntaxTextBytes == source else {
    throw DocumentBenchmarkFailure(description: "\(context) changed the expected source bytes")
  }
  guard tree.diagnostics == clean.diagnostics else {
    throw DocumentBenchmarkFailure(description: "\(context) diagnostics differ from the clean parse")
  }

  var pending = [(Syntax(tree), Syntax(clean))]
  while let (actual, expected) = pending.popLast() {
    let actualToken = TokenSyntax(actual)
    let expectedToken = TokenSyntax(expected)
    guard actual.kind == expected.kind, actual.range == expected.range, actual.trimmedRange == expected.trimmedRange,
      actualToken?.presence == expectedToken?.presence, actualToken?.spelling == expectedToken?.spelling,
      actualToken?.leadingTrivia == expectedToken?.leadingTrivia
    else {
      let offset = expected.position.utf8Offset
      throw DocumentBenchmarkFailure(description: "\(context) layout or token mismatch near UTF-8 byte \(offset)")
    }
    let actualChildren = actual.children(viewMode: .all)
    let expectedChildren = expected.children(viewMode: .all)
    guard actualChildren.count == expectedChildren.count else {
      let offset = expected.position.utf8Offset
      throw DocumentBenchmarkFailure(description: "\(context) child count differs near UTF-8 byte \(offset)")
    }
    pending.append(contentsOf: zip(actualChildren.reversed(), expectedChildren.reversed()))
  }
}
