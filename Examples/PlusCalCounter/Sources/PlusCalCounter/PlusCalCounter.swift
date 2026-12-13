import Foundation
import PlusCalParser
import PlusCalSyntax
import TLAPlusParser
import TLAPlusSyntax

private struct CounterError: Error, CustomStringConvertible {
  let description: String

  init(_ description: String) {
    self.description = description
  }
}

private struct Inspection: Encodable {
  struct Diagnostic: Encodable {
    let code: String
    let range: [Int]
  }

  let dialect: String?
  let fair: Bool?
  let body: String?
  let algorithmName: String?
  let label: String?
  let translationStatus: String
  let diagnostics: [Diagnostic]
}

@main
struct PlusCalCounter {
  static func main() {
    do {
      try run(Array(CommandLine.arguments.dropFirst()))
    } catch {
      FileHandle.standardError.write(Data("PlusCalCounter: \(error)\n".utf8))
      exit(EXIT_FAILURE)
    }
  }

  private static func run(_ arguments: [String]) throws {
    switch arguments.first {
    case "construct" where arguments.count == 2:
      try construct(at: url(arguments[1]))
    case "inspect" where arguments.count == 2:
      try inspect(at: url(arguments[1]))
    case "rename-label" where arguments.count == 3:
      try renameLabel(in: url(arguments[1]), output: url(arguments[2]))
    default:
      throw CounterError(
        "Usage: PlusCalCounter construct output.tla | inspect input.tla | rename-label input.tla output.tla"
      )
    }
  }

  private static func url(_ path: String) -> URL {
    URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath()
  }

  private static func construct(at output: URL) throws {
    let name = try IdentifierSyntax(validating: "CounterPCal")
    let count = try IdentifierSyntax(validating: "count")
    let label = try IdentifierSyntax(validating: "Advance")
    let read = ExprSyntax.reference(count)
    let loop = WhileStmtSyntax(
      condition: .lessThan(read, .integer(3)),
      assignment: AssignmentStmtSyntax(target: count, value: .add(read, .integer(1)))
    )
    let start = LabeledStmtSyntax(label: label, statement: .whileLoop(loop))
    let algorithm = try AlgorithmSyntax(
      name: name,
      variable: VariableDeclSyntax(name: count, initialValue: .integer(0)),
      statements: [.labeled(start)]
    )
    let module = try ModuleSyntax(name: name.text) { try ExtendsDeclSyntax("Naturals") }
    let source = algorithm.embedded(in: module).syntaxTextBytes
    let file = PlusCalParser.Parser.parse(source: source)
    guard file.syntaxTextBytes == source, file.translationStatus == .absent else {
      throw CounterError("The constructed overlay must round-trip with an absent translation")
    }
    _ = try verify(try file.requireSingleCompleteAlgorithm(), in: source, label: label.text)
    try Data(file.syntaxTextBytes).write(to: output, options: .atomic)
  }

  private static func inspect(at input: URL) throws {
    let source = Array(try Data(contentsOf: input))
    let file = PlusCalParser.Parser.parse(source: source)
    guard file.syntaxTextBytes == source else {
      throw CounterError("The overlay changed input bytes during parsing")
    }
    let algorithm = try? file.requireSingleCompleteAlgorithm()
    let statements = algorithm?.statements
    let sole = statements.flatMap { $0.count == 1 ? $0.first : nil }
    let labeled = sole?.as(LabeledStmtSyntax.self)
    var label = algorithm?.loop == nil ? nil : labeled?.label.text
    var body: String?
    if algorithm?.variable == nil, let statement = labeled?.statement ?? sole {
      switch statement {
      case .skip:
        label = labeled?.label.text
        body = "skip"
      case .whileLoop(let loop):
        if loop.statements.count == 1, case .skip = loop.statements[0] {
          body = "while " + loop.condition.trimmedDescription + " do skip"
        }
      default: break
      }
    }
    if algorithm?.name.text == "CounterPCal", label == nil {
      throw CounterError("The Counter loop must have a label")
    }
    if let label, file.translationRange != nil {
      let translated = TLAPlusParser.Parser.parse(source: source)
      let module = try translated.requireSingleCompleteModule()
      let definitions = module.operatorDeclarations
      guard module.syntaxTextBytes == source,
        definitions.map(\.name.text) == [
          "vars", "Init", label, "Terminating", "Next", "Spec", "Termination",
        ],
        let action = definitions[2].body.as(JunctionListExprSyntax.self),
        action.junction == .and, action.elements.count == 2,
        let branch = action.elements[1].as(IfThenElseExprSyntax.self),
        branch.condition.expressionKind == .infix(.lessThan),
        branch.thenExpression.as(JunctionListExprSyntax.self)?.elements.count == 2,
        branch.elseExpression.as(JunctionListExprSyntax.self)?.elements.count == 2,
        definitions[4].body.expressionKind == .infix(.or),
        definitions[6].body.expressionKind == .prefix(.eventually)
      else { throw CounterError("Unexpected translated TLA+ action or control structure") }
    }
    let report = Inspection(
      dialect: algorithm.map { $0.dialect == .p ? "P" : "C" },
      fair: algorithm?.isFair,
      body: body,
      algorithmName: algorithm?.name.text,
      label: label,
      translationStatus: String(describing: file.translationStatus),
      diagnostics: file.diagnostics.map {
        Inspection.Diagnostic(code: $0.code, range: [$0.range.lowerBound, $0.range.upperBound])
      }
    )
    try FileHandle.standardOutput.write(contentsOf: JSONEncoder().encode(report))
  }

