import Foundation

// Run after ExamplesCorpus. Keep the baseline independent of the parser under test.
struct Record: Decodable {
  struct Probe: Decodable {
    let status: String
    let reason, missingModule: String?
  }
  let path: String
  let noDiagnostics, strictTypedModule, byteEquality, tokenByteEquality, tokenPositions, traversal, formatRoundTrip: Bool
  let sourceFormatRoundTrip, formatStable: Bool
  let edit, sany: Probe
}

struct Report: Decodable {
  struct Blocker: Decodable { let count: Int; let family, firstPath: String }
  let files: Int
  let formatRoundTrip, sourceFormatRoundTrip, formatStable: Int
  struct Detail: Decodable { let count: Int; let family, detail, firstPath: String }
  let rankedFailureFamilies: [Blocker]
  let rankedFailureDetails: [Detail]
}

enum Level: Int, Comparable, CaseIterable {
  case recovered, typed, edited, accepted
  static func < (lhs: Level, rhs: Level) -> Bool { lhs.rawValue < rhs.rawValue }
}

func fail(_ message: String) -> Never {
  FileHandle.standardError.write(Data((message + "\n").utf8))
  exit(1)
}

let args = CommandLine.arguments
guard args.count == 3, ["check", "record"].contains(args[1]) else {
  fail("Usage: swift Tools/ExamplesCorpus/check.swift check|record report.jsonl")
}
let baseline = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Examples.tsv")
var lines = try String(contentsOfFile: args[2], encoding: .utf8).split(separator: "\n")
let decoder = JSONDecoder()
guard let last = lines.popLast() else { fail("Empty report") }
let report = try decoder.decode(Report.self, from: Data(last.utf8))
guard lines.count == report.files, report.files > 0 else { fail("Incomplete report") }
var results: [String: Level] = [:]
var rejected = 0
var reasons = [String: Int]()
var imports = [String: Int]()
for line in lines {
  let row = try decoder.decode(Record.self, from: Data(line.utf8))
  guard results[row.path] == nil else { fail("Duplicate input " + row.path) }
  guard row.byteEquality, row.tokenByteEquality, row.tokenPositions, row.traversal,
    row.noDiagnostics == row.strictTypedModule
  else { fail("Tree fidelity failure in " + row.path) }
  guard row.formatRoundTrip == row.strictTypedModule else { fail("Construction changed syntax in " + row.path) }
  guard row.sourceFormatRoundTrip == row.strictTypedModule else { fail("Formatting changed syntax or comments in " + row.path) }
  guard row.formatStable == row.strictTypedModule else { fail("Second format changed bytes in " + row.path) }
  switch (row.strictTypedModule, row.edit.status, row.sany.status) {
  case (false, "notAttempted", "notAttempted"): results[row.path] = .recovered
  case (true, "noCandidate", "notAttempted"): results[row.path] = .typed
  case (true, "verified", "baselineRejected"):
    results[row.path] = .edited
    rejected += 1
    reasons[row.sany.reason ?? "unclassified", default: 0] += 1
    if let name = row.sany.missingModule { imports[name, default: 0] += 1 }
  case (true, "verified", "accepted"): results[row.path] = .accepted
  default: fail("\(row.path) failed edit or reference validation (\(row.edit.status), \(row.sany.status))")
  }
}
let typed = results.values.filter { $0 >= .typed }.count
let edits = results.values.filter { $0 >= .edited }.count
guard report.formatRoundTrip == typed, report.sourceFormatRoundTrip == typed, report.formatStable == typed else {
  fail("Formatting counts do not match the typed modules")
}
guard report.rankedFailureFamilies.reduce(0, { $0 + $1.count }) == results.count - typed else {
  fail("Failure groups do not account for every rejected module")
}
print("## TLA+ Examples\n")
print("Checked \(results.count) files. All reproduced the original bytes and passed traversal.\n")
print("Preserved structure after construction \(report.formatRoundTrip) · Preserved source structure and comments \(report.sourceFormatRoundTrip) · Stable second format \(report.formatStable)\n")
print("Strict typed reads \(typed) · Verified edits \(edits) · SANY accepted pairs \(edits - rejected) · SANY rejected originals \(rejected)\n")
if rejected > 0 {
  print("### SANY rejections before editing\n")
  for reason in reasons.keys.sorted() { print("- \(reason)  \(reasons[reason]!)") }
  if !imports.isEmpty {
    print("\n| First unresolved import | Files |\n|---|---:|")
    for (name, count) in imports.sorted(by: { (-$0.value, $0.key) < (-$1.value, $1.key) }) {
      print("| \(name) | \(count) |")
    }
  }
  print()
}
print("| First blocker | Files | Example |\n|---|---:|---|")
for blocker in report.rankedFailureFamilies {
  print("| \(blocker.family) | \(blocker.count) | \(blocker.firstPath) |")
}
let detailCounts = Dictionary(grouping: report.rankedFailureDetails, by: \.family)
  .mapValues { $0.reduce(0) { $0 + $1.count } }
guard detailCounts.count == report.rankedFailureFamilies.count,
  report.rankedFailureFamilies.allSatisfy({ detailCounts[$0.family] == $0.count })
else { fail("Failure details do not match the family totals") }

print("\n| First blocker | Observed form | Files | Example |\n|---|---|---:|---|")
for item in report.rankedFailureDetails {
  let form = item.detail.replacingOccurrences(of: "|", with: "\\|")
  print("| \(item.family) | `\(form)` | \(item.count) | \(item.firstPath) |")
}
var expected: [String: Level] = [:]
if args[1] == "check" || FileManager.default.fileExists(atPath: baseline.path) {
  for line in try String(contentsOf: baseline, encoding: .utf8).split(separator: "\n") {
    let fields = line.split(separator: "\t")
    guard fields.count == 2, let level = Level.allCases.first(where: { String(describing: $0) == fields[0] }),
      expected.updateValue(level, forKey: String(fields[1])) == nil else { fail("Invalid baseline row " + line) }
  }
  guard !expected.isEmpty else { fail("Empty baseline") }
}
var regressions = [String]()
for path in expected.keys.sorted() {
  guard let actual = results[path] else { regressions.append("Missing " + path); continue }
  let previous = expected[path]!
  if actual < previous { regressions.append("\(path) fell from \(previous) to \(actual)") }
  if actual > previous { print("\n- Improved \(path) from \(previous) to \(actual)") }
}
if !regressions.isEmpty { fail(regressions.joined(separator: "\n")) }
if args[1] == "record" {
  let output = results.keys.sorted().map { "\(results[$0]!)\t\($0)\n" }.joined()
  try output.write(to: baseline, atomically: true, encoding: .utf8)
} else if expected.count != results.count {
  fail("Review the changed file inventory before refreshing the baseline")
}
