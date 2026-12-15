// Prints how TLAPlusParser reads each .cfg argument, in the projection that
// TLCConfigProjection.java prints for TLC's own parser (tlc2.tool.impl.ModelConfig):
// "FILE <path>", then "REJECT" or the sorted "<field> <value>" lines.
// Directives that TLC v1.7.4 does not report (ALIAS, POSTCONDITION, _PERIODIC,
// _RL_REWARD, _POSSIBLE) are left out of both projections.

import Foundation
import TLAPlusDiagnostics
import TLAPlusParser
import TLAPlusParserDiagnostics
import TLAPlusSyntax

func compact(_ value: some SyntaxProtocol) -> String {
  value.trimmedDescription.filter { !$0.isWhitespace }
}

var output = ""
for path in CommandLine.arguments.dropFirst() {
  output += "FILE \(path)\n"
  guard let data = FileManager.default.contents(atPath: path) else {
    output += "REJECT\n"
    continue
  }
  let file = Parser.parseConfigFile(source: String(decoding: data, as: UTF8.self))
  let errors = ParseDiagnosticsGenerator.diagnostics(for: file).filter { $0.diagMessage.severity == .error }
  if ProcessInfo.processInfo.environment["SHOW"] != nil {
    for error in errors {
      FileHandle.standardError.write("\(path): \(error.debugDescription)\n".data(using: .utf8)!)
    }
  }
  guard errors.isEmpty else {
    output += "REJECT\n"
    continue
  }
  var single: [String: String] = [:]
  var lines: [String] = []
  var checkDeadlock = true
  for directive in file.directives {
    switch directive {
    case .configNameDirective(let named):
      switch named.directiveSpecifier.text {
      case "INIT", "NEXT", "SPECIFICATION", "VIEW", "SYMMETRY": single[named.directiveSpecifier.text] = named.name.text
      default: break
      }
    case .configNamesDirective(let list):
      let field: String
      switch list.directiveSpecifier.text {
      case "INVARIANT", "INVARIANTS": field = "INVARIANT"
      case "PROPERTY", "PROPERTIES": field = "PROPERTY"
      case "CONSTRAINT", "CONSTRAINTS": field = "CONSTRAINT"
      case "ACTION_CONSTRAINT", "ACTION_CONSTRAINTS": field = "ACTION_CONSTRAINT"
      default: continue
      }
      lines += list.names.map { "\(field) \($0.name.text)" }
    case .configCheckDeadlockDirective(let check):
      checkDeadlock = check.value.text == "TRUE"
    case .configConstantsDirective(let constants):
      for binding in constants.bindings {
        let name = binding.nameComponents.map(\.name.text).joined(separator: "!")
        let module = binding.moduleScope.map(\.module.text)
        if binding.binder.text == "<-" {
          lines.append("override \(name) <-\(module.map { "[\($0)]" } ?? "") \(compact(binding.value))")
        } else {
          let arguments =
            binding.arguments.map { "(" + $0.arguments.map { compact($0.value) }.joined(separator: ",") + ")" } ?? ""
          lines.append("\(module.map { "[\($0)] " } ?? "")constant \(name)\(arguments) = \(compact(binding.value))")
        }
      }
    }
  }
  for (field, value) in single { lines.append("\(field) \(value)") }
  lines.append("CHECK_DEADLOCK \(checkDeadlock)")
  for line in lines.sorted() { output += line + "\n" }
}
FileHandle.standardOutput.write(Data(output.utf8))