  private static func renameLabel(in input: URL, output: URL) throws {
    guard input != output else { throw CounterError("Input and output paths must be distinct") }
    let source = Array(try Data(contentsOf: input))
    let file = PlusCalParser.Parser.parse(source: source)
    let algorithm = try file.requireSingleCompleteAlgorithm()
    guard file.syntaxTextBytes == source, file.translationStatus == .unverified,
      let translation = file.translationRange
    else {
      throw CounterError("The input must retain an unverified existing translation")
    }
    let originalLabel = try verify(algorithm, in: source, label: "Advance")
    let label = try IdentifierSyntax(validating: "Step")
    let changed = try file.replacingLabel(originalLabel.id, with: label)
    let edited = changed.syntaxTextBytes
    guard changed.translationStatus == .stale, let changedTranslation = changed.translationRange,
      translation.lowerBound >= 0, translation.upperBound <= source.count,
      changedTranslation.lowerBound >= 0, changedTranslation.upperBound <= edited.count,
      edited[changedTranslation].elementsEqual(source[translation])
    else {
      throw CounterError("The edited overlay must retain the previous translation and mark it stale")
    }
    _ = try verify(try changed.requireSingleCompleteAlgorithm(), in: edited, label: label.text)
    try Data(edited).write(to: output, options: .atomic)
    print("translation stale")
  }

  private static func verify(_ algorithm: AlgorithmSyntax, in source: [UInt8], label: String) throws -> TokenSyntax {
    guard let variable = algorithm.variable, let loop = algorithm.loop, algorithm.name.text == "CounterPCal", variable.name.text == "count",
      variable.initialValue?.as(IntegerLiteralExprSyntax.self)?.literal.text == "0",
      let start = algorithm.statements?.first?.as(LabeledStmtSyntax.self), start.label.text == label,
      let assignment = loop.statements.compactMap({ $0.as(AssignmentStmtSyntax.self) }).first,
      assignment.target.text == "count",
      let condition = loop.condition.as(InfixOperatorExprSyntax.self), condition.operator.text == "<",
      condition.leftOperand.tokens().map(\.text) == ["count"],
      condition.rightOperand.as(IntegerLiteralExprSyntax.self)?.literal.text == "3",
      let addition = assignment.value.as(InfixOperatorExprSyntax.self), addition.operator.text == "+",
      addition.leftOperand.tokens().map(\.text) == ["count"],
      addition.rightOperand.as(IntegerLiteralExprSyntax.self)?.literal.text == "1"
    else {
      throw CounterError("The overlay does not describe the expected Counter loop and assignment")
    }
    let commentRange = algorithm.range.lowerBound.utf8Offset..<algorithm.range.upperBound.utf8Offset
    let labelToken = start.labelToken
    let tokenRange = labelToken.trimmedRange
    let labelRange = tokenRange.lowerBound.utf8Offset..<tokenRange.upperBound.utf8Offset
    guard commentRange.lowerBound >= 0, commentRange.upperBound <= source.count,
      commentRange.lowerBound <= labelRange.lowerBound, labelRange.upperBound <= commentRange.upperBound,
      source[commentRange].elementsEqual(algorithm.syntaxTextBytes), source[labelRange].elementsEqual(label.utf8)
    else {
      throw CounterError("The comment and label ranges must use the original file's UTF-8 positions")
    }
    return labelToken
  }
}
