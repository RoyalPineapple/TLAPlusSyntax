import Foundation
import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax

private struct ControlError: Error, CustomStringConvertible {
  let description: String
  init(_ description: String) { self.description = description }
}

private final class AssignmentValueVisitor: SyntaxVisitor {
  var ids: [SyntaxIdentifier] = []

  override func visit(_ node: ExprSyntax) -> SyntaxVisitorContinueKind {
    if node.parent?.kind == .plusCalAssignmentStmt { ids.append(node.id) }
    return .visitChildren
  }
}

@main struct PlusCalSequenceControl {
  static func main() throws {
    guard CommandLine.arguments.count == 3 else {
      throw ControlError("usage: PlusCalSequenceControl FindHighest.tla edited/FindHighest.tla")
    }
    let input = URL(fileURLWithPath: CommandLine.arguments[1])
    let output = URL(fileURLWithPath: CommandLine.arguments[2])
    let bytes = [UInt8](try Data(contentsOf: input))
    let file = Parser.parse(source: bytes)
    let algorithm = try file.requireSingleCompleteAlgorithm()
    guard algorithm.name.text == "Highest", let region = file.algorithmRange,
      bytes[region].elementsEqual(algorithm.syntaxTextBytes)
    else { throw ControlError("Expected the physical Highest algorithm comment") }

    let assignments = Array(algorithm.loop.assignments)
    guard assignments.count == 2, assignments.map(\.target.text) == ["h", "i"],
      assignments[1].value.trimmedDescription == "i + 1",
      assignments[0].id != assignments[1].id,
      algorithm.root.node(at: assignments[1].value.id)?.id == assignments[1].value.id
    else { throw ControlError("Expected two positioned sequential assignments") }

    let visitor = AssignmentValueVisitor()
    visitor.walk(algorithm)
    guard visitor.ids == assignments.map(\.value.id) else {
      throw ControlError("Expression traversal missed or reordered an assignment")
    }

    let secondValue = assignments[1].value
    let replacement = ExprSyntax.parentheses(.add(.reference(assignments[1].target), .integer(1)))
    let edited = try file.replacingAssignmentValue(secondValue.id, with: replacement)
    var expected = bytes
    let range = secondValue.trimmedRange
    expected.replaceSubrange(range.lowerBound.utf8Offset..<range.upperBound.utf8Offset, with: "(i + 1)".utf8)
    guard edited.syntaxTextBytes == expected, edited.translationStatus == .stale else {
      throw ControlError("Edit changed unrelated bytes or failed to mark the translation stale")
    }
    if let before = file.translationRange, let after = edited.translationRange {
      guard bytes[before].elementsEqual(edited.syntaxTextBytes[after]) else {
        throw ControlError("Edit changed retained translation bytes")
      }
    }
    do {
      _ = try edited.replacingAssignmentValue(secondValue.id, with: .integer(2))
      throw ControlError("Previous occurrence ID remained valid after edit")
    } catch SyntaxError.staleOccurrence {}

    let reread = Parser.parse(source: edited.syntaxTextBytes)
    let rereadAlgorithm = try reread.requireSingleCompleteAlgorithm()
    guard rereadAlgorithm.loop.assignments.count == 2,
      rereadAlgorithm.loop.assignments[1].value.trimmedDescription == "(i + 1)"
    else { throw ControlError("Edited algorithm did not reparse with the expected structure") }
    try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(edited.syntaxTextBytes).write(to: output)
    print("Verified Highest source range, traversal, structural edit, stale ID, reparse and retained translation")
  }
}
