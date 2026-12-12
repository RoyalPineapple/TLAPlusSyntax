import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func precedenceGroupingLeavesTighterInfixOperandsInline() throws {
  let x = ExprSyntax.reference(try IdentifierSyntax(validating: "x"))
  let lower = ExprSyntax.binary(x, .greaterThanOrEqual, .integer(0))
  let upper = ExprSyntax.binary(x, .lessThanOrEqual, .integer(8))

  #expect(ExprSyntax.binary(lower, .and, upper).description == #"(x >= 0) /\ (x <= 8)"#)
  for (op, expected) in [(ExprSyntax.Operator.and, #"x >= 0 /\ x <= 8"#), (.or, #"x >= 0 \/ x <= 8"#)] {
    let built = ExprSyntax.binary(lower, op, upper, grouping: .byPrecedence)
    #expect(built.description == expected)
    let parsed = try Parser.parseExpression(source: built.syntaxTextBytes).requireCompleteSyntax()
    let infix = try #require(parsed.as(InfixOperatorExprSyntax.self))
    #expect(infix.expression.expressionKind == .infix(op))
    #expect(infix.leftOperand.expressionKind == .infix(.greaterThanOrEqual))
    #expect(infix.rightOperand.expressionKind == .infix(.lessThanOrEqual))
  }
}

@Test func precedenceGroupingKeepsLeftAssociativeFoldsAndRightNestingDistinct() throws {
  let a = ExprSyntax.reference(try IdentifierSyntax(validating: "a"))
  let b = ExprSyntax.reference(try IdentifierSyntax(validating: "b"))
  let c = ExprSyntax.reference(try IdentifierSyntax(validating: "c"))
  for op in [ExprSyntax.Operator.and, .subtract] {
    let leftChild = ExprSyntax.binary(a, op, b)
    let left = ExprSyntax.binary(leftChild, op, c, grouping: .byPrecedence)
    #expect(left.description == "a \(op.rawValue) b \(op.rawValue) c")
    #expect(ExprSyntax.binary(leftChild, op, c).description == "(a \(op.rawValue) b) \(op.rawValue) c")
    let parsedLeft = try Parser.parseExpression(source: left.syntaxTextBytes).requireCompleteSyntax()
    let leftTree = try #require(parsedLeft.as(InfixOperatorExprSyntax.self))
    #expect(leftTree.leftOperand.expressionKind == .infix(op))
    #expect(leftTree.rightOperand.trimmedDescription == "c")

    let right = ExprSyntax.binary(a, op, .binary(b, op, c), grouping: .byPrecedence)
    #expect(right.description == "a \(op.rawValue) (b \(op.rawValue) c)")
    let parsedRight = try Parser.parseExpression(source: right.syntaxTextBytes).requireCompleteSyntax()
    let rightTree = try #require(parsedRight.as(InfixOperatorExprSyntax.self))
    #expect(rightTree.leftOperand.trimmedDescription == "a")
    #expect(rightTree.rightOperand.as(ParenthesizedExprSyntax.self)?.element.expressionKind == .infix(op))

    let authored = ExprSyntax.binary(.parentheses(leftChild), op, c, grouping: .byPrecedence)
    #expect(authored.description == "(a \(op.rawValue) b) \(op.rawValue) c")
  }
}

@Test func precedenceGroupingKeepsOverlappingAndNonassociativeOperatorsGrouped() throws {
  let a = ExprSyntax.reference(try IdentifierSyntax(validating: "a"))
  let b = ExprSyntax.reference(try IdentifierSyntax(validating: "b"))
  let c = ExprSyntax.reference(try IdentifierSyntax(validating: "c"))
  let pairs: [(ExprSyntax.Operator, ExprSyntax.Operator)] = [(.multiply, .divide), (.or, .and), (.equal, .equal)]
  for (inner, outer) in pairs {
    let built = ExprSyntax.binary(.binary(a, inner, b), outer, c, grouping: .byPrecedence)
    #expect(built.description == "(a \(inner.rawValue) b) \(outer.rawValue) c")
    let parsed = try Parser.parseExpression(source: built.syntaxTextBytes).requireCompleteSyntax()
    let tree = try #require(parsed.as(InfixOperatorExprSyntax.self))
    #expect(tree.expression.expressionKind == .infix(outer))
    #expect(tree.leftOperand.as(ParenthesizedExprSyntax.self)?.element.expressionKind == .infix(inner))
  }
}

@Test func precedenceGroupingFollowsPendingOperatorsAtAnExposedTail() throws {
  let c = ExprSyntax.reference(try IdentifierSyntax(validating: "c"))
  let product = try Parser.parseExpression(source: "a * ~b").requireCompleteSyntax()
  #expect(product.expressionKind == .infix(.multiply))
  let comparison = ExprSyntax.binary(product, .lessThan, c, grouping: .byPrecedence)
  #expect(comparison.description == "(a * ~b) < c")
  let parsed = try Parser.parseExpression(source: comparison.syntaxTextBytes).requireCompleteSyntax()
  #expect(parsed.expressionKind == .infix(.lessThan))
  let grouped = try #require(parsed.operands.first?.as(ParenthesizedExprSyntax.self))
  #expect(grouped.element.expressionKind == .infix(.multiply))

  let bound = try Parser.parseExpression(source: "x <= -9").requireCompleteSyntax()
  let conjunction = ExprSyntax.binary(bound, .and, c, grouping: .byPrecedence)
  #expect(conjunction.description == #"x <= -9 /\ c"#)
  let reparsed = try Parser.parseExpression(source: conjunction.syntaxTextBytes).requireCompleteSyntax()
  #expect(reparsed.expressionKind == .infix(.and))
  #expect(reparsed.operands.first?.as(InfixOperatorExprSyntax.self)?.rightOperand.expressionKind == .prefix(.negative))
}

@Test func precedenceGroupingKeepsInlineConjunctionWithinAnAlignedBullet() throws {
  let x = ExprSyntax.reference(try IdentifierSyntax(validating: "x"))
  let inline = ExprSyntax.binary(.binary(x, .greaterThanOrEqual, .integer(0)), .and,
    .binary(x, .lessThanOrEqual, .integer(8)), grouping: .byPrecedence)
  let list = try JunctionListExprSyntax(junction: .and, elements: [inline, .boolean(true)], indentation: 4)
  #expect(list.description == "\n" + #"    /\ x >= 0 /\ x <= 8"# + "\n" + #"    /\ TRUE"#)

  let fragment = Parser.parseExpression(source: list.syntaxTextBytes)
  let parsed = try fragment.requireCompleteSyntax()
  let junction = try #require(parsed.as(JunctionListExprSyntax.self))
  #expect(junction.elements.map(\.expressionKind) == [.infix(.and), .booleanLiteral])
  let lines = SourceLineTable(tree: fragment.root)
  #expect(junction.bullets.map { lines.physicalLineAndColumn(for: $0.positionAfterSkippingLeadingTrivia).column } == [5, 5])
}
