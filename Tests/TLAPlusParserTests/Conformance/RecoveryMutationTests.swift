import TLAPlusParser
import TLAPlusSyntax
import Testing

/// Mutating one byte at every boundary stresses recovery independently of the printer.
@Test func sourceRecoveryAcrossEverySingleByteDeletion() {
  let inputs = [
    #"Next == (count < 3) /\ (count' = count + 1)"#,
    #"Value == LET X == f[a, b] Y == X + 1 IN A!B(Y)"#,
    #"Value == IF enabled THEN <<1, (a + b)>> ELSE <<2, 3>>"#,
    #"A == INSTANCE M WITH x <- count, y <- <<0, count>>"#,
    "Next ==\r\n  /\\ (* π (* n *) *) a\r\n  /\\ b",
  ]
  for input in inputs {
    let source = Array(("---- MODULE Example ----\r\n" + input + "\r\n====\r\n").utf8)
    for index in source.indices {
      var bytes = source
      bytes.remove(at: index)
      let tree = Parser.parse(source: bytes)
      #expect(tree.tokens().flatMap { $0.leadingTrivia + $0.spelling } == bytes)
      #expect(tree.tokens().filter { $0.tokenKind == .endOfFile }.count == 1)
      #expect(tree.diagnostics.allSatisfy { $0.range.lowerBound >= 0 && $0.range.upperBound <= bytes.count })
      if let module = try? tree.requireSingleCompleteModule() {
        #expect(module.syntaxTextBytes == bytes)
        #expect(tree.diagnostics.isEmpty)
      } else {
        #expect(!tree.diagnostics.isEmpty)
      }
    }
  }
}
