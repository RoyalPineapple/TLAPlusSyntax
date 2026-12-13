import Dispatch
import Foundation

#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

private let files = FileManager.default
private let fixtureDirectory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
private let jarDigest = "936a262061c914694dfd669a543be24573c45d5aa0ff20a8b96b23d01e050e88"

private struct ConformanceError: Error, CustomStringConvertible {
  let description: String

  init(_ description: String) {
    self.description = description
  }
}

private enum Expectation {
  case accepted
  case syntaxAccepted
  case syntaxError(line: Int, diagnostic: String? = nil, syntaxOnly: Bool = false)
  case precedenceConflict(line: Int, left: String, right: String)

  var label: String {
    switch self {
    case .accepted: "accepted"
    case .syntaxAccepted: "syntax acceptance"
    case .syntaxError, .precedenceConflict: "syntax rejection"
    }
  }

  var sanyArguments: [String] {
    switch self {
    case .syntaxAccepted, .syntaxError(_, _, true): ["-S"]
    default: []
    }
  }

  func matches(_ result: CommandResult, module: String) -> Bool {
    let lines = result.output.split(whereSeparator: \.isNewline).map {
      $0.trimmingCharacters(in: .whitespaces)
    }
    let semantic = lines.contains("Semantic processing of module \(module)")
    let parseError = lines.contains("***Parse Error***")
    let syntaxRejected = result.exit == 255 && !semantic && parseError
      && lines.contains("Could not parse module \(module) from file \(module).tla")
    switch self {
    case .accepted:
      return result.exit == 0 && semantic && !parseError && !lines.contains {
        $0.hasPrefix("Semantic errors:") || $0.hasPrefix("*** Errors:") || $0.hasPrefix("Fatal errors")
      }
    case .syntaxAccepted:
      return result.exit == 0 && !semantic && !parseError
        && lines.contains { $0.hasPrefix("Parsing file ") && $0.hasSuffix("/\(module).tla") }
        && !lines.contains { $0.hasPrefix("Fatal errors") }
    case .syntaxError(let line, let diagnostic, _):
      guard syntaxRejected else { return false }
      if let diagnostic {
        return lines.contains {
          ($0.hasPrefix("line \(line),") && $0.hasSuffix("of module \(module): \(diagnostic)"))
            || $0.hasPrefix("\(diagnostic) at line \(line), column ")
        }
      }
      return lines.contains { $0.hasPrefix("Encountered ") && $0.contains("at line \(line),") }
    case .precedenceConflict(let line, let left, let right):
      return syntaxRejected && lines.contains {
        $0.hasPrefix("Precedence conflict between ops \(left) in block line \(line), col ")
          && $0.hasSuffix(" of module \(module) and \(right).")
      }
    }
  }
}

private struct CommandResult {
  let exit: Int32
  let output: String
}

private func run(_ command: [String], in directory: URL) throws -> CommandResult {
  let log = directory.appendingPathComponent("command.log")
  try Data().write(to: log)
  let output = try FileHandle(forWritingTo: log)
  defer { try? output.close() }

  let process = Process()
  process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
  process.arguments = command
  process.currentDirectoryURL = directory
  process.standardInput = FileHandle.nullDevice
  process.standardOutput = output
  process.standardError = output
  let finished = DispatchSemaphore(value: 0)
  process.terminationHandler = { _ in finished.signal() }
  try process.run()
  if finished.wait(timeout: .now() + .seconds(30)) == .timedOut {
    process.terminate()
    if finished.wait(timeout: .now() + .seconds(1)) == .timedOut {
      _ = kill(process.processIdentifier, SIGKILL)
    }
    process.waitUntilExit()
    throw ConformanceError("\(command[0]) timed out.")
  }
  process.waitUntilExit()
  let text = String(decoding: try Data(contentsOf: log), as: UTF8.self)
  guard process.terminationReason == .exit else {
    throw ConformanceError("\(command[0]) terminated with signal \(process.terminationStatus).\n\(text)")
  }
  return CommandResult(exit: process.terminationStatus, output: text)
}

