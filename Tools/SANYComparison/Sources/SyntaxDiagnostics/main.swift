// The first error in each input, with half-open byte offsets in the original file.
// Tools/DiagnosticComparison compares these records with the reference parsers.
import Foundation
import TLAPlusDiagnostics
import TLAPlusParser
import TLAPlusParserDiagnostics
import TLAPlusSyntax

struct Result: Encodable {
  let path: String
  let accepted: Bool
  var message: String?
  var rule: String?
  var start: Int?
  var end: Int?
  var text: String?
}

func diagnose(_ path: String, _ grammar: String) throws -> Result {
  let data = try Data(contentsOf: URL(fileURLWithPath: path))
  let source = String(decoding: data, as: UTF8.self)
  let tree: Syntax
  var base = 0
  var options = PlusCalOptions()
  switch grammar {
  case "SANY":
    tree = Syntax(TLAPlusParser.Parser.parse(source: source))
  case "TLCConfig":
    tree = Syntax(TLAPlusParser.Parser.parseConfigFile(source: source))
  case "PlusCal":
    if let problem = TLAPlusParser.Parser.algorithmPlacementError(in: source) {
      return Result(path: path, accepted: false, message: problem, rule: "placement")
    }
    guard let offset = TLAPlusParser.Parser.algorithmOffset(in: source),
      let algorithm = TLAPlusParser.Parser.parseAlgorithm(in: source)
    else {
      fatalError("Missing algorithm after placement check in \(path)")
    }
    base = offset
    options = PlusCalOptions(in: source)
    tree = Syntax(algorithm)
  default:
    fatalError("Unknown grammar \(grammar)")
  }
  guard let error = ParseDiagnosticsGenerator.diagnostics(for: tree, plusCalOptions: options).first(where: { $0.diagMessage.severity == .error })
  else { return Result(path: path, accepted: true) }

  let start = base + error.position.utf8Offset
  let highlight = error.highlights.first { $0.positionAfterSkippingLeadingTrivia == error.position }
  let end = highlight.map { base + $0.endPositionBeforeTrailingTrivia.utf8Offset }
  return Result(
    path: path, accepted: false, message: error.message, rule: String(describing: error.diagnosticID),
    start: start, end: end, text: highlight?.trimmedDescription
  )
}

let encoder = JSONEncoder()
let grammar = CommandLine.arguments[1]
for path in CommandLine.arguments.dropFirst(2) {
  let result = try diagnose(path, grammar)
  print(String(decoding: try encoder.encode(result), as: UTF8.self))
}
