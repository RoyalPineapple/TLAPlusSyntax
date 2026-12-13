import Dispatch
import TLAPlusParser
import TLAPlusSyntax

/// Compare the same one-byte insertion in documents with a fixed number of definitions.
@main
struct DocumentBenchmarks {
  static func main() throws {
    let arguments = CommandLine.arguments.dropFirst()
    if arguments.first == "--retained-memory" {
      try RetainedHeapBenchmarks.run(arguments: arguments.dropFirst())
      return
    }
    if arguments.first == "--declarations" {
      try DeclarationBenchmarks.run(arguments: arguments.dropFirst())
      return
    }
    print("modules,definitions,reused,sample,full_ns,incremental_ns")
    for count in [1, 10, 100] {
      let definitions = (0..<(10_000 / count)).map { "Value\($0) == 1" }.joined(separator: "\n")
      let original = (0..<count).map { "---- MODULE M\($0) ----\n\(definitions)\n====" }.joined(separator: "\n")
      let previous = Parser.parseDocumentIncrementally(source: original)
      let modules = previous.tree.modules
      let targetIndex = count / 2
      let originalBytes = Array(original.utf8)
      guard modules.count == count, previous.tree.diagnostics.isEmpty, previous.tree.syntaxTextBytes == originalBytes,
        let body = modules[targetIndex].operatorDeclarations.first?.body, body.expressionKind == .integer,
        body.trimmedDescription == "1"
      else { throw DocumentBenchmarkFailure(description: "Unexpected edit target in the \(count)-module document") }
      let target = body.endPosition
      let edit = SourceEdit(range: target..<target, replacement: "0")
      var source = originalBytes
      source.insert(contentsOf: edit.replacementBytes, at: target.utf8Offset)
      let expectedReuse = modules.enumerated().compactMap { $0.offset == targetIndex ? nil : $0.element.id }
      for sample in 0...5 {
        var reused: [SyntaxIdentifier] = []
        reused.reserveCapacity(expectedReuse.count)
        let transition = IncrementalParseTransition(previousIncrementalParseResult: previous, edits: ConcurrentEdits(edit)) {
          reused.append($0.id)
        }
        let full = { Parser.parseDocument(source: source) }
        let incremental = { Parser.parseDocumentIncrementally(source: source, parseTransition: transition).tree }
        let fullFirst = sample.isMultiple(of: 2)
        let (first, elapsed1) = measure(fullFirst ? full : incremental)
        let (second, elapsed2) = measure(fullFirst ? incremental : full)
        let (clean, updated) = fullFirst ? (first, second) : (second, first)
        let context = "\(count)-module document sample \(sample)"
        guard clean.diagnostics.isEmpty, clean.syntaxTextBytes == source else {
          throw DocumentBenchmarkFailure(description: "\(context) clean parse did not produce the edited document")
        }
        if sample == 0 {
          let cleanModules = clean.modules
          guard cleanModules.count == count,
            let edited = cleanModules[targetIndex].operatorDeclarations.first?.body,
            edited.expressionKind == .integer, edited.trimmedDescription == "10"
          else { throw DocumentBenchmarkFailure(description: "\(context) clean parse did not contain the expected integer edit") }
        }
        guard reused == expectedReuse else {
          throw DocumentBenchmarkFailure(description: "\(context) reused different occurrences than the unchanged outer modules")
        }
        try verifyPositionedDocument(updated, against: clean, source: source, context: context)
        if sample != 0 {
          let times = fullFirst ? (elapsed1, elapsed2) : (elapsed2, elapsed1)
          print("\(count),10000,\(reused.count),\(sample),\(times.0),\(times.1)")
        }
      }
    }
  }

  private static func measure(_ parse: () -> SourceFileSyntax) -> (SourceFileSyntax, UInt64) {
    let start = DispatchTime.now().uptimeNanoseconds
    let tree = parse()
    return (tree, DispatchTime.now().uptimeNanoseconds - start)
  }
}
