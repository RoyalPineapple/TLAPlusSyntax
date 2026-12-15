// Reads the Counter specification that Examples/Counter prints, finds the
// guard bound with a SyntaxVisitor, changes it with a SyntaxRewriter, and
// checks that the edit touches only the bound's bytes.
//
//   Reader input.tla original-output.tla edited-output.tla
//   Reader --refinement AbstractCounter.tla ConcreteCounter.tla output-directory

import Foundation
import TLAPlusDiagnostics
import TLAPlusParser
import TLAPlusParserDiagnostics
import TLAPlusSyntax

struct ReaderError: Error, CustomStringConvertible {
  let description: String

  init(_ description: String) {
    self.description = description
  }
}

/// Parses `source` and requires a module named `name` with no diagnostics.
func parseModule(_ source: [UInt8], named name: String) throws -> SourceFileSyntax {
  let file = source.withUnsafeBufferPointer { Parser.parse(source: $0) }
  let diagnostics = ParseDiagnosticsGenerator.diagnostics(for: file)
  guard diagnostics.isEmpty else {
    throw ReaderError(DiagnosticsFormatter.annotatedSource(tree: file, diags: diagnostics))
  }
  guard file.module.header.name.text == name, file.syntaxTextBytes == source else {
    throw ReaderError("Expected module \(name) with the input's exact bytes")
  }
  return file
}

/// The names of a module's operator definitions, in order.
func definitionNames(_ module: ModuleDeclSyntax) -> [String] {
  module.units.compactMap { unit -> String? in
    guard case .identifier(let signature) = unit.as(OperatorDeclSyntax.self)?.signature else { return nil }
    return signature.name.text
  }
}

/// Finds the bounds of `count < bound` guards.
final class GuardFinder: SyntaxVisitor {
  var bounds: [NumberLiteralExprSyntax] = []

  override func visit(_ node: InfixOperatorExprSyntax) -> SyntaxVisitorContinueKind {
    if node.operator.text == "<", node.leftOperand.trimmedDescription == "count",
      let bound = node.rightOperand.as(NumberLiteralExprSyntax.self)
    {
      bounds.append(bound)
    }
    return .visitChildren
  }
}

/// Replaces one node's integer literal, keeping its trivia.
final class LiteralRewriter: SyntaxRewriter {
  let target: SyntaxIdentifier
  let value: Int

  init(target: SyntaxIdentifier, value: Int) {
    self.target = target
    self.value = value
    super.init(viewMode: .sourceAccurate)
  }

  override func visit(_ node: NumberLiteralExprSyntax) -> ExprSyntax {
    guard node.id == target else { return ExprSyntax(node) }
    return ExprSyntax(node.with(\.literal, node.literal.with(\.tokenKind, .integerLiteral(String(value)))))
  }
}

func readCounter(_ source: [UInt8]) throws -> (file: SourceFileSyntax, guardBound: NumberLiteralExprSyntax) {
  let file = try parseModule(source, named: "Counter")
  guard definitionNames(file.module) == ["Init", "Next", "TypeOK"] else {
    throw ReaderError("Expected Counter with Init, Next and TypeOK definitions")
  }
  let finder = GuardFinder(viewMode: .sourceAccurate)
  finder.walk(file)
  guard finder.bounds.count == 1, let guardBound = finder.bounds.first else {
    throw ReaderError("Expected one count guard")
  }
  return (file, guardBound)
}

func readCounter(input: URL, original: URL, edited: URL) throws {
  let source = Array(try Data(contentsOf: input))
  let (file, guardBound) = try readCounter(source)
  let range = guardBound.literal.trimmedRange
  let offset = range.lowerBound.utf8Offset
  guard guardBound.literal.text == "3", range.length.utf8Length == 1, source[offset] == UInt8(ascii: "3") else {
    throw ReaderError("Expected the guard's 3 at its reported offset")
  }

  let changed = LiteralRewriter(target: guardBound.id, value: 4).rewrite(file)
  let editedBytes = changed.syntaxTextBytes
  var expected = source
  expected[offset] = UInt8(ascii: "4")
  guard editedBytes == expected else {
    throw ReaderError("Replacing the guard changed bytes outside its spelling")
  }
  let (_, newGuard) = try readCounter(editedBytes)
  guard newGuard.literal.text == "4", newGuard.literal.trimmedRange == range else {
    throw ReaderError("The edited module did not reparse with the new guard")
  }

  try Data(source).write(to: original, options: .atomic)
  try Data(editedBytes).write(to: edited, options: .atomic)
  print("Counter guard changed from 3 to 4 at UTF-8 byte \(offset)")
}

