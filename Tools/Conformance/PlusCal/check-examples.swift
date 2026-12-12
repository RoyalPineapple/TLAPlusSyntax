import Dispatch
import Foundation

#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

private let files = FileManager.default
private let jarDigest = "936a262061c914694dfd669a543be24573c45d5aa0ff20a8b96b23d01e050e88"
private let expectedCount = 35
private let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
  .deletingLastPathComponent().deletingLastPathComponent()

private struct Failure: Error, CustomStringConvertible {
  let description: String
  init(_ description: String) { self.description = description }
}

private struct Manifest: Decodable {
  struct Module: Decodable {
    let path: String
    let features: [String]
  }
  let modules: [Module]
}

private func flaggedPaths(in corpus: URL) throws -> [String] {
  let specifications = corpus.appendingPathComponent("specifications", isDirectory: true)
  let projects = try files.contentsOfDirectory(at: specifications, includingPropertiesForKeys: nil)
  var paths = Set<String>()
  for project in projects {
    let manifest = project.appendingPathComponent("manifest.json")
    guard files.fileExists(atPath: manifest.path) else { continue }
    let content = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: manifest))
    for module in content.modules where module.features.contains("pluscal") {
      guard module.path.hasPrefix("specifications/"), module.path.hasSuffix(".tla"),
        !module.path.split(separator: "/").contains("..")
      else { throw Failure("Unexpected PlusCal source path \(module.path).") }
      guard paths.insert(module.path).inserted else { throw Failure("Duplicate PlusCal path \(module.path).") }
    }
  }
  guard paths.count == expectedCount else {
    throw Failure("Expected \(expectedCount) PlusCal paths in the pinned manifests, found \(paths.count).")
  }
  return paths.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
}

/// A byte-exact slice from a standalone outer comment marker through its physical closer.
private func algorithmRange(in source: Data) throws -> Range<Int> {
  let bytes = Array(source)
  let markers = [Array("--algorithm".utf8), Array("--fair algorithm".utf8)]
  let open: [UInt8] = [40, 42]
  let close: [UInt8] = [42, 41]
  let lineComment: [UInt8] = [92, 42]
  var index = 0
  var depth = 0
  var lineStart = true
  var start: Int?
  var range: Range<Int>?

  func isSpace(_ byte: UInt8) -> Bool { byte == 32 || byte == 9 }
  func isBreak(_ byte: UInt8) -> Bool { byte == 10 || byte == 13 }

  while index < bytes.count {
    let remaining = bytes[index...]
    let byte = bytes[index]
    if depth == 0, remaining.starts(with: lineComment) {
      index = remaining.firstIndex(where: isBreak) ?? bytes.count
      continue
    }
    if depth == 0, byte == 34 {
      index += 1
      while index < bytes.count, !isBreak(bytes[index]) {
        let character = bytes[index]
        index += 1
        if character == 34 { break }
        if character == 92, index < bytes.count { index += 1 }
      }
      continue
    }
    if remaining.starts(with: open) {
      depth += 1
      lineStart = depth == 1
      index += open.count
      continue
    }
    if depth > 0, remaining.starts(with: close) {
      index += close.count
      depth -= 1
      lineStart = false
      if depth == 0, let markerStart = start {
        guard range == nil else { throw Failure("More than one PlusCal algorithm marker.") }
        range = markerStart..<index
        start = nil
      }
      continue
    }
    if depth == 1, lineStart, markers.contains(where: { marker in
      remaining.starts(with: marker) && remaining.dropFirst(marker.count).first.map(isSpace) == true
    }) {
      guard start == nil else { throw Failure("More than one PlusCal algorithm marker in the same comment.") }
      start = index
    }
    lineStart = isBreak(byte) || (lineStart && isSpace(byte))
    index += 1
  }

  guard let range, start == nil else { throw Failure("Expected one PlusCal algorithm in a closed comment.") }
  return range
}

private func run(_ arguments: [String], in directory: URL) throws -> String {
  let log = directory.appendingPathComponent("command.log")
  try Data().write(to: log)
  let output = try FileHandle(forWritingTo: log)
  defer { try? output.close() }

  let process = Process()
  process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
  process.arguments = arguments
  process.currentDirectoryURL = directory
  process.standardInput = FileHandle.nullDevice
  process.standardOutput = output
  process.standardError = output
  let finished = DispatchSemaphore(value: 0)
  process.terminationHandler = { _ in finished.signal() }
  try process.run()
  if finished.wait(timeout: .now() + .seconds(45)) == .timedOut {
    process.terminate()
    if finished.wait(timeout: .now() + .seconds(1)) == .timedOut {
      _ = kill(process.processIdentifier, SIGKILL)
    }
    process.waitUntilExit()
    throw Failure("\(arguments[0]) timed out.")
  }
  process.waitUntilExit()
  let text = String(decoding: try Data(contentsOf: log), as: UTF8.self)
  guard process.terminationReason == .exit, process.terminationStatus == 0 else {
    throw Failure("\(arguments[0]) exited with status \(process.terminationStatus).\n\(text)")
  }
  return text
}

