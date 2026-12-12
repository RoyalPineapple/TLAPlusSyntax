import Foundation

// Project paths and model modes follow the pinned Examples manifest schema and inventory.

private struct ReportError: Error, CustomStringConvertible {
  let description: String

  init(_ description: String) {
    self.description = description
  }
}

private struct Manifest: Decodable {
  struct Module: Decodable {
    struct Proof: Decodable {
      let maxRuntimeMinutes: Int
    }

    struct Model: Decodable {
      let mode: ModelMode
    }

    let path: String
    let features: [String]
    let proof: Proof?
    let models: [Model]

    var tlcModels: Int { models.filter { $0.mode == .tlc }.count }
  }

  enum ModelMode: Decodable, Equatable {
    case tlc, symbolic

    private struct Simulation: Decodable {
      struct Settings: Decodable {
        let traceCount: Double
      }

      let simulate: Settings
    }

    init(from decoder: Decoder) throws {
      let container = try decoder.singleValueContainer()
      if let mode = try? container.decode(String.self) {
        switch mode {
        case "exhaustive search", "generate": self = .tlc
        case "symbolic": self = .symbolic
        default: throw ReportError("Unrecognized model mode \(mode)")
        }
      } else {
        _ = try container.decode(Simulation.self)
        self = .tlc
      }
    }
  }

  let modules: [Module]
}

private struct Project {
  let name: String
  let modules: [Manifest.Module]
}

private struct CorpusRow: Decodable {
  struct Probe: Decodable { let status: String }

  let path: String
  let strictTypedModule: Bool
  let byteCount: Int?
  let sany: Probe?
}

private struct CorpusRecordType: Decodable {
  let record: String
}

private struct CorpusSummary: Decodable {
  let files: Int
}

private struct PriorRow {
  let strict: Bool
  let label: String
}

private struct ProjectCoverage {
  let name: String
  let listed: Int
  let reported: Int
  let strict: Int

  var fullyStrict: Bool { listed > 0 && strict == listed }
}

private func readProjects(from root: URL) throws -> [Project] {
  let specifications = root.appendingPathComponent("specifications", isDirectory: true)
  let files = FileManager.default
  let directories = try files.contentsOfDirectory(at: specifications, includingPropertiesForKeys: [.isDirectoryKey])
  let decoder = JSONDecoder()
  var projects: [Project] = []
  for directory in directories.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
    guard try directory.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else { continue }
    let manifest = directory.appendingPathComponent("manifest.json")
    guard files.fileExists(atPath: manifest.path) else { continue }
    do {
      let value = try decoder.decode(Manifest.self, from: Data(contentsOf: manifest))
      projects.append(Project(name: directory.lastPathComponent, modules: value.modules))
    } catch {
      throw ReportError("\(directory.lastPathComponent)/manifest.json: \(error)")
    }
  }
  guard !projects.isEmpty else { throw ReportError("No project manifests found under specifications.") }
  return projects
}

private func moduleIndex(for projects: [Project]) throws -> [String: Manifest.Module] {
  var modules: [String: Manifest.Module] = [:]
  for project in projects {
    for module in project.modules {
      guard !module.path.isEmpty, modules.updateValue(module, forKey: module.path) == nil else {
        throw ReportError("Invalid or repeated module path in \(project.name): \(module.path)")
      }
    }
  }
  return modules
}

private func readCorpus(_ url: URL) throws -> [String: CorpusRow] {
  let text = try String(contentsOf: url, encoding: .utf8)
  let decoder = JSONDecoder()
  var report: [String: CorpusRow] = [:]
  var expectedCount: Int?
  for (index, line) in text.split(whereSeparator: \.isNewline).enumerated() {
    guard expectedCount == nil else { throw ReportError("Unexpected rows after the corpus summary.") }
    let data = Data(line.utf8)
    do {
      let kind = try decoder.decode(CorpusRecordType.self, from: data).record
      switch kind {
      case "file":
        let row = try decoder.decode(CorpusRow.self, from: data)
        guard !row.path.isEmpty, report.updateValue(row, forKey: row.path) == nil else {
          throw ReportError("Empty or repeated corpus file path.")
        }
      case "summary":
        expectedCount = try decoder.decode(CorpusSummary.self, from: data).files
      default:
        throw ReportError("Unrecognized corpus record \(kind).")
      }
    } catch {
      throw ReportError("Corpus JSONL row \(index + 1): \(error)")
    }
  }
  guard !report.isEmpty, expectedCount == report.count else { throw ReportError("Incomplete corpus report.") }
  return report
}

