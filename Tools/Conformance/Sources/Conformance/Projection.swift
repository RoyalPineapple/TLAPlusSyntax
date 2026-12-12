import Foundation
import TLAPlusSyntax

/// Nodes and field names shared by the RFC corpus and the two comparison paths.
func project(_ node: Syntax) throws -> String {
  let children = node.children(viewMode: .sourceAccurate)
  switch node.kind {
  case .sourceFile:
    return try tree("source_file", children.map(project))
  case .module:
    return try tree("module", [
      "(header_line)", "name: (identifier)", "(header_line)",
    ] + children[4].children(viewMode: .sourceAccurate).map(project) + ["(double_line)"])
  case .extendsDeclaration:
    return tree("extends", children.filter { $0.kind == .token(.identifier) }.map { _ in "(identifier_ref)" })
  case .variablesDeclaration:
    return tree(
      "variable_declaration",
      children.filter { $0.kind == .token(.identifier) }.map { _ in "(identifier)" }
    )
  case .operatorDeclaration:
    return try tree("operator_definition", [
      "name: (identifier)", "(def_eq)", "definition: " + project(children[2]),
    ])
  case .expression(.reference):
    return "(identifier_ref)"
  case .expression(.integer):
    return "(nat_number)"
  case .expression(.stringLiteral):
    return "(string)"
  case .expression(.parentheses):
    return try tree("parentheses", [project(children[1])])
  case .expression(.prime):
    return try tree("bound_postfix_op", ["lhs: " + project(children[0]), "symbol: (prime)"])
  case .expression(.junctionList(let op)):
    let kind = op == .and ? "conj" : "disj"
    return try tree(kind + "_list", stride(from: 0, to: children.count, by: 2).map { index in
      try tree(kind + "_item", ["(bullet_" + kind + ")", project(children[index + 1])])
    })
  case .expression(.infix(let op)):
    return try tree("bound_infix_op", [
      "lhs: " + project(children[0]), "symbol: (\(symbol(op)))", "rhs: " + project(children[2]),
    ])
  default:
    throw ConformanceError("Missing native projection for \(node.kind)")
  }
}

private func symbol(_ op: ExprSyntax.Operator) -> String {
  switch op {
  case .add: "plus"
  case .subtract: "minus"
  case .multiply: "mul"
  case .equal: "eq"
  case .lessThan: "lt"
  case .member: "in"
  case .range: "dots_2"
  case .and: "land"
  case .or: "lor"
  default: "unmapped_operator"
  }
}

func tree(_ kind: String, _ children: [String] = []) -> String {
  "(" + ([kind] + children).joined(separator: " ") + ")"
}

/// Older RFC files omit some labels. Require each field named by the expected tree.
func matches(actual: String, expected: String) -> Bool {
  func parts(_ value: String) -> [Substring] {
    value.replacingOccurrences(of: "(", with: " ( ").replacingOccurrences(of: ")", with: " ) ")
      .split(whereSeparator: \.isWhitespace)
  }
  var remaining = parts(actual)[...]
  for part in parts(expected) {
    if !part.hasSuffix(":"), remaining.first?.hasSuffix(":") == true {
      remaining = remaining.dropFirst()
    }
    guard remaining.first == part else { return false }
    remaining = remaining.dropFirst()
  }
  return remaining.isEmpty
}