private func check(
  _ input: URL, in directory: URL, java: [String], jar: URL
) throws -> Int {
  let original = try Data(contentsOf: input)
  let before = try algorithmRange(in: original)
  let filename = input.lastPathComponent
  let copied = directory.appendingPathComponent(filename)
  try files.createDirectory(at: directory, withIntermediateDirectories: false)
  try original.write(to: copied)
  let command = java + ["-Djava.io.tmpdir=\(directory.path)", "-cp", jar.path, "pcal.trans", "-nocfg", "-unixEOL", filename]
  let output = try run(command, in: directory)
  let messages = output.split(whereSeparator: \.isNewline)
  guard messages.contains("Translation completed."), messages.contains("New file \(filename) written.") else {
    throw Failure("The translator did not report writing its output.\n\(output)")
  }

  let translated = try Data(contentsOf: copied)
  let after = try algorithmRange(in: translated)
  guard original[before].elementsEqual(translated[after]) else {
    throw Failure("The translator changed the algorithm's bytes.")
  }
  let tail = String(decoding: translated[after.upperBound...], as: UTF8.self)
  let lines = tail.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
  func marker(_ line: String, _ word: String) -> Bool {
    let parts = line.split(whereSeparator: \.isWhitespace)
    guard parts.count >= 3, parts[0].hasPrefix(#"\*"#), parts[0].dropFirst().allSatisfy({ $0 == "*" }) else { return false }
    return parts[1] == word && parts[2] == "TRANSLATION"
  }
  guard let begin = lines.firstIndex(where: { marker($0, "BEGIN") }),
    let end = lines.lastIndex(where: { marker($0, "END") }), end > begin + 1
  else { throw Failure("The rewritten source has no complete translation block.") }
  guard try Data(contentsOf: input) == original else { throw Failure("The original corpus input changed.") }
  return before.count
}

private func main(_ arguments: [String]) throws {
  guard let jarPath = arguments.first else {
    throw Failure("Usage: swift check-examples.swift tla2tools.jar [--java path] [--java-arg option] [--corpus directory]")
  }
  let jar = URL(fileURLWithPath: jarPath).standardizedFileURL
  var corpus = root.appendingPathComponent(".build/reference/Examples", isDirectory: true)
  var javaPath = "java"
  var javaArguments: [String] = []
  var flags = arguments.dropFirst()
  while let flag = flags.popFirst() {
    guard let value = flags.popFirst() else { throw Failure("Missing value for \(flag).") }
    switch flag {
    case "--java": javaPath = value.contains("/") ? URL(fileURLWithPath: value).standardizedFileURL.path : value
    case "--java-arg": javaArguments.append(value)
    case "--corpus": corpus = URL(fileURLWithPath: value, isDirectory: true).standardizedFileURL
    default: throw Failure("Unknown option \(flag).")
    }
  }

  let paths = try flaggedPaths(in: corpus)
  let scratch = files.temporaryDirectory.appendingPathComponent("PlusCalExamples-\(UUID().uuidString)")
  try files.createDirectory(at: scratch, withIntermediateDirectories: false)
  defer { try? files.removeItem(at: scratch) }
  #if os(macOS)
  let digest = try run(["shasum", "-a", "256", jar.path], in: scratch)
  #else
  let digest = try run(["sha256sum", jar.path], in: scratch)
  #endif
  guard digest.split(whereSeparator: \.isWhitespace).first.map(String.init) == jarDigest else {
    throw Failure("Expected the official v1.7.4 JAR with SHA-256 \(jarDigest).")
  }

  var failed = 0
  for (index, path) in paths.enumerated() {
    do {
      let count = try check(corpus.appendingPathComponent(path), in: scratch.appendingPathComponent(String(index)),
        java: [javaPath] + javaArguments, jar: jar)
      print("PASS \(path) (\(count) preserved bytes from marker through comment closer)")
    } catch {
      failed += 1
      FileHandle.standardError.write(Data("FAIL \(path): \(error)\n".utf8))
    }
  }
  guard failed == 0 else { throw Failure("\(failed) of \(paths.count) translations failed.") }
  print("All \(paths.count) translations completed and preserved their algorithm text.")
}

do {
  try main(Array(CommandLine.arguments.dropFirst()))
} catch {
  FileHandle.standardError.write(Data("PlusCal translator corpus: \(error)\n".utf8))
  exit(EXIT_FAILURE)
}
