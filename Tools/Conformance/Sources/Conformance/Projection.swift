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
  case .expression(.previousValue):
    return "(prev_func_val)"
  case .expression(.parentheses):
    return try tree("parentheses", [project(children[1])])
  case .expression(.prime):
    return try tree("bound_postfix_op", ["lhs: " + project(children[0]), "symbol: (prime)"])
  case .expression(.prefix(let op)):
    guard let prefix = PrefixOperatorExprSyntax(node) else {
      throw ConformanceError("Invalid prefix expression layout")
    }
    return try tree("bound_prefix_op", ["symbol: (\(symbol(op)))", "rhs: " + project(Syntax(prefix.operand))])
  case .expression(.functionEvaluation):
    guard let application = FunctionEvaluationExprSyntax(node) else {
      throw ConformanceError("Invalid function evaluation layout")
    }
    return try tree("function_evaluation", ([application.base] + application.arguments).map { try project(Syntax($0)) })
  case .expression(.operatorApplication):
    guard let application = OperatorApplicationExprSyntax(node) else {
      throw ConformanceError("Invalid operator application layout")
    }
    let arguments = try application.arguments.map { "parameter: " + (try project(Syntax($0))) }
    let operation = tree("bound_op", ["name: (identifier_ref)"] + arguments)
    switch application.base.expressionKind {
    case .reference:
      return operation
    case .qualifiedReference:
      return try projectQualifiedReference(Syntax(application.base), operation: operation)
    default:
      throw ConformanceError("Invalid operator application base \(application.base.expressionKind)")
    }
  case .expression(.qualifiedReference):
    return try projectQualifiedReference(node, operation: "(identifier_ref)")
  case .expression(.letIn):
    guard let letIn = LetInExprSyntax(node) else {
      throw ConformanceError("Invalid LET expression layout")
    }
    let definitions = try children.filter { $0.kind == .operatorDeclaration }.map {
      "definitions: " + (try project($0))
    }
    return try tree("let_in", definitions + ["expression: " + project(Syntax(letIn.body))])
  case .expression(.except):
    guard let except = ExceptExprSyntax(node) else {
      throw ConformanceError("Invalid EXCEPT expression layout")
    }
    return try tree("except", ["expr_to_update: " + project(Syntax(except.base))]
      + except.updates.map { try project(Syntax($0)) })
  case .exceptUpdate:
    guard let update = ExceptUpdateSyntax(node) else {
      throw ConformanceError("Invalid EXCEPT update layout")
    }
    return try tree("except_update", [
      "update_specifier: " + project(Syntax(update.path)),
      "new_val: " + project(Syntax(update.value)),
    ])
  case .exceptPath:
    guard let path = ExceptPathSyntax(node) else {
      throw ConformanceError("Invalid EXCEPT path layout")
    }
    return try tree("except_update_specifier", path.components.map(project))
  case .exceptIndex:
    guard let index = ExceptIndexSyntax(node) else {
      throw ConformanceError("Invalid EXCEPT index layout")
    }
    return try tree("except_update_fn_appl", [project(Syntax(index.index))])
  case .exceptField:
    guard node.is(ExceptFieldSyntax.self) else {
      throw ConformanceError("Invalid EXCEPT field layout")
    }
    return "(except_update_record_field (identifier_ref))"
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

private func projectQualifiedReference(_ node: Syntax, operation: String) throws -> String {
  let names = node.tokens(viewMode: .sourceAccurate).filter { $0.tokenKind == .identifier }
  guard names.count >= 2 else { throw ConformanceError("Invalid qualified reference layout") }
  let components = names.dropLast().map { _ in "(subexpr_component (identifier_ref))" }
  return tree("prefixed_op", ["prefix: " + tree("subexpr_prefix", components), "op: " + operation])
}

private func symbol(_ op: ExprSyntax.PrefixOperator) -> String {
  switch op {
  case .negative: "negative"
  case .unchanged: "unchanged"
  case .eventually: "eventually"
  case .always: "always"
  case .not: "lnot"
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
