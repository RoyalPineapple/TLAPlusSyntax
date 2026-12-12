import Foundation
import TLCParser
import TLCSyntax
import TLAPlusSyntax

private struct Failure: Error, CustomStringConvertible {
  let description: String
  init(_ message: String) { description = message }
}

private final class Audit: TLCSyntaxVisitor {
  var directives: [SyntaxIdentifier] = []
  var bindings: [SyntaxIdentifier] = []
  var values: [ConfigValueSyntax] = []
  var exits: [SyntaxIdentifier] = []
  var bytes: [UInt8] = []

  override func visit(_ node: DirectiveSyntax) -> SyntaxVisitorContinueKind {
    directives.append(node.id)
    return .visitChildren
  }

  override func visit(_ node: ConstantBindingSyntax) -> SyntaxVisitorContinueKind {
    bindings.append(node.id)
    return .visitChildren
  }

  override func visit(_ node: ConfigValueSyntax) -> SyntaxVisitorContinueKind {
    values.append(node)
    return .visitChildren
  }

  override func visitPost(_ node: ConfigValueSyntax) { exits.append(node.id) }

  override func visit(_ token: TokenSyntax) -> SyntaxVisitorContinueKind {
    bytes += token.leadingTrivia
    bytes += token.spelling
    return .visitChildren
  }
}

private func check(_ input: [UInt8]) throws -> (directives: Int, bindings: Int, values: Int, edited: Bool) {
  let tree = TLCParser.Parser.parse(source: input)
  guard tree.syntaxTextBytes == input else { throw Failure("Source bytes changed") }
  if let issue = tree.diagnostics.first { throw Failure("\(issue.code) at \(issue.range)") }
  let audit = Audit()
  audit.walk(tree)
  let ids = audit.values.map(\.id)
  guard audit.bytes == input, audit.directives == tree.directives.map(\.id),
    audit.bindings == tree.directives.flatMap(\.bindings).map(\.id),
    Set(ids).count == ids.count, audit.exits.count == ids.count, Set(audit.exits) == Set(ids)
  else { throw Failure("Traversal did not reproduce typed occurrences and source bytes") }

  guard let value = audit.values.first(where: { $0.elements.isEmpty && !$0.trimmedDescription.hasPrefix("{") }) else {
    return (audit.directives.count, audit.bindings.count, ids.count, false)
  }
  let replacement: ConfigValueSyntax
  switch value.trimmedDescription {
  case "TRUE": replacement = ConfigValueSyntax(boolean: false)
  case "FALSE": replacement = ConfigValueSyntax(boolean: true)
  case "ConfigEdit": replacement = try ConfigValueSyntax(identifier: IdentifierSyntax(validating: "ConfigEdit2"))
  default: replacement = try ConfigValueSyntax(identifier: IdentifierSyntax(validating: "ConfigEdit"))
  }
  let start = value.trimmedRange.lowerBound.utf8Offset
  let end = value.trimmedRange.upperBound.utf8Offset
  var expected = input
  expected.replaceSubrange(start..<end, with: replacement.syntaxTextBytes)
  let edited = try tree.replacing(value.id, with: replacement)
  let reread = TLCParser.Parser.parse(source: edited.syntaxTextBytes)
  let changed = Audit()
  changed.walk(reread)
  guard edited.syntaxTextBytes == expected, expected != input, edited.node(at: value.id) == nil,
    reread.diagnostics.isEmpty, changed.bytes == expected,
    reread.directives.map(\.keyword.text) == tree.directives.map(\.keyword.text),
    changed.values.contains(where: {
      $0.trimmedRange.lowerBound.utf8Offset == start && $0.trimmedDescription == replacement.trimmedDescription
    })
  else { throw Failure("Replacement did not round-trip at byte \(start)") }
  return (audit.directives.count, audit.bindings.count, ids.count, true)
}

private func run() throws {
  let arguments = Array(CommandLine.arguments.dropFirst())
  guard !arguments.isEmpty else { throw Failure("Pass configuration file paths") }
  var failures = 0
  var edits = 0
  var directives = 0
  var bindings = 0
  var values = 0
  for path in arguments {
    do {
      let result = try check(Array(Data(contentsOf: URL(fileURLWithPath: path))))
      directives += result.directives
      bindings += result.bindings
      values += result.values
      if result.edited { edits += 1 }
    } catch {
      failures += 1
      print("\(path) \(error)")
    }
  }
  print("Configurations \(arguments.count - failures)/\(arguments.count), directives \(directives), bindings \(bindings), values \(values), edits \(edits)")
  if failures != 0 { throw Failure("\(failures) configurations failed") }
}

do {
  try run()
} catch {
  print(error)
  exit(1)
}
