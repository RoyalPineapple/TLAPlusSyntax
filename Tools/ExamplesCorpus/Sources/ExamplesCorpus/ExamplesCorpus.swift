import Foundation

@main
struct ExamplesCorpus {
  static func main() {
    do {
      let arguments = Array(CommandLine.arguments.dropFirst())
      if arguments == ["--help"] || arguments == ["-h"] {
        print(Options.usage)
        return
      }
      let options = try Options(arguments)
      let files = try findCorpusFiles(in: options.root)
      guard !files.isEmpty else { throw CorpusError("The corpus directory contains no .tla files.") }

      if options.documentEdits {
        try checkDocumentEdits(files, sany: options.sany)
        return
      }

      try writeStrictScan(files, sany: options.sany, jobs: options.jobs) {
        try FileHandle.standardOutput.write(contentsOf: $0)
      }
    } catch {
      let message = "ExamplesCorpus: \(error)\n"
      FileHandle.standardError.write(Data(message.utf8))
      exit(EXIT_FAILURE)
    }
  }
}

struct CorpusError: Error, CustomStringConvertible {
  let description: String

  init(_ description: String) {
    self.description = description
  }
}

struct Options {
  static let usage = """
    Usage: ExamplesCorpus --corpus directory [--document-edits | --jobs 1|2|3] [--sany --java /absolute/java --jar /absolute/tla2tools.jar [--tlaps-library /absolute/library] [--community-modules /absolute/modules]]
    """

  let root: URL
  let sany: SANY?
  let jobs: Int
  private(set) var documentEdits = false

  init(_ arguments: [String]) throws {
    var remaining = arguments[...]
    var values: [String: String] = [:]
    var useSANY = false
    while let argument = remaining.popFirst() {
      switch argument {
      case "--document-edits" where !documentEdits:
        documentEdits = true
      case "--sany" where !useSANY:
        useSANY = true
      case "--corpus", "--jobs", "--java", "--jar", "--tlaps-library", "--community-modules":
        guard values[argument] == nil, let value = remaining.popFirst(), !value.hasPrefix("--") else {
          throw CorpusError(Self.usage)
        }
        values[argument] = value
      default:
        throw CorpusError(Self.usage)
      }
    }
    if let value = values.removeValue(forKey: "--jobs") {
      guard let count = Int(value), (1...3).contains(count) else {
        throw CorpusError("--jobs requires 1, 2, or 3.")
      }
      jobs = count
    } else {
      jobs = 1
    }
    guard !documentEdits || jobs == 1 else {
      throw CorpusError("--jobs greater than 1 is only supported for the strict scan.")
    }
    guard let corpus = values["--corpus"] else { throw CorpusError(Self.usage) }
    root = URL(fileURLWithPath: corpus, isDirectory: true).standardizedFileURL.resolvingSymlinksInPath()
    if useSANY {
      guard let java = values["--java"], let jar = values["--jar"] else { throw CorpusError(Self.usage) }
      sany = try SANY(javaPath: java, jarPath: jar, tlapsLibraryPath: values["--tlaps-library"],
        communityModulesPath: values["--community-modules"])
    } else {
      guard values.count == 1 else { throw CorpusError(Self.usage) }
      sany = nil
    }
  }
}

struct CorpusFile: Sendable {
  let path: String
  let url: URL
}

func findCorpusFiles(in root: URL) throws -> [CorpusFile] {
  let files = FileManager.default
  let keys: Set<URLResourceKey> = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey]
  var pending = [CorpusFile(path: "", url: root)]
  var result: [CorpusFile] = []
  while let directory = pending.popLast() {
    for entry in try files.contentsOfDirectory(at: directory.url, includingPropertiesForKeys: Array(keys)) {
      let name = entry.lastPathComponent
      let path = directory.path.isEmpty ? name : directory.path + "/" + name
      let flags = try entry.resourceValues(forKeys: keys)
      if flags.isSymbolicLink == true { continue }
      if flags.isDirectory == true, name != ".git" {
        pending.append(CorpusFile(path: path, url: entry))
      } else if flags.isRegularFile == true, entry.pathExtension == "tla" {
        result.append(CorpusFile(path: path, url: entry))
      }
    }
  }
  return result.sorted { $0.path.utf8.lexicographicallyPrecedes($1.path.utf8) }
}
