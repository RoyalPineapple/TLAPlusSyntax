import TLAPlusSyntax

let count = try IdentifierSyntax(validating: "count")
let value = ExprSyntax.reference(count)
let limit = ExprSyntax.integer(3)

let counter = try ModuleSyntax(name: "Counter") {
  try ExtendsDeclSyntax("Naturals")
  try VariablesDeclSyntax([count])
  try OperatorDeclSyntax("Init", body: .equal(value, .integer(0)))
  try OperatorDeclSyntax(
    "Next",
    body: .conjunction([
      .lessThan(value, limit),
      .equal(.prime(value), .add(value, .integer(1))),
    ])
  )
  try OperatorDeclSyntax("TypeOK", body: .member(value, .range(.integer(0), limit)))
}

precondition(counter.operatorDeclarations.map(\.name.text) == ["Init", "Next", "TypeOK"])

final class GuardFinder: SyntaxVisitor {
  var bounds: [IntegerLiteralExprSyntax] = []

  override func visit(_ node: InfixOperatorExprSyntax) -> SyntaxVisitorContinueKind {
    if node.operator.text == "<", let bound = node.rightOperand.as(IntegerLiteralExprSyntax.self) {
      bounds.append(bound)
    }
    return .visitChildren
  }
}

switch Array(CommandLine.arguments.dropFirst()) {
case ["--abstract"]:
  print(try refinementModules(shifted: false).abstract, terminator: "")
case ["--concrete"]:
  print(try refinementModules(shifted: false).concrete, terminator: "")
case ["--shifted"]:
  print(try refinementModules(shifted: true).concrete, terminator: "")
case ["--change-guard"]:
  let visitor = GuardFinder(viewMode: .sourceAccurate)
  visitor.walk(counter)
  precondition(visitor.bounds.count == 1)
  let guardBound = visitor.bounds[0]
  let changed = try counter.replacing(guardBound.id, with: .integer(4))
  print(changed, terminator: "")
case []:
  print(counter, terminator: "")
default:
  fatalError("Unknown Counter argument")
}
