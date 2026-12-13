import RetainedHeapSupport
#if os(macOS)
import Foundation
import TLAPlusParser
import TLAPlusSyntax
#endif

enum RetainedHeapBenchmarks {
  static func run(arguments: ArraySlice<String>) throws {
    try RetainedHeapMeasurement.requireAvailable()
    #if os(macOS)
    guard arguments.count <= 2, let samples = Int(arguments.first ?? "5"), samples > 0 else {
      throw DocumentBenchmarkFailure(description: "Usage: DocumentBenchmarks --retained-memory [samples] [generated-file]")
    }
    var inputs = [Input.generated(definitionsPerModule: 250), Input.generated(definitionsPerModule: 2_500)]
    if let path = arguments.dropFirst().first {
      inputs.append(Input(label: "file", bytes: Array(try Data(contentsOf: URL(fileURLWithPath: path))), expected: nil))
    }
    print("input,sample,source_bytes,modules,declarations,\(RetainedHeapMeasurement.Readings.csvHeader)")
    for input in inputs {
      let shape = try verify(input)
      for sample in 0...samples {
        let readings = try withExtendedLifetime(input.bytes) {
          try RetainedHeapMeasurement.measure(building: { Parser.parseDocument(source: input.bytes) }) { document in
            guard document.diagnostics.isEmpty, document.totalLength.utf8Length == input.bytes.count else {
              throw DocumentBenchmarkFailure(description: "\(input.label): parse result changed during measurement")
            }
          }
        }
        if sample == 0 { continue }
        let columns = [
          input.label, String(sample), String(input.bytes.count), String(shape.modules), String(shape.declarations),
          readings.csv,
        ]
        print(columns.joined(separator: ","))
      }
    }
    #endif
  }

  #if os(macOS)
  private struct Shape: Equatable {
    var modules = 0
    var declarations = 0
  }

  private struct Input {
    let label: String
    let bytes: [UInt8]
    let expected: Shape?

    static func generated(definitionsPerModule: Int) -> Self {
      let moduleCount = 4
      let total = moduleCount * definitionsPerModule
      let definitions = (0..<definitionsPerModule).map { "Value\($0) == \($0)" }.joined(separator: "\r\n")
      let source = (0..<moduleCount).map { "---- MODULE M\($0) ----\r\n\(definitions)\r\n====" }.joined(separator: "\r\n\r\n")
      return Self(label: "generated-\(total)", bytes: Array(source.utf8),
        expected: Shape(modules: moduleCount, declarations: total))
    }
  }

  @inline(never)
  private static func verify(_ input: Input) throws -> Shape {
    try autoreleasepool {
      let document = Parser.parseDocument(source: input.bytes)
      var pending = document.modules
      guard document.diagnostics.isEmpty, !pending.isEmpty, document.syntaxTextBytes == input.bytes,
        pending.count == document.topLevelItems.filter({ $0.kind == .module }).count
      else { throw DocumentBenchmarkFailure(description: "\(input.label): expected a complete byte-exact document") }
      var shape = Shape()
      while let module = pending.popLast() {
        shape.modules += 1
        shape.declarations += module.declarations.count
        pending.append(contentsOf: module.nestedModules)
      }
      if let expected = input.expected, shape != expected {
        throw DocumentBenchmarkFailure(description: "\(input.label): module or declaration count differs from the fixture")
      }
      return shape
    }
  }

  #endif
}