private func readPrior(_ url: URL) throws -> [String: PriorRow] {
  let text = try String(contentsOf: url, encoding: .utf8)
  var prior: [String: PriorRow] = [:]
  for (index, line) in text.split(whereSeparator: \.isNewline).enumerated() {
    let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
    guard fields.count >= 2, let path = fields.last, !path.isEmpty, !fields[0].isEmpty else {
      throw ReportError("Malformed prior TSV row \(index + 1).")
    }
    let label = String(fields[0])
    let strict: Bool
    switch label {
    case "OK", "typed", "edited", "accepted": strict = true
    case "recovered": strict = false
    default:
      guard fields.count >= 3 else { throw ReportError("Unexpected prior status \(label) at row \(index + 1).") }
      strict = false
    }
    guard prior.updateValue(PriorRow(strict: strict, label: label), forKey: String(path)) == nil else {
      throw ReportError("Repeated prior path \(path).")
    }
  }
  guard !prior.isEmpty else { throw ReportError("Empty prior TSV.") }
  return prior
}

private func codeCell(_ value: String) -> String {
  "<code>" + value.replacingOccurrences(of: "&", with: "&amp;")
    .replacingOccurrences(of: "<", with: "&lt;")
    .replacingOccurrences(of: ">", with: "&gt;")
    .replacingOccurrences(of: "|", with: "&#124;") + "</code>"
}

private func printProjects(_ projects: [ProjectCoverage], label: String) {
  guard !projects.isEmpty else { return }
  print("\n<details>\n<summary>\(label) (\(projects.count))</summary>\n")
  print("| Project | Strict | Listed | Missing reports |\n|---|---:|---:|---:|")
  for project in projects {
    print("| \(codeCell(project.name)) | \(project.strict) | \(project.listed) | \(project.listed - project.reported) |")
  }
  print("\n</details>")
}

private func printGroup(_ label: String, _ modules: [Manifest.Module], using rows: [String: CorpusRow]) {
  let reported = modules.compactMap { rows[$0.path] }
  let strict = reported.filter { $0.strictTypedModule == true }.count
  print("| \(label) | \(modules.count) | \(reported.count) | \(strict) |")
}

private func printGains(
  prior: [String: PriorRow], rows: [String: CorpusRow], modules: [String: Manifest.Module]
) {
  let new = rows.keys.filter { path in
    rows[path]?.strictTypedModule == true && prior[path]?.strict == false
  }
  let dropped = prior.keys.filter { prior[$0]?.strict == true && rows[$0]?.strictTypedModule == false }.count
  let matched = prior.keys.filter { rows[$0] != nil }.count
  let known = new.compactMap { modules[$0] }
  print("\n### Changes since the prior report\n")
  print(
    "\(matched) paths appear in both reports. \(new.count) became strict, \(dropped) lost strict status, "
      + "\(prior.count - matched) appear only in the prior report, and \(rows.count - matched) appear only in the current report."
  )
  print("\n\(known.count) newly strict files are listed in project manifests.")
  guard !known.isEmpty else { return }
  print("The tables show up to eight in each group, ordered by recorded source bytes.\n")
  for (label, hasTLC) in [("With a listed TLC model", true), ("Other manifest modules", false)] {
    let candidates = known.filter { ($0.tlcModels > 0) == hasTLC }.sorted {
      let lhs = rows[$0.path]?.byteCount ?? 0
      let rhs = rows[$1.path]?.byteCount ?? 0
      return lhs == rhs ? $0.path < $1.path : lhs > rhs
    }
    guard !candidates.isEmpty else { continue }
    print("**\(label)** (\(candidates.count))\n")
    print("| Module | Prior status | Source bytes | TLC models | SANY edit pair |\n|---|---|---:|---:|---|")
    for module in candidates.prefix(8) {
      guard let row = rows[module.path], let previous = prior[module.path] else { continue }
      let size = row.byteCount.map { String($0) } ?? "—"
      let sany = row.sany.map { codeCell($0.status) } ?? "—"
      print("| \(codeCell(module.path)) | \(codeCell(previous.label)) | \(size) | \(module.tlcModels) | \(sany) |")
    }
    print()
  }
}

