import Foundation

@main
struct DocumentCorpus {
  static func main() {
    do {
      switch Array(CommandLine.arguments.dropFirst()) {
      case ["--self-check"]:
        try checkControls()
      case ["--help"], ["-h"]:
        print("Usage: DocumentCorpus corpus-directory | --self-check")
      case let arguments where arguments.count == 1 && !arguments[0].hasPrefix("-"):
        try report(corpus: URL(fileURLWithPath: arguments[0], isDirectory: true))
      default:
        throw ProbeError("Usage: DocumentCorpus corpus-directory | --self-check")
      }
    } catch {
      FileHandle.standardError.write(Data("DocumentCorpus: \(error)\n".utf8))
      exit(EXIT_FAILURE)
    }
  }

  private static func report(corpus: URL) throws {
    let files = try corpusFiles(corpus.standardizedFileURL.resolvingSymlinksInPath())
    guard !files.isEmpty else { throw ProbeError("The corpus directory contains no .tla files.") }
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    var summary = DocumentSummary()
    for (path, url) in files {
      var record = DocumentRecord(path: path)
      do {
        let bytes = try Data(contentsOf: url)
        record.audit = auditDocument(Array(bytes))
      } catch {
        record.readFailed = true
      }
      summary.add(record)
      try write(record, using: encoder)
    }
    try write(summary, using: encoder)
    guard summary.readFailures == 0, summary.integrityFailures == 0 else {
      throw ProbeError("\(summary.readFailures) read errors and \(summary.integrityFailures) integrity failures.")
    }
  }

  private static func write(_ value: some Encodable, using encoder: JSONEncoder) throws {
    var bytes = try encoder.encode(value)
    bytes.append(10)
    try FileHandle.standardOutput.write(contentsOf: bytes)
  }
}

private func corpusFiles(_ root: URL) throws -> [(String, URL)] {
  let keys: [URLResourceKey] = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey]
  var pending = [("", root)]
  var result: [(String, URL)] = []
  while let (prefix, directory) = pending.popLast() {
    for entry in try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: keys) {
      let filename = entry.lastPathComponent
      let path = prefix.isEmpty ? filename : prefix + "/" + filename
      let flags = try entry.resourceValues(forKeys: Set(keys))
      if flags.isSymbolicLink == true { continue }
      if flags.isDirectory == true, filename != ".git" {
        pending.append((path, entry))
      } else if flags.isRegularFile == true, entry.pathExtension == "tla" {
        result.append((path, entry))
      }
    }
  }
  return result.sorted { $0.0.utf8.lexicographicallyPrecedes($1.0.utf8) }
}

struct ProbeError: Error, CustomStringConvertible {
  let description: String

  init(_ description: String) { self.description = description }
}

private struct DocumentRecord: Encodable {
  let record = "documentFile"
  let path: String
  var readFailed = false
  var audit: DocumentAudit?
}

private struct DocumentSummary: Encodable {
  let record = "documentSummary"
  var files = 0
  var readFailures = 0
  var integrityFailures = 0
  var noDiagnostics = 0
  var typedDocuments = 0
  var multipleModules = 0
  var withExtramodularText = 0
  var typedMultipleModules = 0
  var typedWithExtramodularText = 0
  var byteEquality = 0
  var tokenByteEquality = 0
  var tokenPositions = 0
  var traversal = 0
  var topLevelLayout = 0
  var firstDiagnosticCounts: [String: Int] = [:]

  mutating func add(_ row: DocumentRecord) {
    files += 1
    guard let audit = row.audit else {
      readFailures += 1
      return
    }
    if !audit.integrity { integrityFailures += 1 }
    if audit.diagnostics.isEmpty { noDiagnostics += 1 }
    if let first = audit.diagnostics.first { firstDiagnosticCounts[first.code, default: 0] += 1 }
    if audit.typedDocument { typedDocuments += 1 }
    if audit.moduleNames.count > 1 { multipleModules += 1 }
    if audit.extramodularCount > 0 { withExtramodularText += 1 }
    if audit.typedDocument, audit.moduleNames.count > 1 { typedMultipleModules += 1 }
    if audit.typedDocument, audit.extramodularCount > 0 { typedWithExtramodularText += 1 }
    if audit.byteEquality { byteEquality += 1 }
    if audit.tokenByteEquality { tokenByteEquality += 1 }
    if audit.tokenPositions { tokenPositions += 1 }
    if audit.traversal { traversal += 1 }
    if audit.topLevelLayout { topLevelLayout += 1 }
  }
}
