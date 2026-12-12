import Foundation
import TLAPlusParser
import TLAPlusSyntax

private struct ReaderError: Error, CustomStringConvertible {
  let description: String

  init(_ description: String) {
    self.description = description
  }
}

private final class GuardFinder: SyntaxVisitor {
  var bounds: [IntegerLiteralExprSyntax] = []

  override func visit(_ node: InfixOperatorExprSyntax) -> SyntaxVisitorContinueKind {
    if node.operator.text == "<", node.leftOperand.expressionKind == .reference,
      node.leftOperand.tokens().map(\.text) == ["count"],
      let bound = node.rightOperand.as(IntegerLiteralExprSyntax.self)
    {
      bounds.append(bound)
    }
    return .visitChildren
  }
}

private func readCounter(_ source: [UInt8]) throws
  -> (file: SourceFileSyntax, module: ModuleSyntax, guardBound: IntegerLiteralExprSyntax)
{
  let file = Parser.parse(source: source)
  let module: ModuleSyntax
  do {
    module = try file.requireSingleCompleteModule()
  } catch {
    let diagnostics = file.diagnostics.map {
      "\($0.code) at bytes \($0.range.lowerBound)..<\($0.range.upperBound) — \($0.message)"
    }
    throw ReaderError(diagnostics.isEmpty ? String(describing: error) : diagnostics.joined(separator: "\n"))
  }
  guard module.name.text == "Counter",
    module.operatorDeclarations.map(\.name.text) == ["Init", "Next", "TypeOK"]
  else {
    throw ReaderError("Expected Counter with Init, Next and TypeOK definitions")
  }
  let next = module.operatorDeclarations[1].body
  let invariant = module.operatorDeclarations[2].body
  let visitor = GuardFinder(viewMode: .sourceAccurate)
  visitor.walk(next)
  guard visitor.bounds.count == 1, let guardBound = visitor.bounds.first,
    let membership = invariant.as(InfixOperatorExprSyntax.self), membership.operator.text == "\\in",
    membership.leftOperand.tokens().map(\.text) == ["count"],
    let range = membership.rightOperand.as(InfixOperatorExprSyntax.self), range.operator.text == "..",
    range.leftOperand.as(IntegerLiteralExprSyntax.self)?.literal.text == "0",
    let invariantBound = range.rightOperand.as(IntegerLiteralExprSyntax.self),
    invariantBound.literal.text == "3", invariantBound.id != guardBound.id
  else {
    throw ReaderError("Expected one count guard and a separate TypeOK bound of 3")
  }
  return (file, module, guardBound)
}

@main
struct Reader {
  static func main() {
    do {
      try run(Array(CommandLine.arguments.dropFirst()))
    } catch {
      FileHandle.standardError.write(Data("Reader: \(error)\n".utf8))
      exit(EXIT_FAILURE)
    }
  }

  private static func run(_ arguments: [String]) throws {
    if arguments.count == 4, arguments.first == "--refinement" {
      let urls = arguments.dropFirst().map { URL(fileURLWithPath: $0) }
      try readRefinement(abstract: urls[0], concrete: urls[1], output: urls[2])
      return
    }
    guard arguments.count == 3 else {
      throw ReaderError("Usage: Reader input.tla original-output.tla edited-output.tla")
    }
    let paths = arguments.map {
      URL(fileURLWithPath: $0).standardizedFileURL.resolvingSymlinksInPath()
    }
    guard Set(paths).count == 3 else {
      throw ReaderError("Input and output paths must be distinct")
    }
    let source = Array(try Data(contentsOf: paths[0]))
    let (file, module, guardBound) = try readCounter(source)
    let original = file.tokens(viewMode: .sourceAccurate).flatMap { $0.leadingTrivia + $0.spelling }
    let range = guardBound.literal.trimmedRange
    let offset = range.lowerBound.utf8Offset
    guard original == source, file.syntaxTextBytes == source,
      guardBound.literal.text == "3", range.upperBound.utf8Offset == offset + 1,
      original.indices.contains(offset), original[offset] == 51
    else {
      throw ReaderError("Expected exact input bytes with the guard's 3 at its reported offset")
    }

    let changed = try module.replacing(guardBound.id, with: .integer(4))
    let edited = changed.syntaxTextBytes
    var expected = original
    expected[offset] = 52
    guard edited == expected else {
      throw ReaderError("Replacing the guard changed bytes outside its spelling")
    }
    let (_, reparsed, newGuard) = try readCounter(edited)
    guard newGuard.literal.text == "4", newGuard.id != guardBound.id,
      newGuard.literal.trimmedRange == range, reparsed.syntaxTextBytes == edited
    else {
      throw ReaderError("The edited module did not reparse with the new guard")
    }

    try Data(original).write(to: paths[1], options: .atomic)
    try Data(edited).write(to: paths[2], options: .atomic)
    print("Counter guard changed from 3 to 4 at UTF-8 byte \(offset)")
  }
}
