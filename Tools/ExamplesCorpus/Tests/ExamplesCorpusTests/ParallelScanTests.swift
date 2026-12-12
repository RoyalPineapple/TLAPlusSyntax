import Foundation
import Testing

@testable import ExamplesCorpus

@Test func strictScanJobsOptionDefaultsToSerialAndRejectsUnsupportedCounts() throws {
  let base = ["--corpus", "."]
  #expect(try Options(base).jobs == 1)
  for count in 1...3 {
    #expect(try Options(base + ["--jobs", String(count)]).jobs == count)
  }
  for suffix in [
    ["--jobs"], ["--jobs", "0"], ["--jobs", "-2"], ["--jobs", "4"], ["--jobs", "two"],
    ["--jobs", "2", "--jobs", "3"], ["--document-edits", "--jobs", "2"],
  ] {
    #expect(throws: CorpusError.self) { try Options(base + suffix) }
  }
}

@Test func parallelStrictScanPreservesExactReportsAndPropagatesWriteErrors() throws {
  let root = try #require(Bundle.module.resourceURL).appendingPathComponent("Fixtures", isDirectory: true)
  let files = try findCorpusFiles(in: root) + [
    CorpusFile(path: "recovery/Unreadable.tla", url: root.appendingPathComponent("missing-input")),
  ]
  let serial = try report(files, jobs: 1)
  for jobs in [2, 3] {
    #expect(try report(files, jobs: jobs) == serial)
  }
  let records = try recordObjects(serial)
  #expect(records.dropLast().compactMap { $0["path"] as? String } == files.map(\.path))
  #expect(records.last?["readFailures"] as? Int == 1)

  struct OutputError: Error {}
  var writes = 0
  #expect(throws: OutputError.self) {
    try writeStrictScan(files, sany: nil, jobs: 2) { _ in
      writes += 1
      throw OutputError()
    }
  }
  #expect(writes == 1)
}

@Test func parallelSANYChecksUseSeparateCopiesAndPreserveRejectionEvidence() throws {
  let manager = FileManager.default
  let root = manager.temporaryDirectory.appendingPathComponent("ParallelCorpus-\(UUID().uuidString)")
  try manager.createDirectory(at: root, withIntermediateDirectories: false)
  defer { try? manager.removeItem(at: root) }
  let audit = root.appendingPathComponent("audit")
  try manager.createDirectory(at: audit, withIntermediateDirectories: false)

  for owner in ["A", "B"] {
    let directory = root.appendingPathComponent(owner)
    try manager.createDirectory(at: directory, withIntermediateDirectories: false)
    let model = "---- MODULE Model ----\nEXTENDS Sibling\nX == 3 \\* \(owner)\n====\n"
    let sibling = "---- MODULE Sibling ----\nOwner == \"\(owner)\"\n====\n"
    try Data(model.utf8).write(to: directory.appendingPathComponent("Model.tla"))
    try Data(sibling.utf8).write(to: directory.appendingPathComponent("Sibling.tla"))
  }
  let java = root.appendingPathComponent("fake-java")
  let jar = root.appendingPathComponent("fake.jar")
  let fake = #"""
    #!/bin/sh
    set -eu
    scratch=${1#-Djava.io.tmpdir=}
    audit=${0%/*}/audit
    [ "$scratch" != "$1" ]
    [ "$(cd "$scratch/modules" && pwd -P)" = "$(pwd -P)" ]
    [ "$4" = tla2sany.SANY ]
    [ "$5" = "$scratch/modules/Model.tla" ]
    owner=$(sed -n 's/^Owner == "\(.*\)"$/\1/p' Sibling.tla)
    grep -Fq "\* $owner" "$5"
    case "$owner" in A|B) ;; *) exit 18 ;; esac
    if grep -Fq 'X == 3 ' "$5"; then
      phase=original
    else
      grep -Fq 'X == (3) ' "$5"
      phase=edited
    fi
    printf '%s\n' "$scratch" > "$audit/$owner.$phase"
    printf 'Semantic processing of module Model\n'
    if [ "$owner.$phase" = B.edited ]; then
      printf 'Semantic errors:\n'
      exit 17
    fi
    """#
  try Data(fake.utf8).write(to: java)
  try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: java.path)
  try Data().write(to: jar)

  let sany = try SANY(javaPath: java.path, jarPath: jar.path)
  let files = try findCorpusFiles(in: root).filter { $0.url.lastPathComponent == "Model.tla" }
  let serial = try report(files, sany: sany, jobs: 1)
  try manager.removeItem(at: audit)
  try manager.createDirectory(at: audit, withIntermediateDirectories: false)
  let parallel = try report(files, sany: sany, jobs: 2)
  #expect(parallel == serial)
  let reports = try recordObjects(parallel).dropLast().compactMap { $0["sany"] as? [String: Any] }
  #expect(reports.compactMap { $0["status"] as? String } == ["accepted", "editedRejected"])
  #expect(reports.last?["editedExit"] as? Int == 17)
  #expect(reports.last?["reason"] as? String == "semantic")

  func scratch(of owner: String, phase: String) throws -> String {
    try String(contentsOf: audit.appendingPathComponent("\(owner).\(phase)"), encoding: .utf8)
      .trimmingCharacters(in: .newlines)
  }
  let first = try scratch(of: "A", phase: "original")
  let second = try scratch(of: "B", phase: "original")
  #expect(first != second)
  #expect(try scratch(of: "A", phase: "edited") == first)
  #expect(try scratch(of: "B", phase: "edited") == second)
  #expect(!manager.fileExists(atPath: first) && !manager.fileExists(atPath: second))
  for file in files {
    #expect(try String(contentsOf: file.url, encoding: .utf8).contains("X == 3 "))
  }
}

private func report(_ files: [CorpusFile], sany: SANY? = nil, jobs: Int) throws -> Data {
  var output = Data()
  try writeStrictScan(files, sany: sany, jobs: jobs) { output.append($0) }
  return output
}

private func recordObjects(_ output: Data) throws -> [[String: Any]] {
  try output.split(separator: 10).map {
    try #require(JSONSerialization.jsonObject(with: Data($0)) as? [String: Any])
  }
}
