import Dispatch
import Foundation

#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

struct SANYReport: Encodable, Sendable {
  enum Status: String, Encodable, CaseIterable, Sendable {
    case disabled, notAttempted, accepted, baselineRejected, editedRejected, timedOut, invocationFailed
  }

  enum RejectionReason: String, Encodable, Equatable, Sendable {
    case missingModule, rootSyntax, dependencySyntax, semantic, unknown
  }

  let status: Status
  var stage: String?
  var baselineExit: Int32?
  var editedExit: Int32?
  var reason: RejectionReason?
  var missingModule: String?
  var referenceClasspath: [String]?

  static let disabled = Self(status: .disabled)
  static let notAttempted = Self(status: .notAttempted)
}

struct SANYRejection: Equatable {
  let reason: SANYReport.RejectionReason
  var missingModule: String?
}

struct SANYClasspath: Sendable {
  let entries: [String]

  var argument: String { entries.joined(separator: ":") }
  var evidence: [String]? { entries.count > 1 ? entries : nil }

  init(toolsJar: URL, tlapsLibraryPath: String?, communityModulesPath: String?) throws {
    let files = FileManager.default
    let regular: Set<URLResourceKey> = [.isRegularFileKey]
    var entries = [try Self.entry(toolsJar.path, option: "--jar").path]
    if let communityModulesPath {
      let community = try Self.entry(communityModulesPath, option: "--community-modules")
      let flags = try community.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey])
      if flags.isDirectory == true {
        let modules = try files.contentsOfDirectory(at: community, includingPropertiesForKeys: Array(regular))
        guard try modules.contains(where: {
          guard $0.pathExtension == "tla", files.isReadableFile(atPath: $0.path) else { return false }
          return try $0.resourceValues(forKeys: regular).isRegularFile == true
        }) else { throw CorpusError("--community-modules requires a directory containing readable .tla files.") }
      } else {
        guard flags.isRegularFile == true, community.pathExtension == "jar", files.isReadableFile(atPath: community.path)
        else { throw CorpusError("--community-modules requires a readable JAR or a module directory.") }
      }
      entries.append(community.path)
    }
    if let tlapsLibraryPath {
      let tlaps = try Self.entry(tlapsLibraryPath, option: "--tlaps-library")
      let module = tlaps.appendingPathComponent("TLAPS.tla")
      guard try tlaps.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true,
        files.isReadableFile(atPath: module.path),
        try module.resourceValues(forKeys: regular).isRegularFile == true
      else { throw CorpusError("--tlaps-library requires a directory containing a readable TLAPS.tla.") }
      entries.append(tlaps.path)
    }
    self.entries = entries
  }

  private static func entry(_ path: String, option: String) throws -> URL {
    guard path.hasPrefix("/") else { throw CorpusError("\(option) requires an absolute path.") }
    let url = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath()
    guard !url.path.contains(":"), !url.path.contains("*") else {
      throw CorpusError("\(option) requires one classpath entry without ':' or '*'.")
    }
    return url
  }
}

struct SANY: Sendable {
  private let java: URL
  private let classpath: SANYClasspath

  var referenceClasspath: [String]? { classpath.evidence }

  init(javaPath: String, jarPath: String, tlapsLibraryPath: String? = nil, communityModulesPath: String? = nil) throws {
    guard javaPath.hasPrefix("/"), jarPath.hasPrefix("/") else {
      throw CorpusError("--java and --jar require absolute file paths.")
    }
    java = URL(fileURLWithPath: javaPath).standardizedFileURL.resolvingSymlinksInPath()
    let jar = URL(fileURLWithPath: jarPath).standardizedFileURL.resolvingSymlinksInPath()
    let files = FileManager.default
    guard try java.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true,
      files.isExecutableFile(atPath: java.path)
    else { throw CorpusError("--java must identify an executable file.") }
    guard try jar.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true,
      files.isReadableFile(atPath: jar.path)
    else { throw CorpusError("--jar must identify a readable file.") }
    classpath = try SANYClasspath(
      toolsJar: jar, tlapsLibraryPath: tlapsLibraryPath, communityModulesPath: communityModulesPath
    )
  }

  func validate(_ file: CorpusFile, original: Data, edited: Data, module: String) -> SANYReport {
    var report = validateCopies(of: file, original: original, edited: edited, module: module)
    report.referenceClasspath = referenceClasspath
    return report
  }

  private func validateCopies(of file: CorpusFile, original: Data, edited: Data, module: String) -> SANYReport {
    let files = FileManager.default
    let scratch = files.temporaryDirectory.appendingPathComponent("ExamplesCorpus-\(UUID().uuidString)")
    var stage = "copy"
    var baselineExit: Int32?
    do {
      try files.createDirectory(at: scratch, withIntermediateDirectories: false)
      defer { try? files.removeItem(at: scratch) }
      let copy = scratch.appendingPathComponent("modules")
      try files.createDirectory(at: copy, withIntermediateDirectories: false)
      try copyNeighbors(of: file.url, into: copy)
      let model = copy.appendingPathComponent(file.url.lastPathComponent)
      try original.write(to: model, options: .atomic)

      stage = "baseline"
      guard let baseline = try run(model, module: module, scratch: scratch, logName: "baseline.log") else {
        return SANYReport(status: .timedOut, stage: stage)
      }
      baselineExit = baseline.exit
      if let rejection = baseline.rejection {
        return SANYReport(
          status: .baselineRejected, baselineExit: baseline.exit,
          reason: rejection.reason, missingModule: rejection.missingModule
        )
      }

      stage = "edited"
      try edited.write(to: model, options: .atomic)
      guard try Data(contentsOf: model) == edited else {
        throw CorpusError("The temporary module does not contain the verified edit.")
      }
      guard let result = try run(model, module: module, scratch: scratch, logName: "edited.log") else {
        return SANYReport(status: .timedOut, stage: stage, baselineExit: baseline.exit)
      }
      return SANYReport(
        status: result.rejection == nil ? .accepted : .editedRejected, baselineExit: baseline.exit, editedExit: result.exit,
        reason: result.rejection?.reason, missingModule: result.rejection?.missingModule
      )
    } catch {
      return SANYReport(status: .invocationFailed, stage: stage, baselineExit: baselineExit)
    }
  }

