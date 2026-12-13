import Dispatch
import Foundation
import TLCParser
import TLCSyntax
import TLAPlusSyntax

private struct BenchmarkError: Error, CustomStringConvertible {
  let description: String
}

private enum Workload {
  case deep(depth: Int)
  case wide(width: Int)

  var name: String {
    switch self {
    case .deep: "nestedSets"
    case .wide: "wideSet"
    }
  }

  var size: Int {
    switch self {
    case .deep(let depth): depth
    case .wide(let width): width
    }
  }

  var expectedCounts: Counts {
    switch self {
    case .deep(let depth): Counts(sets: depth, integers: 1, setDepth: depth)
    case .wide(let width): Counts(sets: 1, integers: width, setDepth: 1)
    }
  }

  func expectedBytes() -> [UInt8] {
    let value: String
    switch self {
    case .deep(let depth):
      value = String(repeating: "{", count: depth) + "0" + String(repeating: "}", count: depth)
    case .wide(let width):
      value = "{" + (0..<width).map { String($0) }.joined(separator: ", ") + "}"
    }
    return Array("CONSTANT Values = \(value)\nINVARIANT Safe\n".utf8)
  }

  func build() throws -> ConfigurationSyntax {
    let value: ConfigValueSyntax
    switch self {
    case .deep(let depth):
      var nested = ConfigValueSyntax(integer: 0)
      for _ in 0..<depth { nested = ConfigValueSyntax(elements: [nested]) }
      value = nested
    case .wide(let width):
      value = ConfigValueSyntax(elements: (0..<width).map { ConfigValueSyntax(integer: $0) })
    }
    let binding = try ConstantBindingSyntax(name: ConfigNameSyntax(validating: "Values"), value: value)
    return try ConfigurationSyntax(directives: [
      DirectiveSyntax(.constant, bindings: [binding]),
      DirectiveSyntax(.invariant, values: [ConfigValueSyntax(identifier: "Safe")]),
    ])
  }
}

private struct Counts: Equatable {
  var sets = 0
  var integers = 0
  var setDepth = 0

  static func count(_ root: ConfigValueSyntax) throws -> Self {
    var counts = Counts()
    var pending = [(root, 0)]
    while let (value, depth) = pending.popLast() {
      switch value.valueKind {
      case .set:
        counts.sets += 1
        counts.setDepth = max(counts.setDepth, depth + 1)
        pending.append(contentsOf: value.elements.reversed().map { ($0, depth + 1) })
      case .integer:
        guard value.literal?.text == String(counts.integers) else {
          throw BenchmarkError(description: "Incorrect integer or element order")
        }
        counts.integers += 1
      default:
        throw BenchmarkError(description: "Expected a set or integer value")
      }
    }
    return counts
  }
}

@inline(never)
private func measure<Value>(_ operation: () throws -> Value) rethrows -> (Value, UInt64) {
  let start = DispatchTime.now().uptimeNanoseconds
  let value = try operation()
  return (value, DispatchTime.now().uptimeNanoseconds - start)
}

@main
struct ConfigurationBenchmarks {
  static func main() {
    do {
      let args = CommandLine.arguments.dropFirst()
      guard args.count <= 1, let samples = Int(args.first ?? "3"), samples > 0 else {
        throw BenchmarkError(description: "Usage: ConfigurationBenchmarks [positive-sample-count]")
      }
      try checkParserDepthRecovery()
      try checkOverrideGrammar()
      FileHandle.standardError.write(Data("CFG controls passed: depth 129 and 1024 recovery, set override rejection\n".utf8))
      print("workload,size,sample,construction_ns,printing_ns,parse_ns,traversal_ns,sets,integers,set_depth,bytes")
      for workload in [Workload.deep(depth: 128), .wide(width: 1_000), .wide(width: 10_000)] {
        let expected = workload.expectedBytes()
        for sample in 0...samples {
          try run(workload, expected: expected, sample: sample)
        }
      }
    } catch {
      FileHandle.standardError.write(Data("ConfigurationBenchmarks: \(error)\n".utf8))
      exit(EXIT_FAILURE)
    }
  }

  private static func run(_ workload: Workload, expected: [UInt8], sample: Int) throws {
    let (built, construction) = try measure { try workload.build() }
    let (printed, printing) = measure { built.syntaxTextBytes }
    let (parsed, parse) = measure { TLCParser.Parser.parse(source: printed) }
    guard printed == expected, parsed.syntaxTextBytes == expected, parsed.diagnostics.isEmpty else {
      throw BenchmarkError(description: "\(workload.name)/\(workload.size) changed bytes or did not reparse cleanly")
    }

    let value = try checkedMainValue(parsed)
    let (counts, traversal) = try measure { try Counts.count(value) }
    guard counts == workload.expectedCounts else {
      throw BenchmarkError(description: "\(workload.name)/\(workload.size) reparsed with unexpected counts: \(counts)")
    }
    if sample != 0 {
      let columns = [
        workload.name, String(workload.size), String(sample), String(construction), String(printing), String(parse),
        String(traversal), String(counts.sets), String(counts.integers), String(counts.setDepth), String(printed.count),
      ]
      print(columns.joined(separator: ","))
    }
  }

  private static func checkParserDepthRecovery() throws {
    for depth in [129, 1_024] {
      let workload = Workload.deep(depth: depth)
      let built = try workload.build()
      let value = try checkedMainValue(built)
      let bytes = built.syntaxTextBytes
      guard try Counts.count(value) == workload.expectedCounts, bytes == workload.expectedBytes() else {
        throw BenchmarkError(description: "Typed construction did not retain all \(depth) set levels")
      }
      let parsed = TLCParser.Parser.parse(source: bytes)
      _ = try checkedMainValue(parsed)
      guard parsed.syntaxTextBytes == bytes, parsed.diagnostics.map(\.code) == ["tlc.maximumSetDepth"],
        parsed.tokens(viewMode: .all).contains(where: { $0.presence == .missing })
      else { throw BenchmarkError(description: "Unexpected parser recovery at depth \(depth)") }
    }
  }

  private static func checkOverrideGrammar() throws {
    let source = Array("CONSTANT Values <- {1, 2}\r\nINVARIANT Safe\r\n".utf8)
    let parsed = TLCParser.Parser.parse(source: source)
    let value = try checkedMainValue(parsed, operation: .substitution)
    guard parsed.syntaxTextBytes == source, parsed.diagnostics.map(\.code) == ["tlc.expectedOverrideTarget"],
      value.literal?.presence == .missing
    else { throw BenchmarkError(description: "Expected local recovery of a set used as an override target") }

    let set = ConfigValueSyntax(elements: [.init(integer: 1), .init(integer: 2)])
    do {
      _ = try ConstantBindingSyntax(name: ConfigNameSyntax(validating: "Values"), operation: .substitution, value: set)
      throw BenchmarkError(description: "Typed construction accepted a set as an override target")
    } catch ConfigurationSyntaxError.invalidSubstitution {
      return
    }
  }

  private static func checkedMainValue(
    _ configuration: ConfigurationSyntax, operation: ConstantBindingSyntax.Operation = .equals
  ) throws -> ConfigValueSyntax {
    let directives = configuration.directives
    guard directives.map(\.directiveKind) == [.constant, .invariant],
      let constant = directives.first, constant.bindings.count == 1, let binding = constant.bindings.first,
      binding.name.text == "Values", binding.operation == operation,
      directives.last?.values.map(\.trimmedDescription) == ["Safe"]
    else { throw BenchmarkError(description: "Missing expected constant binding or following invariant directive") }
    return binding.value
  }
}
