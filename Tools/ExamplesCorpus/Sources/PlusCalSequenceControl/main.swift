import Foundation
import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax

private struct ControlError: Error, CustomStringConvertible {
  let description: String
  init(_ description: String) { self.description = description }
}

private final class StatementVisitor: SyntaxVisitor {
  var ids: [SyntaxIdentifier] = []

  override func visit(_ node: ExprSyntax) -> SyntaxVisitorContinueKind {
    if node.parent?.kind == .plusCalAssignmentStmt || node.parent?.kind == .plusCalGuardStmt {
      ids.append(node.id)
    }
    return .visitChildren
  }
}

/// Physical anchors in the pinned files, independent of the parser and its ranges.
private enum Fixture: String {
  case increase = "AddTwo.tla", highest = "FindHighest.tla", consensus = "Consensus.tla"

  var name: String {
    switch self {
    case .increase: "Increase"
    case .highest: "Highest"
    case .consensus: "Consensus"
    }
  }

  var anchor: (prefix: String, expression: String) {
    switch self {
    case .increase: ("x := ", "x + 2")
    case .highest: ("i := ", "i + 1")
    case .consensus: ("when ", "chosen = {}")
    }
  }

  var replacement: ExprSyntax {
    get throws {
      switch self {
      case .increase: return .parentheses(.add(.reference(try IdentifierSyntax(validating: "x")), .integer(2)))
      case .highest: return .parentheses(.add(.reference(try IdentifierSyntax(validating: "i")), .integer(1)))
      case .consensus:
        let chosen = try IdentifierSyntax(validating: "chosen")
        return .parentheses(.equal(.reference(chosen), SetEnumerationExprSyntax(elements: []).expression))
      }
    }
  }

  func parse(_ data: Data, edited: Bool) throws -> (PlusCalSyntax.SourceFileSyntax, ExprSyntax, Range<Int>) {
    let spelling = edited ? "(\(anchor.expression))" : anchor.expression
    guard let marker = data.range(of: Data("--algorithm \(name) {".utf8)),
      let opener = data.range(of: Data("(*".utf8), options: .backwards, in: 0..<marker.lowerBound),
      let closer = data.range(of: Data("*)".utf8), in: marker.upperBound..<data.count),
      let site = data.range(of: Data((anchor.prefix + spelling).utf8), in: marker.upperBound..<closer.lowerBound)
    else { throw ControlError("Missing physical anchors in \(rawValue)") }
    let region = opener.lowerBound..<closer.upperBound
    let range = (site.lowerBound + anchor.prefix.utf8.count)..<site.upperBound
    let bytes = Array(data)
    let strict = Parser.parse(source: bytes)
    let file: PlusCalSyntax.SourceFileSyntax
    if self == .consensus {
      guard strict.diagnostics.first?.code == "plusCal.trailingAlgorithmSource",
        let boundary = data.range(of: Data("\n}\n\nThe PlusCal translator".utf8), in: site.upperBound..<closer.lowerBound)
      else { throw ControlError("Missing independent Consensus prose boundary") }
      file = Parser.parseDocument(source: bytes, algorithmEnd: AbsolutePosition(utf8Offset: boundary.lowerBound + 2))
    } else {
      file = strict
    }
    let algorithm = try file.requireSingleCompleteAlgorithm()
    guard file.syntaxTextBytes == bytes, algorithm.name.text == name, file.algorithmRange == region,
      bytes[region].elementsEqual(algorithm.syntaxTextBytes), file.translationRange != nil
    else { throw ControlError("Physical comment, translation or file bytes differ for \(name)") }
    var offset = region.lowerBound
    for token in algorithm.tokens() {
      guard token.position.utf8Offset == offset,
        bytes[offset..<token.endPosition.utf8Offset].elementsEqual(token.leadingTrivia + token.spelling)
      else { throw ControlError("Incorrect token position or trivia at \(offset)") }
      offset = token.endPosition.utf8Offset
    }
    guard offset == region.upperBound else { throw ControlError("Incomplete token coverage") }

    let target: ExprSyntax
    let expectedIDs: [SyntaxIdentifier]
    if self == .consensus {
      guard let macros = algorithm.macros, macros.count == 1, macros[0].name.text == "Choose",
        macros[0].parameters.isEmpty, macros[0].statements.count == 2,
        case .guardStatement(let condition) = macros[0].statements[0], condition.keyword.text == "when",
        case .with(let binding) = macros[0].statements[1], binding.name.text == "v",
        binding.bindingOperator.text == #"\in"#, binding.domain.trimmedDescription == "Value",
        binding.statements.count == 1, case .assignment(let write) = binding.statements[0],
        write.target.text == "chosen", write.value.trimmedDescription == "{v}",
        algorithm.loop.statements.count == 1, case .macroCall(let call) = algorithm.loop.statements[0],
        call.name.text == "Choose", call.arguments.isEmpty, call.nameToken.id != macros[0].nameToken.id
      else { throw ControlError("Expected Choose declaration, guard, binding, assignment and call") }
      target = condition.condition
      expectedIDs = [target.id, write.value.id]
    } else {
      let assignments = algorithm.loop.assignments
      guard assignments.map(\.target.text) == (self == .highest ? ["h", "i"] : ["x"]),
        let last = assignments.last
      else { throw ControlError("Unexpected assignment list for \(name)") }
      target = last.value
      expectedIDs = assignments.map(\.value.id)
    }
    let visitor = StatementVisitor()
    visitor.walk(algorithm)
    guard visitor.ids == expectedIDs, Set(expectedIDs).count == expectedIDs.count,
      algorithm.root.node(at: target.id) == Syntax(target), target.trimmedDescription == spelling,
      target.trimmedRange.lowerBound.utf8Offset == range.lowerBound,
      target.trimmedRange.upperBound.utf8Offset == range.upperBound,
      target.expressionKind == (edited ? .parentheses : .infix(self == .consensus ? .equal : .add)),
      !edited || target.operands.first?.trimmedDescription == anchor.expression
    else { throw ControlError("Unexpected traversal, range or expression for \(name)") }
    return (file, target, range)
  }

