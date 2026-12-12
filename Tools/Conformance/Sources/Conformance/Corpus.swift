import Foundation

struct Sample {
  let name: String
  let input: Data
  let expectedTree: String?
  let expectsSyntaxError: Bool
  let nativeDiagnostics: [String]
}

/// Read the pinned corpus format directly. Strip its framing blank lines and keep the case bytes.
func readCorpus(_ directory: URL) throws -> [Sample] {
  try ["modules", "except", "jlist"].flatMap { family in
    let path = directory.appendingPathComponent(family + ".txt")
    let contents = try String(contentsOf: path, encoding: .utf8)
    var lines = ArraySlice(contents.components(separatedBy: "\n"))
    var samples: [Sample] = []
    while let line = lines.popFirst() {
      if line.isEmpty { continue }
      guard isMarker(line, "="), let name = lines.popFirst() else {
        throw ConformanceError("Invalid case header in \(path.path)")
      }
      let expectsError = lines.first == ":error"
      if expectsError { _ = lines.popFirst() }
      guard let close = lines.popFirst(), isMarker(close, "="),
        let separator = lines.firstIndex(where: { isMarker($0, "-") })
      else {
        throw ConformanceError("Missing corpus delimiter for \(name)")
      }
      var source = lines[..<separator]
      if source.first == "" { source = source.dropFirst() }
      if source.last == "" { source = source.dropLast() }
      lines = lines[lines.index(after: separator)...]
      let end = lines.firstIndex(where: { isMarker($0, "=") }) ?? lines.endIndex
      let expected = lines[..<end].joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
      guard expectsError || !expected.isEmpty else {
        throw ConformanceError("Missing expected tree for \(name)")
      }
      lines = lines[end...]
      let nativeDiagnostics: [String]
      if expectsError {
        switch (family, name) {
        case ("modules", "Blank File Parse Error"):
          nativeDiagnostics = ["missingModule"]
        case ("modules", "Missing Module Terminator"):
          nativeDiagnostics = ["missingModuleEnd"]
        case ("modules", "Terminating Open Parentheses"):
          nativeDiagnostics = ["missingExpression", "missingRightParen"]
        case ("jlist", "Invalid parentheses use in jlist"):
          nativeDiagnostics = ["invalidJunctionIndentation"]
        default:
          throw ConformanceError("Missing expected native diagnostic for \(name)")
        }
      } else {
        nativeDiagnostics = []
      }
      let input = source.isEmpty ? Data() : Data((source.joined(separator: "\n") + "\n").utf8)
      samples.append(
        Sample(
          name: "\(family).txt · \(name)",
          input: input,
          expectedTree: expectsError ? nil : expected,
          expectsSyntaxError: expectsError,
          nativeDiagnostics: nativeDiagnostics
        )
      )
    }
    return samples
  }
}

private func isMarker(_ line: String, _ character: Character) -> Bool {
  line.hasSuffix("|||") && line.count >= 9 && line.dropLast(3).allSatisfy { $0 == character }
}
