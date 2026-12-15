// Prints one line per file: its path, a tab, then ACCEPT when PlusCalParser
// reports no diagnostics and REJECT otherwise.
import Foundation
import PlusCalParser
import PlusCalSyntax

for path in CommandLine.arguments.dropFirst() {
  guard let data = FileManager.default.contents(atPath: path) else {
    print("\(path)\tMISSING")
    continue
  }
  let file = PlusCalParser.Parser.parse(source: [UInt8](data))
  print("\(path)\t\(file.diagnostics.isEmpty ? "ACCEPT" : "REJECT")")
}
