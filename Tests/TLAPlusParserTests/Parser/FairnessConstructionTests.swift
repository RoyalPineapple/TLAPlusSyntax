import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func fairnessConstructionPreservesPrefixAndSubscript() throws {
  let vars = try IdentifierSyntax(validating: "vars")
  let next = try IdentifierSyntax(validating: "Next")
  let weak = try FairnessExprSyntax(.weak, frame: .reference(vars), action: .reference(next))
  let strong = try FairnessExprSyntax(.strong, frame: .tuple([.reference(vars)]), action: .reference(next))
  let module = try ModuleSyntax(name: "Progress") {
    try OperatorDeclSyntax("Weak", body: weak.expression)
    try OperatorDeclSyntax("Strong", body: strong.expression)
  }
  let read = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  let fairness = read.operatorDeclarations.compactMap { $0.body.as(FairnessExprSyntax.self) }
  #expect(fairness.map(\.keyword.text) == ["WF_", "SF_"])
  #expect(fairness.map(\.frame.trimmedDescription) == ["vars", "<<vars>>"])
  #expect(fairness.map(\.action.trimmedDescription) == ["Next", "Next"])
  #expect(throws: SyntaxError.reservedIdentifier("WF_vars")) { try IdentifierSyntax(validating: "WF_vars") }
  #expect(throws: SyntaxError.reservedIdentifier("SF_")) { try IdentifierSyntax(validating: "SF_") }
}