private func run(_ arguments: [String]) throws {
  guard (2...3).contains(arguments.count) else {
    throw ReportError("Usage: swift Tools/ExamplesCorpus/projects.swift examples-root report.jsonl [prior.tsv]")
  }
  let root = URL(fileURLWithPath: arguments[0], isDirectory: true)
  let projects = try readProjects(from: root)
  let modules = try moduleIndex(for: projects)
  let rows = try readCorpus(URL(fileURLWithPath: arguments[1]))
  let prior = arguments.count == 3 ? try readPrior(URL(fileURLWithPath: arguments[2])) : nil
  let coverage = projects.map { project in
    let reported = project.modules.compactMap { rows[$0.path] }
    return ProjectCoverage(
      name: project.name, listed: project.modules.count, reported: reported.count,
      strict: reported.filter { $0.strictTypedModule == true }.count
    )
  }
  let full = coverage.filter(\.fullyStrict)
  let partial = coverage.filter { $0.strict > 0 && !$0.fullyStrict }
  let unmatchedModules = modules.keys.filter { rows[$0] == nil }.count
  let unmatchedRows = rows.keys.filter { modules[$0] == nil }.count
  let allModules = Array(modules.values)
  print("## TLA+ Examples project coverage\n")
  print("Strict counts use the corpus runner's strict typed TLA+ module result.\n")
  print("| Project status | Projects |\n|---|---:|")
  print("| All manifest modules strict | \(full.count) |")
  print("| Some manifest modules strict | \(partial.count) |")
  print("| No strict module reported | \(projects.count - full.count - partial.count) |")
  print("| Total | \(projects.count) |")
  printProjects(full, label: "Fully strict projects")
  printProjects(partial, label: "Projects with some strict files")

  print("\n\(rows.count) corpus paths and \(modules.count) manifest module paths. "
    + "\(unmatchedRows) corpus paths have no manifest entry and \(unmatchedModules) manifest paths have no corpus row.\n")
  print("### Module metadata\n")
  print("| Manifest grouping | Listed | Reported | Strict |\n|---|---:|---:|---:|")
  printGroup("At least one TLC model", allModules.filter { $0.tlcModels > 0 }, using: rows)
  printGroup("Symbolic models only", allModules.filter { !$0.models.isEmpty && $0.tlcModels == 0 }, using: rows)
  printGroup("Empty model list", allModules.filter { $0.models.isEmpty }, using: rows)
  printGroup("Proof metadata", allModules.filter { $0.proof != nil }, using: rows)
  printGroup("PlusCal feature", allModules.filter { $0.features.contains("pluscal") }, using: rows)
  printGroup("Action composition feature", allModules.filter { $0.features.contains("action composition") }, using: rows)
  print(
    "\nFeature rows can overlap. They report the strict TLA+ read of the marked modules. "
      + "Proof checking and PlusCal algorithm parsing have separate checks."
  )
  if let prior { printGains(prior: prior, rows: rows, modules: modules) }
}

do {
  try run(Array(CommandLine.arguments.dropFirst()))
} catch {
  FileHandle.standardError.write(Data("Examples projects: \(error)\n".utf8))
  exit(EXIT_FAILURE)
}