  private func copyNeighbors(of model: URL, into copy: URL) throws {
    let files = FileManager.default
    let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey]
    let siblings = try files.contentsOfDirectory(
      at: model.deletingLastPathComponent(), includingPropertiesForKeys: Array(keys)
    )
    for sibling in siblings where sibling.pathExtension == "tla" && sibling.lastPathComponent != model.lastPathComponent {
      let flags = try sibling.resourceValues(forKeys: keys)
      guard flags.isRegularFile == true, flags.isSymbolicLink != true else { continue }
      try files.copyItem(at: sibling, to: copy.appendingPathComponent(sibling.lastPathComponent))
    }
  }

  private func run(_ model: URL, module: String, scratch: URL, logName: String)
    throws -> (exit: Int32, rejection: SANYRejection?)?
  {
    let log = scratch.appendingPathComponent(logName)
    guard FileManager.default.createFile(atPath: log.path, contents: nil) else {
      throw CorpusError("Unable to create the SANY output file.")
    }
    let output = try FileHandle(forWritingTo: log)
    defer { try? output.close() }

    let process = Process()
    process.executableURL = java
    process.currentDirectoryURL = model.deletingLastPathComponent()
    process.arguments = ["-Djava.io.tmpdir=\(scratch.path)", "-cp", classpath.argument, "tla2sany.SANY", model.path]
    var environment = ProcessInfo.processInfo.environment
    for key in ["JDK_JAVA_OPTIONS", "JAVA_TOOL_OPTIONS", "_JAVA_OPTIONS"] {
      environment.removeValue(forKey: key)
    }
    environment["LC_ALL"] = "C"
    process.environment = environment
    process.standardInput = FileHandle.nullDevice
    process.standardOutput = output
    process.standardError = output
    try process.run()

    let deadline = DispatchTime.now() + .seconds(30)
    while process.isRunning, DispatchTime.now() < deadline {
      Thread.sleep(forTimeInterval: 0.05)
    }
    if process.isRunning {
      process.terminate()
      let killDeadline = DispatchTime.now() + .seconds(1)
      while process.isRunning, DispatchTime.now() < killDeadline {
        Thread.sleep(forTimeInterval: 0.05)
      }
      if process.isRunning { _ = kill(process.processIdentifier, SIGKILL) }
      process.waitUntilExit()
      return nil
    }
    process.waitUntilExit()

    let outputText = String(decoding: try Data(contentsOf: log), as: UTF8.self)
    let rejection = classifySANYOutput(
      outputText, module: module, filename: model.lastPathComponent,
      exit: process.terminationStatus, endedNormally: process.terminationReason == .exit
    )
    return (process.terminationStatus, rejection)
  }
}

/// Returns nil for the same outputs the original SANY acceptance check accepted.
func classifySANYOutput(
  _ output: String, module: String, filename: String, exit: Int32, endedNormally: Bool
) -> SANYRejection? {
  let lines = output.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
  let processed = lines.contains("Semantic processing of module \(module)")
  let rejected = lines.contains { line in
    let lower = line.lowercased()
    return [
      "semantic errors:", "fatal errors:", "parse errors:", "***parse error", "*** errors:", "abort messages:",
    ].contains(where: { lower.hasPrefix($0) })
  }
  if endedNormally, exit == 0, processed, !rejected { return nil }
  guard endedNormally else { return SANYRejection(reason: .unknown) }

  let missingPrefix = "Cannot find source file for module "
  for line in lines where line.hasPrefix(missingPrefix) {
    let detail = line.dropFirst(missingPrefix.count)
    if let separator = detail.range(of: " imported in module ") {
      let missing = detail[..<separator.lowerBound]
      let importer = detail[separator.upperBound...].trimmingCharacters(in: CharacterSet(charactersIn: ". "))
      if !missing.isEmpty, !missing.contains(where: \.isWhitespace), !importer.isEmpty {
        return SANYRejection(reason: .missingModule, missingModule: String(missing))
      }
    }
  }

  let parseFailurePrefix = "Could not parse module "
  if lines.contains("***Parse Error***"),
    let failure = lines.last(where: { $0.hasPrefix(parseFailurePrefix) }),
    let separator = failure.range(of: " from file ")
  {
    let failedFile = (String(failure[separator.upperBound...]) as NSString).lastPathComponent
    let lastFile = lines.last(where: { $0.hasPrefix("Parsing file ") })
    if !failedFile.isEmpty, lastFile?.hasSuffix("/\(failedFile)") == true {
      return SANYRejection(reason: failedFile == filename ? .rootSyntax : .dependencySyntax)
    }
  }

  let semanticPrefixes = [
    "semantic errors:", "semantic errors in global context", "fatal errors in semantic processing",
    "semantic errors detected",
  ]
  if lines.contains(where: { line in semanticPrefixes.contains(where: { line.lowercased().hasPrefix($0) }) }) {
    return SANYRejection(reason: .semantic)
  }
  return SANYRejection(reason: .unknown)
}
