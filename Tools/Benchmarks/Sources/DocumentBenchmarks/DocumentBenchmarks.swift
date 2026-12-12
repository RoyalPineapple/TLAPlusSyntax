import Dispatch
import TLAPlusParser
import TLAPlusSyntax

/// Compare the same one-byte insertion in documents with a fixed number of definitions.
@main
struct DocumentBenchmarks {
  static func main() throws {
    let arguments = CommandLine.arguments.dropFirst()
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
      precondition(modules.count == count && previous.tree.diagnostics.isEmpty)
      let target = modules[count / 2].operatorDeclarations[0].body.endPosition
      let edit = SourceEdit(range: target..<target, replacement: "0")
      var source = Array(original.utf8)
      source.insert(contentsOf: edit.replacementBytes, at: target.utf8Offset)
      for sample in 0...5 {
        var reused = 0
        let transition = IncrementalParseTransition(previousIncrementalParseResult: previous, edits: ConcurrentEdits(edit)) {
          _ in reused += 1
        }
        let full = { Parser.parseDocument(source: source) }
        let incremental = { Parser.parseDocumentIncrementally(source: source, parseTransition: transition).tree }
        let (first, elapsed1) = measure(sample.isMultiple(of: 2) ? full : incremental)
        let (second, elapsed2) = measure(sample.isMultiple(of: 2) ? incremental : full)
        precondition(first.diagnostics.isEmpty && second.diagnostics.isEmpty && reused == count - 1)
        precondition(first.syntaxTextBytes == source && second.syntaxTextBytes == source)
        if sample != 0 {
          let times = sample.isMultiple(of: 2) ? (elapsed1, elapsed2) : (elapsed2, elapsed1)
          print("\(count),10000,\(reused),\(sample),\(times.0),\(times.1)")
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