  func edit(_ file: PlusCalSyntax.SourceFileSyntax, at id: SyntaxIdentifier) throws -> PlusCalSyntax.SourceFileSyntax {
    if self == .consensus { return try file.replacingGuardCondition(id, with: replacement) }
    return try file.replacingAssignmentValue(id, with: replacement)
  }
}

@main struct PlusCalSequenceControl {
  static func main() throws {
    guard CommandLine.arguments.count == 3 else {
      throw ControlError("usage: PlusCalSequenceControl source.tla edited/source.tla")
    }
    let input = URL(fileURLWithPath: CommandLine.arguments[1])
    let output = URL(fileURLWithPath: CommandLine.arguments[2])
    guard let fixture = Fixture(rawValue: input.lastPathComponent) else { throw ControlError("Unknown fixture") }
    let data = try Data(contentsOf: input)
    let (file, target, range) = try fixture.parse(data, edited: false)
    let edited = try fixture.edit(file, at: target.id)
    var expected = data
    expected.replaceSubrange(range, with: "(\(fixture.anchor.expression))".utf8)
    guard edited.syntaxTextBytes.elementsEqual(expected), edited.translationStatus == .stale,
      let before = file.translationRange, let after = edited.translationRange,
      data[before].elementsEqual(edited.syntaxTextBytes[after])
    else { throw ControlError("Edit changed unrelated bytes or failed to retain the stale translation") }
    do {
      _ = try fixture.edit(edited, at: target.id)
      throw ControlError("Previous occurrence ID remained valid after edit")
    } catch SyntaxError.staleOccurrence {}
    let bytes = Data(edited.syntaxTextBytes)
    _ = try fixture.parse(bytes, edited: true)
    try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
    try bytes.write(to: output, options: .withoutOverwriting)
    print("Verified \(fixture.name) physical range, traversal, edit, stale ID, reparse and retained translation")
  }
}
