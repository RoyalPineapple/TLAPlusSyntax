import Foundation

struct Row: Decodable {
  struct Audit: Decodable {
    let typedDocument: Bool
    let moduleNames: [String]
  }

  let record: String
  let path: String?
  let audit: Audit?
}

func fail(_ message: String) -> Never {
  FileHandle.standardError.write(Data((message + "\n").utf8))
  exit(1)
}

guard CommandLine.arguments.count == 3, ["record", "check"].contains(CommandLine.arguments[1]) else {
  fail("Expected check-documents.swift record|check report.jsonl")
}
let directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let expectedPaths = try String(contentsOf: directory.appendingPathComponent("Examples.tsv"), encoding: .utf8)
  .split(separator: "\n").map { String($0.split(separator: "\t", maxSplits: 1)[1]) }
let baseline = directory.appendingPathComponent("Documents.tsv")
let previous = try String(contentsOf: baseline, encoding: .utf8).split(separator: "\n").map(String.init)
let input = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]))
let decoder = JSONDecoder()
var seen = Set<String>()
var typed = Set<String>()
for line in input.split(separator: 10) {
  let row = try decoder.decode(Row.self, from: Data(line))
  if row.record == "documentSummary" { continue }
  guard row.record == "documentFile", let path = row.path, let audit = row.audit,
    seen.insert(path).inserted else { fail("Missing, unreadable or duplicate document record.") }
  if audit.typedDocument {
    guard !audit.moduleNames.isEmpty else { fail("Missing module in \(path)") }
    typed.insert(([path] + audit.moduleNames).joined(separator: "\t"))
  }
}
guard seen == Set(expectedPaths) else { fail("Document inventory differs from Examples.tsv.") }
let losses = Set(previous).subtracting(typed)
guard losses.isEmpty else { fail("Lost typed documents or changed top-level modules\n" + losses.sorted().joined(separator: "\n")) }
if CommandLine.arguments[1] == "record" {
  try (typed.sorted().joined(separator: "\n") + "\n").write(to: baseline, atomically: true, encoding: .utf8)
}
print("Typed documents \(typed.count) of \(seen.count). All protected module names and their order matched.")
