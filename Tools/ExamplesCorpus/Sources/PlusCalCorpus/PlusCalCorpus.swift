import Foundation
import PlusCalParser
import PlusCalSyntax

@main
struct PlusCalCorpus {
  private static let usage = "Usage: PlusCalCorpus corpus-directory [Examples.tsv [complete-paths.txt]]"

  static func main() {
    do {
      let arguments = Array(CommandLine.arguments.dropFirst())
      if arguments == ["--help"] || arguments == ["-h"] {
        print(usage)
        return
      }
      guard (1...3).contains(arguments.count) else { throw ProbeError(usage) }
      let root = URL(fileURLWithPath: arguments[0], isDirectory: true)
      let inventory = URL(fileURLWithPath: arguments.count >= 2 ? arguments[1] : "Tools/ExamplesCorpus/Examples.tsv")
      let baseline = arguments.count == 3 ? URL(fileURLWithPath: arguments[2]) : nil
      try report(root: root, inventory: inventory, baseline: baseline)
    } catch {
      FileHandle.standardError.write(Data("PlusCalCorpus: \(error)\n".utf8))
      exit(EXIT_FAILURE)
    }
  }

  private static func report(root: URL, inventory: URL, baseline: URL?) throws {
    let paths = try readInventory(inventory)
    let listedPaths = try readPlusCalManifestPaths(at: root)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    var detectedPaths = Set<String>()
    var typed = 0
    var complete = Set<String>()
    var byteEquality = 0
    var detectedDiagnosticCounts: [String: Int] = [:]

    for path in paths {
      let record: FileRecord
      do {
        let source = Array(try Data(contentsOf: root.appendingPathComponent(path)))
        let file = PlusCalParser.Parser.parse(source: source)
        let dialect: String?
        switch file.dialect {
        case .c: dialect = "c"
        case .p: dialect = "p"
        case nil: dialect = nil
        }
        record = FileRecord(
          path: path, manifestPlusCal: listedPaths.contains(path), byteCount: source.count,
          byteEquality: file.syntaxTextBytes == source, detected: file.algorithmRange != nil,
          typedAlgorithm: file.algorithm != nil, completeAlgorithm: (try? file.requireSingleCompleteAlgorithm()) != nil,
          algorithmRange: file.algorithmRange.map(ByteSpan.init), dialect: dialect,
          diagnostics: file.diagnostics.map {
            Diagnostic(code: $0.code, message: $0.message, range: ByteSpan($0.range))
          }
        )
      } catch {
        throw ProbeError("\(path): \(error)")
      }
      if record.detected {
        detectedPaths.insert(path)
        for diagnostic in record.diagnostics { detectedDiagnosticCounts[diagnostic.code, default: 0] += 1 }
      }
      if record.typedAlgorithm { typed += 1 }
      if record.completeAlgorithm { complete.insert(path) }
      if record.byteEquality { byteEquality += 1 }
      try write(record, using: encoder)
    }

    try write(Summary(
      files: paths.count, manifestPlusCal: listedPaths.count, detected: detectedPaths.count,
      typedAlgorithms: typed, completeAlgorithms: complete.count, byteEquality: byteEquality,
      manifestOnly: listedPaths.subtracting(detectedPaths).sorted(),
      detectedOnly: detectedPaths.subtracting(listedPaths).sorted(), detectedDiagnosticCounts: detectedDiagnosticCounts
    ), using: encoder)
    guard byteEquality == paths.count else { throw ProbeError("\(paths.count - byteEquality) file byte mismatches.") }
    guard listedPaths == detectedPaths else {
      throw ProbeError("Detected PlusCal markers differ from the manifest. See the summary for paths.")
    }
    if let baseline {
      let expected = try String(contentsOf: baseline, encoding: .utf8).split(whereSeparator: \.isNewline).map(String.init)
      guard !expected.isEmpty, Set(expected).count == expected.count else {
        throw ProbeError("Expected distinct complete algorithm paths.")
      }
      let lost = Set(expected).subtracting(complete)
      guard lost.isEmpty else { throw ProbeError("Lost complete algorithms in \(lost.sorted())") }
    }
  }
}

private struct ProbeError: Error, CustomStringConvertible {
  let description: String
  init(_ description: String) { self.description = description }
}

private struct ByteSpan: Encodable {
  let start: Int
  let end: Int
  init(_ range: Range<Int>) {
    start = range.lowerBound
    end = range.upperBound
  }
}

private struct Diagnostic: Encodable {
  let code: String
  let message: String
  let range: ByteSpan
}

private struct FileRecord: Encodable {
  let record = "plusCalFile"
  let path: String
  let manifestPlusCal: Bool
  let byteCount: Int
  let byteEquality: Bool
  let detected: Bool
  let typedAlgorithm: Bool
  let completeAlgorithm: Bool
  let algorithmRange: ByteSpan?
  let dialect: String?
  let diagnostics: [Diagnostic]
}

private struct Summary: Encodable {
  let record = "plusCalSummary"
  let files: Int
  let manifestPlusCal: Int
  let detected: Int
  let typedAlgorithms: Int
  let completeAlgorithms: Int
  let byteEquality: Int
  let manifestOnly: [String]
  let detectedOnly: [String]
  let detectedDiagnosticCounts: [String: Int]
}

private struct Manifest: Decodable {
  struct Module: Decodable {
    let path: String
    let features: [String]
  }

  let modules: [Module]
}

private func readInventory(_ url: URL) throws -> [String] {
  let contents = try String(contentsOf: url, encoding: .utf8)
  let paths = try contents.split(whereSeparator: \.isNewline).map { line in
    let fields = line.split(separator: "\t", maxSplits: 1)
    guard fields.count == 2, fields[1].hasSuffix(".tla") else { throw ProbeError("Invalid inventory row \(line)") }
    return String(fields[1])
  }
  guard !paths.isEmpty, Set(paths).count == paths.count else { throw ProbeError("Empty inventory or repeated paths.") }
  return paths.sorted()
}

private func readPlusCalManifestPaths(at root: URL) throws -> Set<String> {
  let specifications = root.appendingPathComponent("specifications", isDirectory: true)
  let files = FileManager.default
  let projects = try files.contentsOfDirectory(at: specifications, includingPropertiesForKeys: nil)
  let decoder = JSONDecoder()
  var paths = Set<String>()
  for project in projects {
    let manifest = project.appendingPathComponent("manifest.json")
    guard files.fileExists(atPath: manifest.path) else { continue }
    do {
      let value = try decoder.decode(Manifest.self, from: Data(contentsOf: manifest))
      for module in value.modules where module.features.contains("pluscal") { paths.insert(module.path) }
    } catch {
      throw ProbeError("\(manifest.path): \(error)")
    }
  }
  guard !paths.isEmpty else { throw ProbeError("No PlusCal paths found in the Examples manifests.") }
  return paths
}

private func write(_ value: some Encodable, using encoder: JSONEncoder) throws {
  var line = try encoder.encode(value)
  line.append(10)
  try FileHandle.standardOutput.write(contentsOf: line)
}