private func main(_ arguments: [String]) throws {
  guard let jarPath = arguments.first else {
    throw ConformanceError("Usage: swift check.swift tla2tools.jar [--java path] [--java-arg option]")
  }
  let jar = URL(fileURLWithPath: jarPath).standardizedFileURL
  var javaPath = "java"
  var javaArguments: [String] = []
  var flags = arguments.dropFirst()
  while let flag = flags.popFirst() {
    guard let value = flags.popFirst() else { throw ConformanceError("Missing value for \(flag).") }
    switch flag {
    case "--java": javaPath = value.contains("/") ? URL(fileURLWithPath: value).standardizedFileURL.path : value
    case "--java-arg": javaArguments.append(value)
    default: throw ConformanceError("Unknown option \(flag).")
    }
  }

  let scratch = files.temporaryDirectory.appendingPathComponent("TLAModels-\(UUID().uuidString)")
  try files.createDirectory(at: scratch, withIntermediateDirectories: false)
  defer { try? files.removeItem(at: scratch) }
  #if os(macOS)
  let checksum = ["shasum", "-a", "256", jar.path]
  #else
  let checksum = ["sha256sum", jar.path]
  #endif
  let digest = try run(checksum, in: scratch)
  guard digest.exit == 0, digest.output.split(whereSeparator: \.isWhitespace).first.map(String.init) == jarDigest else {
    throw ConformanceError("Expected the official v1.7.4 JAR with SHA-256 \(jarDigest).\n\(digest.output)")
  }

  let modules: [(module: String, expected: Expectation)] = [
    ("CaseBranches", .accepted),
    ("CaseMissingArrow", .syntaxError(line: 5)),
    ("ProofOnly", .accepted),
    ("BoxedProofSteps", .accepted),
    ("BoxedSpaced", .syntaxError(line: 2)),
    ("ProofMissingFact", .syntaxError(line: 8)),
    ("ProofMissingDefinition", .syntaxError(line: 10)),
    ("IndexedLet", .accepted),
    ("IndexedLetMissingBracket", .syntaxError(line: 6)),
    ("InvalidLocalInstance", .syntaxError(line: 2)),
    ("InvalidLocalInstanceWith", .syntaxError(line: 3)),
    ("NumberedProof", .accepted),
    ("ProofMissingMarkerEnd", .syntaxError(line: 12)),
    ("ProofMissingQED", .syntaxError(line: 13)),
    ("NumberedUseHide", .accepted),
    ("RootLevelTwo", .accepted),
    ("RelativeProofLevels", .accepted),
    ("ProofMarkerSpellings", .syntaxAccepted),
    ("ProofMarkerAnonymousReference", .syntaxError(line: 4, syntaxOnly: true)),
    ("ProofHideOnly", .syntaxError(line: 7)),
    ("ProofUseMissingFact", .syntaxError(line: 8)),
    ("ProofUseWithSubproof", .syntaxError(line: 7, diagnostic: "proof of step that does not take a proof.")),
    ("FairnessFrames", .accepted),
    ("FairnessNamedBrackets", .syntaxError(line: 6, diagnostic: "Ill-structured fairness expression")),
    ("FairnessTupleMissingParen", .syntaxError(line: 7)),
    ("DelimitedActionFrames", .accepted),
    ("DelimitedActionFrameMissingAction", .syntaxError(line: 3, diagnostic: "Ill-structured fairness expression")),
    ("NamedFrameCalls", .accepted),
    ("NamedFrameCallExtraGroup", .syntaxError(line: 5)),
    ("NestedProof", .accepted),
    ("NestedProofMissingInnerQed", .syntaxError(line: 6, diagnostic: "QED step's number has bad level.")),
    ("AssumeNew", .accepted),
    ("AssumeNewMissingConclusion", .syntaxError(line: 7)),
    ("ProofSuffices", .accepted),
    ("ProofSufficesMissingTarget", .syntaxError(line: 5)),
    ("QualifiedApplication", .accepted),
    ("QualifiedApplicationMissingMember", .syntaxError(line: 12)),
    ("ProofCaseAssume", .accepted),
    ("ProofCaseMissingCondition", .syntaxError(line: 5)),
    ("ProofAssumeMissingProve", .syntaxError(line: 5)),
    ("InfixDefinition", .accepted),
    ("ProofDefinitions", .accepted),
    ("ProofPick", .accepted),
    ("ProofPickMissingColon", .syntaxError(line: 5)),
    ("ProofTake", .accepted),
    ("ProofTakeMissingBinder", .syntaxError(line: 5)),
    ("ProofTakeWithSubproof", .syntaxError(line: 4, diagnostic: "proof of step that does not take a proof.")),
    ("ProofWitness", .accepted),
    ("ProofWitnessMissingTerm", .syntaxError(line: 6)),
    ("ProofWitnessWithSubproof", .syntaxError(line: 5, diagnostic: "proof of step that does not take a proof.")),
    ("ProofHave", .accepted),
    ("ProofHaveMissingExpression", .syntaxError(line: 5)),
    ("ProofHaveWithSubproof", .syntaxError(line: 3, diagnostic: "proof of step that does not take a proof.", syntaxOnly: true)),
    ("ProofBareInstance", .accepted),
    ("ProofBareInstanceMissingModule", .syntaxError(line: 5)),
    ("GroupedFunction", .accepted),
    ("GroupedFunctionMissingDomain", .syntaxError(line: 4)),
    ("StructuralSelectors", .accepted),
    ("NavigationDanglingBang", .syntaxError(line: 4)),
    ("NumericSelector", .accepted),
    ("NumericSelectorDanglingBang", .syntaxError(line: 7)),
    ("ArgumentSelector", .accepted),
    ("ArgumentSelectorMissingTerm", .syntaxError(line: 5)),
    ("TupleBindings", .accepted),
    ("TupleBindingMissingName", .syntaxError(line: 5)),
    ("MixedFunctionConstructor", .accepted),
    ("MixedFunctionConstructorMissingDomain", .syntaxError(line: 4)),
    ("MultiIndexExcept", .accepted),
    ("MultiIndexExceptMissingIndex", .syntaxError(line: 5)),
    ("PostfixDefinitions", .accepted),
    ("PostfixBeforeOperand", .syntaxError(line: 3)),
    ("PrefixDefinition", .accepted),
    ("PrefixAfterOperand", .syntaxError(line: 3)),
    ("SymbolicWith", .accepted),
    ("SymbolicWithInvalidTarget", .syntaxError(line: 2)),
    ("UnqualifiedSymbolicCall", .accepted),
    ("UnqualifiedSymbolicCallGroupedSymbol", .syntaxError(line: 3)),
    ("QuantifiedSubsetDifference", .accepted),
    ("LetUnionChain", .accepted),
    ("JunctionUnionChain", .accepted),
    ("PrefixFirstUnion", .accepted),
    ("PrefixLastUnion", .accepted),
    ("DomainSetUnion", .accepted),
    ("GroupedSetOperators", .accepted),
    ("MixedInfixSets", .precedenceConflict(line: 3, left: "\\intersect", right: "\\union")),
    ("RepeatedSetDifference", .precedenceConflict(line: 3, left: "\\", right: "\\")),
    ("PrefixProductOverlap", .precedenceConflict(line: 3, left: "UNION", right: "\\times")),
  ]
  let algorithms: [(module: String, expected: Expectation)] = [
    ("SymbolicDefineC", .accepted),
    ("SymbolicDefineP", .accepted),
    ("BadSymbolicDefineHead", .syntaxError(line: 14)),
    ("ExtendedDefineC", .accepted),
    ("ExtendedDefineP", .accepted),
    ("BadLocalAssumeDefine", .syntaxError(line: 14)),
  ]
  let fixtures = modules.map { (module: $0.module, expected: $0.expected, translate: false) }
    + algorithms.map { (module: $0.module, expected: $0.expected, translate: true) }
  var failures = 0
  for (module, expected, translate) in fixtures {
    do {
      let directory = scratch.appendingPathComponent(module)
      try files.createDirectory(at: directory, withIntermediateDirectories: false)
      let name = "\(module).tla"
      let destination = directory.appendingPathComponent(name)
      try files.copyItem(at: fixtureDirectory.appendingPathComponent(name), to: destination)
      let java = [javaPath] + javaArguments + ["-Djava.io.tmpdir=\(directory.path)", "-cp", jar.path]
      if translate {
        let translation = try run(java + ["pcal.trans", "-nocfg", name], in: directory)
        guard translation.exit == 0, translation.output.contains("Translation completed.") else {
          throw ConformanceError("Expected PlusCal translation, pcal.trans exited \(translation.exit).\n\(translation.output)")
        }
      }
      let result = try run(java + ["tla2sany.SANY"] + expected.sanyArguments + [name], in: directory)
      guard expected.matches(result, module: module) else {
        throw ConformanceError("Expected \(expected.label), SANY exited \(result.exit).\n\(result.output)")
      }
      print("PASS \(name) (\(expected.label))")
    } catch {
      failures += 1
      FileHandle.standardError.write(Data("FAIL \(module).tla: \(error)\n".utf8))
    }
  }
  guard failures == 0 else { throw ConformanceError("\(failures) of \(fixtures.count) SANY controls failed.") }
  print("All \(fixtures.count) SANY controls passed.")
}

do {
  try main(Array(CommandLine.arguments.dropFirst()))
} catch {
  FileHandle.standardError.write(Data("SANY conformance: \(error)\n".utf8))
  exit(EXIT_FAILURE)
}
