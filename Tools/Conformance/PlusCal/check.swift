import Dispatch
import Foundation

private let files = FileManager.default
private let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
  .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
private let jarDigest = "936a262061c914694dfd669a543be24573c45d5aa0ff20a8b96b23d01e050e88"
private let inputName = "CounterPCal.tla"
private let documentedCounter = #"""
  ---- MODULE CounterPCal ----
  EXTENDS Naturals
  (*--algorithm CounterPCal {
    variables count = 0;
    {
      Advance: while (count < 3) {
        count := count + 1;
      };
    }
  } *)
  ====

  """#

private struct Failure: Error, CustomStringConvertible {
  let description: String

  init(_ description: String) {
    self.description = description
  }
}

private struct CommandResult: Encodable {
  let command: [String]
  let exit: Int32
  let timedOut: Bool
}

private struct VisibleState: Hashable, Codable {
  let count: Int
  let pc: String
}

private struct Transition: Hashable, Codable {
  let from: VisibleState
  let to: VisibleState
}

private struct GraphEvidence: Encodable {
  let path: [VisibleState]
  let projectedCount: [Int]
  let terminalStuttering: Transition
}

private struct Inspection: Decodable {
  struct Diagnostic: Decodable {
    let code: String
    let range: [Int]
  }

  let dialect: String?
  let fair: Bool?
  let body: String?
  let algorithmName: String?
  let label: String?
  let translationStatus: String
  let diagnostics: [Diagnostic]
}

private func require(_ condition: Bool, _ description: String) throws {
  if !condition { throw Failure(description) }
}

private func run(_ command: [String], in directory: URL, log: String, timeout: Int = 120) throws -> Data {
  let output = directory.appendingPathComponent(log + ".log")
  try Data().write(to: output)
  let handle = try FileHandle(forWritingTo: output)
  defer { try? handle.close() }
  let child = Process()
  child.executableURL = URL(fileURLWithPath: "/usr/bin/env")
  child.arguments = command
  child.currentDirectoryURL = directory
  child.standardInput = FileHandle.nullDevice
  child.standardOutput = handle
  child.standardError = handle
  let exited = DispatchSemaphore(value: 0)
  child.terminationHandler = { _ in exited.signal() }
  try child.run()
  let timedOut = exited.wait(timeout: .now() + .seconds(timeout)) == .timedOut
  if timedOut { child.terminate() }
  child.waitUntilExit()
  let result = CommandResult(command: command, exit: child.terminationStatus, timedOut: timedOut)
  try JSONEncoder().encode(result).write(to: directory.appendingPathComponent(log + ".json"))
  try require(!timedOut, "\(log) timed out. See \(output.path)")
  try require(result.exit == 0, "\(log) exited \(result.exit). See \(output.path)")
  return try Data(contentsOf: output)
}

private func text(_ data: Data) -> String {
  String(decoding: data, as: UTF8.self)
}

private func hash(_ inputs: [URL], in directory: URL, log: String) throws -> String {
  try text(run(["shasum", "-a", "256"] + inputs.map(\.path), in: directory, log: log))
}

private func checkGraph(_ source: String, loopLabel: String) throws -> GraphEvidence {
  var states: [String: VisibleState] = [:]
  var initial: String?
  var edges: [(from: String, to: String)] = []
  for line in source.split(whereSeparator: \.isNewline) {
    if let match = line.wholeMatch(of: #/(-?\d+) \[label=("(?:\\.|[^"\\])*")(.*?)\];?/#) {
      let state = try JSONDecoder().decode(String.self, from: Data(match.2.utf8))
      guard let countMatch = state.firstMatch(of: #/\bcount\s*=\s*(\d+)\b/#),
        let count = Int(countMatch.1), let pc = state.firstMatch(of: #/\bpc\s*=\s*"([^"]+)"/#)
      else { throw Failure("TLC state is missing count or pc: \(state)") }
      let id = String(match.1)
      try require(states.updateValue(VisibleState(count: count, pc: String(pc.1)), forKey: id) == nil,
        "Duplicate TLC fingerprint \(id)")
      if match.3.contains("style = filled") {
        try require(initial == nil, "TLC reported multiple initial states")
        initial = id
      }
    } else if let match = line.wholeMatch(of: #/(-?\d+)\s*->\s*(-?\d+)(.*?);/#) {
      if match.3.contains("dashed") {
        try require(match.1 == match.2, "TLC marked a state change as implicit stuttering")
      } else {
        edges.append((String(match.1), String(match.2)))
      }
    }
  }

  let path = (0...3).map { VisibleState(count: $0, pc: loopLabel) } + [VisibleState(count: 3, pc: "Done")]
  let terminal = Transition(from: path[4], to: path[4])
  let expected = Set(zip(path, path.dropFirst()).map { Transition(from: $0.0, to: $0.1) } + [terminal])
  try require(states.count == path.count && Set(states.values) == Set(path), "Unexpected TLC states: \(states)")
  try require(initial.flatMap { states[$0] } == path.first, "Unexpected TLC initial state")
  let actual = try Set(edges.map { edge in
    guard let from = states[edge.from], let to = states[edge.to] else {
      throw Failure("TLC edge references an unknown state: \(edge)")
    }
    return Transition(from: from, to: to)
  })
  try require(actual == expected, "Unexpected TLC transitions: \(actual)")
  let projected = path.reduce(into: [Int]()) { values, state in
    if values.last != state.count { values.append(state.count) }
  }
  try require(projected == [0, 1, 2, 3], "Unexpected visible count sequence \(projected)")
  return GraphEvidence(path: path, projectedCount: projected, terminalStuttering: terminal)
}

private func inspect(_ input: URL, executable: URL, in directory: URL, log: String) throws -> Inspection {
  let output = try run([executable.path, "inspect", input.path], in: directory, log: log)
  return try JSONDecoder().decode(Inspection.self, from: output)
}

private func checkCorpus(_ corpus: URL, executable: URL, evidence: URL) throws {
  let directory = evidence.appendingPathComponent("corpus")
  try files.createDirectory(at: directory, withIntermediateDirectories: false)
  let inputs = [
    ("official/structure.txt", [
      "PlusCal Minimal Unlabeled P": "P",
      "PlusCal Minimal Unlabeled C": "C",
      "PlusCal Minimal Fair Labeled P": "P",
      "PlusCal Minimal Fair Labeled C": "C",
    ]),
    ("community/while.txt", [
      "PlusCal P-Syntax While": "P",
      "PlusCal C-Syntax While": "C",
    ]),
  ]
  for (relative, expectations) in inputs {
    let corpusFile = corpus.appendingPathComponent(relative)
    let family = String(relative.prefix { $0 != "/" })
    _ = try hash([corpusFile], in: directory, log: family + "-source-sha256")
    let contents = try String(contentsOf: corpusFile, encoding: .utf8)
    let marker = "==================|||"
    let divider = "-------------|||"
    let sections = contents.components(separatedBy: marker)
    try require(sections.count == expectations.count * 2 + 1, "Unexpected case count in \(relative)")
    var tested = Set<String>()
    for index in stride(from: 1, to: sections.count, by: 2) {
      let name = sections[index].trimmingCharacters(in: .whitespacesAndNewlines)
      let halves = sections[index + 1].components(separatedBy: divider)
      guard halves.count == 2, let expected = expectations[name] else {
        throw Failure("Unrecognized fixture \(relative) · \(name)")
      }
      let body = halves[0].trimmingCharacters(in: .newlines)
      let referenceTree = halves[1]
      try require(referenceTree.contains("(pcal_algorithm") && referenceTree.contains("(pcal_skip"),
        "Unexpected reference tree for \(name)")
      let serial = "\(family)-\(index / 2 + 1)"
      try Data(referenceTree.utf8).write(to: directory.appendingPathComponent(serial + ".tree"))
      if family == "official" {
        let bare = directory.appendingPathComponent(serial + "-bare.tla")
        try Data((body + "\n").utf8).write(to: bare)
        let report = try inspect(bare, executable: executable, in: directory, log: serial + "-bare")
        try require(report.algorithmName == nil && report.diagnostics.contains { $0.code == "plusCal.missingAlgorithm" },
          "Expected a missing embedded algorithm for bare \(name)")
      }
      let source = family == "official" ? "---- MODULE Test ----\n(*\n" + body + "\n*)\n====\n" : body + "\n"
      let path = directory.appendingPathComponent(serial + ".tla")
      try Data(source.utf8).write(to: path)
      let observation = try inspect(path, executable: executable, in: directory, log: serial)
      let fair = name.contains("Fair Labeled")
      let expectedBody = family == "official" ? "skip" : "while x do skip"
      try require(observation.diagnostics.isEmpty && observation.algorithmName == "Test"
        && observation.dialect == expected && observation.fair == fair
        && observation.label == (fair ? "lbl" : nil) && observation.body == expectedBody,
        "\(name) must preserve its dialect, marker, label and exact statement shape")
      print("\(relative) · \(name) — typed \(expected) \(expectedBody)")
      tested.insert(name)
    }
    try require(tested == Set(expectations.keys), "Missing fixture in \(relative)")
  }
}

private func translateAndCheck(
  _ input: URL, in directory: URL, java: [String], jar: URL, executable: URL, loopLabel: String
) throws -> Data {
  try files.createDirectory(at: directory, withIntermediateDirectories: false)
  let model = directory.appendingPathComponent(inputName)
  let config = directory.appendingPathComponent("CounterPCal.cfg")
  try files.copyItem(at: input, to: model)
  _ = try hash([input, model, jar, executable], in: directory, log: "pre-translation-sha256")
  let translator = try text(run(java + ["pcal.trans", "-nocfg", "-unixEOL", inputName],
    in: directory, log: "translate"))
  try require(translator.contains("Translation completed.") && translator.contains("New file CounterPCal.tla written."),
    "The PlusCal translator did not report writing its output")
  let translated = try Data(contentsOf: model)
  let report = try inspect(model, executable: executable, in: directory, log: "translated-overlay")
  try require(report.algorithmName == "CounterPCal" && report.label == loopLabel && report.diagnostics.isEmpty
    && report.translationStatus == "unverified", "The translated model must retain its PlusCal overlay")
  try Data("SPECIFICATION Spec\nCHECK_DEADLOCK FALSE\n".utf8).write(to: config)
  _ = try hash([model, config, jar], in: directory, log: "model-check-sha256")
  let sany = try text(run(java + ["tla2sany.SANY", inputName], in: directory, log: "sany"))
  try require(sany.contains("Semantic processing of module CounterPCal") && !sany.lowercased().contains("error"),
    "SANY did not accept the translated CounterPCal")
  let tlc = try text(run(java + ["tlc2.TLC", "-workers", "1", "-config", "CounterPCal.cfg",
    "-dump", "dot", "states.dot", "CounterPCal"], in: directory, log: "tlc"))
  try require(tlc.contains("Model checking completed. No error has been found.")
    && tlc.contains("5 distinct states found, 0 states left on queue"), "TLC did not exhaust the translated model")
  let dot = try String(contentsOf: directory.appendingPathComponent("states.dot"), encoding: .utf8)
  let graph = try checkGraph(dot, loopLabel: loopLabel)
  try JSONEncoder().encode(graph).write(to: directory.appendingPathComponent("visible-states.json"))
  print("\(loopLabel) — count 0, 1, 2, 3, then control-only termination and terminal stuttering")
  return translated
}

private func main(_ arguments: [String]) throws {
  guard let jarPath = arguments.first else {
    throw Failure("Usage: swift check.swift tla2tools.jar [--java path] [--java-arg option] [--corpus directory]")
  }
  let jar = URL(fileURLWithPath: jarPath).standardizedFileURL
  var javaPath = "java"
  var javaArguments: [String] = []
  var corpus = root.appendingPathComponent(".build/reference/pluscal")
  var flags = arguments.dropFirst()
  while let flag = flags.popFirst() {
    guard let value = flags.popFirst() else { throw Failure("Missing value for \(flag)") }
    switch flag {
    case "--java": javaPath = value.contains("/") ? URL(fileURLWithPath: value).standardizedFileURL.path : value
    case "--java-arg": javaArguments.append(value)
    case "--corpus": corpus = URL(fileURLWithPath: value).standardizedFileURL
    default: throw Failure("Unknown option \(flag)")
    }
  }

  let evidence = root.appendingPathComponent(".build/pluscal-" + UUID().uuidString)
  try files.createDirectory(at: evidence, withIntermediateDirectories: true)
  print("Evidence at \(evidence.path)")
  let digest = try hash([jar], in: evidence, log: "jar-sha256")
  try require(digest.split(whereSeparator: \.isWhitespace).first.map(String.init) == jarDigest,
    "Expected the official v1.7.4 JAR")
  _ = try run([javaPath] + javaArguments + ["-version"], in: evidence, log: "java")
  _ = try run(["swift", "--version"], in: evidence, log: "swift")
  let java = [javaPath] + javaArguments + ["-Xmx512m", "-XX:+UseParallelGC", "-cp", jar.path]
  let build = ["swift", "build", "--package-path", root.appendingPathComponent("Examples/PlusCalCounter").path,
    "-c", "release", "--jobs", "2"]
  _ = try run(build, in: evidence, log: "build", timeout: 300)
  let location = try text(run(build + ["--show-bin-path"], in: evidence, log: "bin"))
  guard let bin = location.split(whereSeparator: \.isNewline).last else {
    throw Failure("SwiftPM did not report the PlusCalCounter executable directory")
  }
  let executable = URL(fileURLWithPath: String(bin)).appendingPathComponent("PlusCalCounter")
  let original = evidence.appendingPathComponent("original.tla")
  _ = try run([executable.path, "construct", original.path], in: evidence, log: "construct")
  let originalBytes = try Data(contentsOf: original)
  try require(originalBytes == Data(documentedCounter.utf8), "Constructed CounterPCal differs from the literal example")
  let first = evidence.appendingPathComponent("baseline")
  let translated = try translateAndCheck(original, in: first, java: java, jar: jar, executable: executable,
    loopLabel: "Advance")

  let translatedFile = first.appendingPathComponent(inputName)
  let stale = evidence.appendingPathComponent("stale.tla")
  let edit = try text(run([executable.path, "rename-label", translatedFile.path, stale.path],
    in: evidence, log: "rename-label"))
  try require(edit.trimmingCharacters(in: .whitespacesAndNewlines) == "translation stale",
    "Expected the label edit to mark the translation stale")
  let oldLabel = Data("Advance: while".utf8)
  guard let spelling = translated.range(of: oldLabel) else { throw Failure("Missing original PlusCal label") }
  var expectedEdit = translated
  expectedEdit.replaceSubrange(spelling, with: "Step: while".utf8)
  let staleBytes = try Data(contentsOf: stale)
  try require(staleBytes == expectedEdit, "A byte outside the PlusCal label changed")
  let updated = try translateAndCheck(stale, in: evidence.appendingPathComponent("renamed"),
    java: java, jar: jar, executable: executable, loopLabel: "Step")
  try require(updated != staleBytes, "Retranslation did not refresh the retained translation")
  let originalAfter = try Data(contentsOf: original)
  let translatedAfter = try Data(contentsOf: translatedFile)
  let staleAfter = try Data(contentsOf: stale)
  try require(originalAfter == originalBytes && translatedAfter == translated && staleAfter == staleBytes,
    "A reference command modified a source outside its working copy")
  try checkCorpus(corpus, executable: executable, evidence: evidence)
  print("PlusCal reference checks passed")
}

do {
  try main(Array(CommandLine.arguments.dropFirst()))
} catch {
  FileHandle.standardError.write(Data("PlusCal conformance: \(error)\n".utf8))
  exit(EXIT_FAILURE)
}
