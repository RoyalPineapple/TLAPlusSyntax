// Prints how TLCSyntax reads each .cfg argument, in the projection that
// TLCConfigProjection.java prints for TLC's own parser (tlc2.tool.impl.ModelConfig):
// "FILE <path>", then "REJECT" or the sorted "<field> <value>" lines.
// Directives that TLC v1.7.4 does not report (ALIAS, POSTCONDITION, _PERIODIC,
// _RL_REWARD, _POSSIBLE) are left out of both projections.

import Foundation
import TLAPlusSyntax
import TLCParser
import TLCSyntax

func compact(_ value: ConfigValueSyntax) -> String {
  value.trimmedDescription.filter { !$0.isWhitespace }
}

var output = ""
for path in CommandLine.arguments.dropFirst() {
  output += "FILE \(path)\n"
  guard let data = FileManager.default.contents(atPath: path) else {
    output += "REJECT\n"
    continue
  }
  let configuration = TLCParser.Parser.parse(source: [UInt8](data))
  guard configuration.diagnostics.isEmpty else {
    output += "REJECT\n"
    continue
  }
  // TLC keeps the last value of a single-name directive and appends name lists.
  var single: [String: String] = [:]
  var lines: [String] = []
  var checkDeadlock = true
  for directive in configuration.directives {
    let kind = directive.directiveKind
    switch kind {
    case .initial, .next, .specification, .view, .symmetry:
      if let value = directive.values.last { single[kind.rawValue] = compact(value) }
    case .invariant, .invariants:
      lines += directive.values.map { "INVARIANT \(compact($0))" }
    case .property, .properties:
      lines += directive.values.map { "PROPERTY \(compact($0))" }
    case .constraint, .constraints:
      lines += directive.values.map { "CONSTRAINT \(compact($0))" }
    case .actionConstraint, .actionConstraints:
      lines += directive.values.map { "ACTION_CONSTRAINT \(compact($0))" }
    case .checkDeadlock:
      if let value = directive.values.last { checkDeadlock = value.trimmedDescription == "TRUE" }
    case .constant, .constants:
      for binding in directive.bindings {
        let name = binding.nameComponents.map(\.text).joined(separator: "!")
        let module = binding.module.map(\.text)
        switch binding.operation {
        case .substitution:
          lines.append("override \(name) <-\(module.map { "[\($0)]" } ?? "") \(compact(binding.value))")
        default:
          let arguments = binding.arguments.isEmpty ? "" : "(" + binding.arguments.map(compact).joined(separator: ",") + ")"
          lines.append("\(module.map { "[\($0)] " } ?? "")constant \(name)\(arguments) = \(compact(binding.value))")
        }
      }
    case .alias, .periodic, .reward, .postcondition, .postconditions, .possible:
      break
    }
  }
  for (field, value) in single { lines.append("\(field) \(value)") }
  lines.append("CHECK_DEADLOCK \(checkDeadlock)")
  for line in lines.sorted() { output += line + "\n" }
}
FileHandle.standardOutput.write(Data(output.utf8))
