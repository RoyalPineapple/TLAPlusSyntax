import Foundation
import TLAPlusSyntax

/// Nodes and field names shared by the RFC corpus and the two comparison paths.
func project(_ node: Syntax) throws -> String {
  let children = node.children(viewMode: .sourceAccurate)
  switch node.kind {
  case .sourceFile:
    return try tree("source_file", children.map(project))
  case .module:
    guard let module = ModuleSyntax(node) else {
      throw ConformanceError("Invalid module layout")
    }
    return try projectModule(module)
  case .expression(.reference):
    return "(identifier_ref)"
  case .expression(.integer):
    return "(nat_number)"
  case .expression(.stringLiteral):
    return "(string)"
  case .expression(.booleanLiteral):
    guard node.is(BooleanLiteralExprSyntax.self) else {
      throw ConformanceError("Invalid boolean literal layout")
    }
    return "(boolean)"
  case .expression(.labeled):
    guard let labeled = LabeledExprSyntax(node), labeled.label.tokenKind == .identifier else {
      throw ConformanceError("Invalid labeled expression layout")
    }
    return try tree("label", ["(identifier)", "(label_as)", project(Syntax(labeled.body))])
  case .expression(.setEnumeration):
    guard let enumeration = SetEnumerationExprSyntax(node) else {
      throw ConformanceError("Invalid set enumeration layout")
    }
    return try tree("finite_set_literal", enumeration.elements.map { try project(Syntax($0)) })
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
    let operation = try projectBoundOperator(application)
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
  case .expression(.subexpressionIndex), .expression(.subexpressionApplication):
    let (base, navigation) = try projectSubexpressionNavigation(node)
    return try tree("subexpression", [projectQualifiedPrefix(base), navigation])
  case .expression(.letIn):
    guard let letIn = LetInExprSyntax(node) else {
      throw ConformanceError("Invalid LET expression layout")
    }
    let definitions = try letIn.definitions.map {
      "definitions: " + (try projectDefinition($0))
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
    return try tree("except_update_fn_appl", index.indices.map { try project(Syntax($0)) })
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

private func projectModule(_ module: ModuleSyntax) throws -> String {
  let declarations = try module.declarations.map { declaration in
    switch declaration {
    case .module(let nested):
      return try projectModule(nested)
    case .extends(let item):
      return tree("extends", item.names.map { _ in "(identifier_ref)" })
    case .variables(let item):
      return tree("variable_declaration", item.names.map { _ in "(identifier)" })
    case .constants(let item):
      return tree("constant_declaration", item.names.map { _ in "(identifier)" })
    case .definition(let item):
      return try projectDefinition(item)
    case .theorem(let item):
      return try tree("theorem", [
        "name: (identifier)", "(def_eq)", "statement: " + project(Syntax(item.statement)),
      ])
    case .assumption(let item):
      let name = item.name == nil ? [] : ["name: (identifier)", "(def_eq)"]
      return try tree("assumption", name + [project(Syntax(item.statement))])
    case .prefixDefinition, .postfixDefinition, .infixDefinition, .function, .instance, .unnamedInstance, .separator, .local, .recursive, .useOrHide:
      throw ConformanceError("Missing native projection for a declaration in \(module.name.text)")
    }
  }
  return tree("module", [
    "(header_line)", "name: (identifier)", "(header_line)",
  ] + declarations + ["(double_line)"])
}

private func projectDefinition(_ item: OperatorDeclSyntax) throws -> String {
  try tree("operator_definition", [
    "name: (identifier)", "(def_eq)", "definition: " + project(Syntax(item.body)),
  ])
}

private func projectQualifiedReference(_ node: Syntax, operation: String) throws -> String {
  guard let qualified = node.as(QualifiedReferenceExprSyntax.self) else {
    throw ConformanceError("Invalid qualified reference layout")
  }
  return try tree("prefixed_op", ["prefix: " + projectQualifiedPrefix(qualified.qualifier), "op: " + operation])
}

private func projectQualifiedPrefix(_ qualifier: Syntax) throws -> String {
  let identifier = "(subexpr_component (identifier_ref))"
  var current = qualifier
  var components: [String] = []
  while true {
    if current.kind == .token(.identifier) || current.kind == .expression(.reference) {
      components.append(identifier)
      return tree("subexpr_prefix", Array(components.reversed()))
    } else if let qualified = current.as(QualifiedReferenceExprSyntax.self) {
      components.append(identifier)
      current = qualified.qualifier
    } else if let application = current.as(OperatorApplicationExprSyntax.self) {
      components.append(try tree("subexpr_component", [projectBoundOperator(application)]))
      // The bound operator already includes its own name. Only its prefix remains.
      guard let base = application.base.as(QualifiedReferenceExprSyntax.self) else {
        return tree("subexpr_prefix", Array(components.reversed()))
      }
      current = base.qualifier
    } else {
      let (base, navigation) = try projectSubexpressionNavigation(current)
      components.append(navigation)
      current = base
    }
  }
}

private func projectSubexpressionNavigation(_ node: Syntax) throws -> (Syntax, String) {
  if let selection = node.as(SubexpressionIndexExprSyntax.self) {
    return (Syntax(selection.base), "(subexpr_tree_nav (child_id))")
  }
  if let selection = node.as(SubexpressionApplicationExprSyntax.self) {
    let arguments = try selection.arguments.map { try project(Syntax($0)) }
    return (Syntax(selection.base), tree("subexpr_tree_nav", [tree("operator_args", arguments)]))
  }
  throw ConformanceError("Invalid subexpression selector layout")
}

private func projectBoundOperator(_ application: OperatorApplicationExprSyntax) throws -> String {
  let arguments = try application.arguments.map { "parameter: " + (try project(Syntax($0))) }
  return tree("bound_op", ["name: (identifier_ref)"] + arguments)
}

private func symbol(_ op: ExprSyntax.PrefixOperator) -> String {
  switch op {
  case .negative: "negative"
  case .unchanged: "unchanged"
  case .enabled: "enabled"
  case .subset: "subset"
  case .union: "union"
  case .domain: "domain"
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
  case .assignment: "assign"
  case .bnfRule: "bnf_rule"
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
