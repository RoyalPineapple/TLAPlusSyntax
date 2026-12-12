import Foundation
import TLAPlusParser
import TLAPlusSyntax
import Testing

// The literal source and expected tree come from the Counter in Documentation/Plan.md.
private let counter = #"""
  ---- MODULE Counter ----
  EXTENDS Naturals
  VARIABLES count

  Init == count = 0
  Next == (count < 3) /\ (count' = count + 1)
  TypeOK == count \in 0..3
  ====

  """#

private let formattedCounter = [
  "----\tMODULE Counter ----",
  "EXTENDS\tNaturals",
  "VARIABLES count",
  "",
  "(* λ (* nested comment with ==== *) outer *)",
  "Init\t== count = 0",
  "Next ==\t(count < (* garde é *)\t3) /\\ (count' = count + 1)",
  "TypeOK == count \\in 0..3",
  "====",
  "  \\* fin λ",
  "",
].joined(separator: "\r\n")

private indirect enum Expression: Equatable {
  case reference(String)
  case integer(String)
  case infix(ExprSyntax.Operator, Expression, Expression)
  case group(Expression)
  case prime(Expression)

  init(_ node: ExprSyntax) throws {
    switch node.expressionKind {
    case .reference:
      self = .reference(try #require(node.tokens().first).text)
    case .integer:
      self = .integer(try #require(node.as(IntegerLiteralExprSyntax.self)).literal.text)
    case .infix(let op):
      let infix = try #require(node.as(InfixOperatorExprSyntax.self))
      try #require(node.operands.count == 2)
      #expect(infix.operator.text == op.rawValue)
      self = .infix(op, try Self(infix.leftOperand), try Self(infix.rightOperand))
    case .parentheses:
      try #require(node.operands.count == 1)
      self = .group(try Self(node.operands[0]))
    case .prime:
      try #require(node.operands.count == 1)
      self = .prime(try Self(node.operands[0]))
    default:
      Issue.record("Unexpected expression kind \(node.expressionKind)")
      throw UnexpectedExpression()
    }
  }
}

private struct UnexpectedExpression: Error {}

private final class CounterBounds: SyntaxVisitor {
  var guards: [IntegerLiteralExprSyntax] = []
  var invariants: [IntegerLiteralExprSyntax] = []

  override func visit(_ node: InfixOperatorExprSyntax) -> SyntaxVisitorContinueKind {
    if node.operator.text == "<", let bound = node.rightOperand.as(IntegerLiteralExprSyntax.self) {
      guards.append(bound)
    }
    if node.operator.text == "\\in",
      let range = node.rightOperand.as(InfixOperatorExprSyntax.self), range.operator.text == "..",
      let bound = range.rightOperand.as(IntegerLiteralExprSyntax.self)
    {
      invariants.append(bound)
    }
    return .visitChildren
  }
}

@Test(arguments: [counter, formattedCounter])
func readerCounterTypedStructure(_ source: String) throws {
  let file = Parser.parse(source: Array(source.utf8))
  #expect(file.diagnostics.isEmpty)
  let module = try file.requireSingleCompleteModule()
  #expect(file.module?.id == module.id)
  #expect(module.name.text == "Counter")
  let declarations = Array(module.declarations)
  try #require(declarations.count == 5)
  if case .extends(let extends) = declarations[0] {
    #expect(extends.names.map(\.text) == ["Naturals"])
  } else {
    Issue.record("Expected EXTENDS as the first declaration")
  }
  if case .variables(let variables) = declarations[1] {
    #expect(variables.names.map(\.text) == ["count"])
  } else {
    Issue.record("Expected VARIABLES as the second declaration")
  }
  let definitions = module.operatorDeclarations
  try #require(definitions.map(\.name.text) == ["Init", "Next", "TypeOK"])
  let count = Expression.reference("count")
  #expect(try Expression(definitions[0].body) == .infix(.equal, count, .integer("0")))
  #expect(
    try Expression(definitions[1].body) == .infix(
      .and,
      .group(.infix(.lessThan, count, .integer("3"))),
      .group(.infix(.equal, .prime(count), .infix(.add, count, .integer("1"))))
    )
  )
  #expect(
    try Expression(definitions[2].body) == .infix(
      .member, count, .infix(.range, .integer("0"), .integer("3"))
    )
  )
}

@Test(arguments: [counter, formattedCounter])
func readerCounterTokenSpellingsAndTrivia(_ source: String) throws {
  let input = Array(source.utf8)
  let file = Parser.parse(source: input)
  _ = try file.requireSingleCompleteModule()
  let tokens = file.tokens(viewMode: .sourceAccurate)
  #expect(tokens.flatMap { $0.leadingTrivia + $0.spelling } == input)
  #expect(file.syntaxTextBytes == input)
  let spellings = [
    "----", "MODULE", "Counter", "----", "EXTENDS", "Naturals", "VARIABLES", "count", "Init", "==",
    "count", "=", "0", "Next", "==", "(", "count", "<", "3", ")", "/\\", "(", "count", "'", "=",
    "count", "+", "1", ")", "TypeOK", "==", "count", "\\in", "0", "..", "3", "====", "",
  ]
  #expect(tokens.map(\.spelling) == spellings.map { Array($0.utf8) })
  var position = 0
  for token in tokens {
    #expect(token.position.utf8Offset == position)
    position += token.leadingTrivia.count
    #expect(token.trimmedRange.lowerBound.utf8Offset == position)
    position += token.spelling.count
    #expect(token.trimmedRange.upperBound.utf8Offset == position)
  }
  #expect(position == input.count)
  #expect(tokens.filter { $0.tokenKind == .endOfFile }.count == 1)
  let eof = try #require(tokens.last)
  #expect(eof.tokenKind == .endOfFile)
  #expect(eof.trimmedRange.isEmpty)
  #expect(eof.trimmedRange.lowerBound.utf8Offset == input.count)
  let expectedTrailing = source == counter ? "\n" : "\r\n  \\* fin λ\r\n"
  #expect(eof.leadingTrivia == Array(expectedTrailing.utf8))
}

@Test(arguments: [counter, formattedCounter])
func readerCounterEditsOneBound(_ source: String) throws {
  let input = Data(source.utf8)
  let file = Parser.parse(source: Array(input))
  let module = try file.requireSingleCompleteModule()
  let finder = CounterBounds(viewMode: .sourceAccurate)
  finder.walk(module)
  try #require(finder.guards.count == 1)
  try #require(finder.invariants.count == 1)
  let guardBound = finder.guards[0]
  let invariantBound = finder.invariants[0]
  #expect(guardBound.literal.text == "3")
  #expect(invariantBound.literal.text == "3")
  #expect(guardBound.id != invariantBound.id)
  #expect(module.node(at: guardBound.id) == Syntax(guardBound))
  #expect(module.node(at: invariantBound.id) == Syntax(invariantBound))
  let guardSuffix = source == counter ? "count < 3" : "*)\t3"
  let guardBytes = try #require(input.range(of: Data(guardSuffix.utf8)))
  let invariantBytes = try #require(input.range(of: Data("0..3".utf8)))
  let guardOffset = guardBytes.upperBound - 1
  let invariantOffset = invariantBytes.upperBound - 1
  #expect(guardBound.trimmedRange.lowerBound.utf8Offset == guardOffset)
  #expect(guardBound.trimmedRange.upperBound.utf8Offset == guardOffset + 1)
  #expect(invariantBound.trimmedRange.lowerBound.utf8Offset == invariantOffset)
  #expect(invariantBound.trimmedRange.upperBound.utf8Offset == invariantOffset + 1)

  let changed = try module.replacing(guardBound.id, with: .integer(4))
  var expected = Array(input)
  expected[guardOffset] = 52
  #expect(changed.syntaxTextBytes == expected)
  #expect(changed.root.id != module.root.id)
  #expect(changed.node(at: guardBound.id) == nil)
  #expect(throws: SyntaxError.staleOccurrence) {
    try changed.replacing(guardBound.id, with: .integer(5))
  }

  let reparsed = try Parser.parse(source: changed.syntaxTextBytes).requireSingleCompleteModule()
  let updated = CounterBounds(viewMode: .sourceAccurate)
  updated.walk(reparsed)
  try #require(updated.guards.count == 1)
  try #require(updated.invariants.count == 1)
  #expect(updated.guards[0].literal.text == "4")
  #expect(updated.invariants[0].literal.text == "3")
  #expect(updated.guards[0].trimmedRange == guardBound.trimmedRange)
  #expect(updated.invariants[0].trimmedRange == invariantBound.trimmedRange)
}

@Test func readerPreservesDelimitersInStringAndComment() throws {
  let source = #"""
    ----- MODULE Text ------
    Text == "===="
    (* ---- MODULE Inner ---- VARIABLES count ==== *)
    ======
    """#
  let file = Parser.parse(source: source)
  let module = try file.requireSingleCompleteModule()
  let definition = try #require(module.operatorDeclarations.first)
  #expect(definition.body.expressionKind == .stringLiteral)
  let token = try #require(definition.body.tokens().first)
  #expect(token.tokenKind == .stringLiteral)
  #expect(token.spelling == Array(#""====""#.utf8))
  #expect(file.tokens().filter { $0.tokenKind == .delimiter }.map(\.text) == ["-----", "------", "======"])
  #expect(file.syntaxTextBytes == Array(source.utf8))
}
