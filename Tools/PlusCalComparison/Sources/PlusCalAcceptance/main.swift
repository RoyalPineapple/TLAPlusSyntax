// Prints one line per file: its path, a tab, then ACCEPT when TLAPlusParser
// finds the algorithm the way pcal.trans does and reports no error for it,
// and REJECT otherwise.
import Foundation
import TLAPlusDiagnostics
import TLAPlusParser
import TLAPlusParserDiagnostics
import TLAPlusSyntax

for path in CommandLine.arguments.dropFirst() {
  guard let data = FileManager.default.contents(atPath: path) else {
    print("\(path)\tMISSING")
    continue
  }
  let source = String(decoding: data, as: UTF8.self)
  if let problem = Parser.algorithmPlacementError(in: source) {
    if ProcessInfo.processInfo.environment["SHOW"] != nil {
      FileHandle.standardError.write("\(path): \(problem)\n".data(using: .utf8)!)
    }
    print("\(path)\tREJECT")
    continue
  }
  guard let algorithm = Parser.parseAlgorithm(in: source) else {
    fatalError("Missing algorithm after placement check in \(path)")
  }
  let errors = ParseDiagnosticsGenerator.diagnostics(for: algorithm, plusCalOptions: .init(in: source))
    .filter { $0.diagMessage.severity == .error }
  if ProcessInfo.processInfo.environment["SHOW"] != nil {
    for error in errors {
      FileHandle.standardError.write("\(path): \(error.debugDescription)\n".data(using: .utf8)!)
    }
  }
  print("\(path)\t\(errors.isEmpty ? "ACCEPT" : "REJECT")")
}
