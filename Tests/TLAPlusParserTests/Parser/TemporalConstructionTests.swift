import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func temporalConstructionRetainsActionAndRejectsBoundedNames() throws {
  let x = try IdentifierSyntax(validating: "x")
  let predicate = ExprSyntax.equal(.prime(.reference(x)), .reference(x))
  let action = try ActionFrameExprSyntax(action: predicate, frame: .reference(x), allowsStuttering: false)
  let binding = try QuantifierBindingSyntax(names: [x])
  let temporal = try QuantifiedExprSyntax(.temporalExistential, bindings: [binding], body: action.expression)
  let module = try ModuleSyntax(name: "Hide") {
    try OperatorDeclSyntax("Spec", body: temporal.expression)
  }
  let read = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  let quantifier = try #require(read.operatorDeclarations.first?.body.as(QuantifiedExprSyntax.self))
  #expect(quantifier.quantifier.text == #"\EE"#)
  #expect(quantifier.body.as(ActionFrameExprSyntax.self)?.allowsStuttering == false)
  let bounded = try QuantifierBindingSyntax(names: [x], domain: .integer(1))
  #expect(throws: SyntaxError.invalidQuantifierBindings) {
    try QuantifiedExprSyntax(.temporalUniversal, bindings: [bounded], body: .boolean(true))
  }
}

@Test func insertingAtEndRetainsOriginalMemberBytesAndClosingTrivia() throws {
  let source = "---- MODULE Wrapper ----\r\nINSTANCE (* λ *) Base\r\n\\* closing\r\n====\r\n"
  let module = try Parser.parse(source: source).requireSingleCompleteModule()
  let changed = try module.inserting(
    .separator(TokenSyntax(.delimiter, text: "----")), at: module.declarations.endIndex, leadingTrivia: .newline
  )
  let read = try Parser.parse(source: changed.syntaxTextBytes).requireSingleCompleteModule()
  #expect(read.declarations.count == 2)
  #expect(read.description == "---- MODULE Wrapper ----\r\nINSTANCE (* λ *) Base\n----\r\n\\* closing\r\n====\r\n")
  #expect(read.terminator.leadingTrivia == module.terminator.leadingTrivia)
  #expect(module.description == source)
  #expect(changed.node(at: module.id) == nil)
  #expect(throws: SyntaxError.misplacedExtends) {
    try module.inserting(.extends(try ExtendsDeclSyntax("Base")), at: module.declarations.endIndex)
  }
}
