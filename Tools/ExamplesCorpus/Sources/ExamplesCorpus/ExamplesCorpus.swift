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

      let encoder = JSONEncoder()
      encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
      var summary = Summary()
      for file in files {
        var record = FileRecord(path: file.path, sany: options.sany == nil ? .disabled : .notAttempted)
        let source = try? Data(contentsOf: file.url)
        if let source {
          let edited = inspect(Array(source), record: &record)
          if let sany = options.sany, let edited, let module = record.module {
            record.sany = sany.validate(file, original: source, edited: Data(edited), module: module)
          }
        } else {
          record.readFailed = true
        }
        summary.add(record, source: source)
        try write(record, using: encoder)
      }
      try write(summary.report, using: encoder)
    } catch {
      let message = "ExamplesCorpus: \(error)\n"
      FileHandle.standardError.write(Data(message.utf8))
      exit(EXIT_FAILURE)
    }
  }

  private static func write(_ value: some Encodable, using encoder: JSONEncoder) throws {
    var line = try encoder.encode(value)
    line.append(10)
    try FileHandle.standardOutput.write(contentsOf: line)
  }
}

struct CorpusError: Error, CustomStringConvertible {
  let description: String

  init(_ description: String) {
    self.description = description
  }
}

private struct Options {
  static let usage = """
    Usage: ExamplesCorpus --corpus directory [--document-edits] [--sany --java /absolute/java --jar /absolute/tla2tools.jar [--tlaps-library /absolute/library] [--community-modules /absolute/modules]]
    """

  let root: URL
  let sany: SANY?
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
      case "--corpus", "--java", "--jar", "--tlaps-library", "--community-modules":
        guard values[argument] == nil, let value = remaining.popFirst(), !value.hasPrefix("--") else {
          throw CorpusError(Self.usage)
        }
        values[argument] = value
      default:
        throw CorpusError(Self.usage)
      }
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

struct CorpusFile {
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