/// The replacement for `n` in ConcreteCounter's `INSTANCE AbstractCounter WITH n <- e`.
func substitution(in file: SourceFileSyntax) throws -> ExprSyntax {
  let instances = file.module.units.compactMap { $0.as(ModuleDefinitionDeclSyntax.self) }
  guard instances.count == 1, let instantiation = instances.first?.instantiation,
    instantiation.moduleName.text == "AbstractCounter",
    let substitutions = instantiation.withClause?.substitutions, substitutions.count == 1,
    let binding = substitutions.first, binding.target.text == "n",
    case .expression(let value) = binding.replacement
  else { throw ReaderError("Expected A == INSTANCE AbstractCounter WITH n <- e") }
  return value
}

/// Replaces one expression.
final class ExpressionRewriter: SyntaxRewriter {
  let target: SyntaxIdentifier
  let replacement: ExprSyntax

  init(target: SyntaxIdentifier, replacement: ExprSyntax) {
    self.target = target
    self.replacement = replacement
    super.init(viewMode: .sourceAccurate)
  }

  override func visitAny(_ node: Syntax) -> Syntax? {
    guard node.id == target else { return nil }
    return Syntax(replacement.with(\.leadingTrivia, node.leadingTrivia).with(\.trailingTrivia, node.trailingTrivia))
  }
}

func readRefinement(abstract: URL, concrete: URL, output: URL) throws {
  let specification = try parseModule(Array(try Data(contentsOf: abstract)), named: "AbstractCounter")
  let implementation = try parseModule(Array(try Data(contentsOf: concrete)), named: "ConcreteCounter")
  let value = try substitution(in: implementation)
  guard value.trimmedDescription == "count" else {
    throw ReaderError("Expected the substitution n <- count")
  }
  let shiftedValue = ExprSyntax(
    InfixOperatorExprSyntax(
      leftOperand: value.trimmed,
      operator: .infixOperator("+", leadingTrivia: .space, trailingTrivia: .space),
      rightOperand: NumberLiteralExprSyntax(literal: .integerLiteral("1"))
    )
  )
  let shifted = ExpressionRewriter(target: value.id, replacement: shiftedValue).rewrite(implementation)
    .cast(SourceFileSyntax.self)
  let reparsed = try parseModule(shifted.syntaxTextBytes, named: "ConcreteCounter")
  guard try substitution(in: reparsed).trimmedDescription == "count + 1" else {
    throw ReaderError("The shifted substitution did not reparse")
  }

  for (mode, model) in [("reader-refinement", implementation), ("reader-shifted", shifted)] {
    let directory = output.appendingPathComponent(mode)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    for file in [specification, model] {
      try Data(file.syntaxTextBytes).write(to: directory.appendingPathComponent(file.module.header.name.text + ".tla"))
    }
  }
}

@main
struct Reader {
  static func main() {
    do {
      let arguments = Array(CommandLine.arguments.dropFirst())
      let urls = arguments.map { URL(fileURLWithPath: $0).standardizedFileURL.resolvingSymlinksInPath() }
      if arguments.count == 4, arguments[0] == "--refinement" {
        try readRefinement(abstract: urls[1], concrete: urls[2], output: urls[3])
      } else if arguments.count == 3, Set(urls).count == 3 {
        try readCounter(input: urls[0], original: urls[1], edited: urls[2])
      } else {
        throw ReaderError(
          "Usage: Reader input.tla original-output.tla edited-output.tla\n"
            + "       Reader --refinement AbstractCounter.tla ConcreteCounter.tla output-directory"
        )
      }
    } catch {
      FileHandle.standardError.write(Data("Reader: \(error)\n".utf8))
      exit(EXIT_FAILURE)
    }
  }
}
