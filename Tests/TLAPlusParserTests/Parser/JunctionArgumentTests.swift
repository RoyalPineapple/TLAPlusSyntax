import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func defaultArgumentsKeepStandaloneJunctionsAligned() throws {
  let base = ExprSyntax.reference(try IdentifierSyntax(validating: "P"))
  let source = "/\\ TRUE\r\n/\\ (* λ *) FALSE"
  let list = try Parser.parseExpression(source: source).requireCompleteSyntax()
  for args in [[list], [.integer(1), list]] {
    let calls = [
      try OperatorApplicationExprSyntax(base: base, arguments: args).expression,
      try FunctionEvaluationExprSyntax(base: base, arguments: args).expression,
      try FunctionEvaluationExprSyntax(base: base, arguments: args, grouping: .byPrecedence).expression,
      try SubexpressionApplicationExprSyntax(base: base, arguments: args).expression,
    ]
    for call in calls {
      let result = try Parser.parseExpression(source: call.syntaxTextBytes).requireCompleteSyntax()
      #expect(result.expressionKind == call.expressionKind)
      let last = try #require(result.operands.last?.as(JunctionListExprSyntax.self))
      #expect(last.trimmedDescription == source)
      #expect(result.syntaxTextBytes == call.syntaxTextBytes)
    }
  }
}
