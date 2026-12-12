import TLAPlusParser
import TLAPlusSyntax
import Testing

@Test func typedDeclarationSpellingSurvivesConstructionAndReparse() throws {
  let x = try IdentifierSyntax(validating: "x")
  let y = try IdentifierSyntax(validating: "y")
  let first = try IdentifierSyntax(validating: "First")
  let second = try IdentifierSyntax(validating: "Second")
  let variable = try VariablesDeclSyntax([x, y], spelling: .variable)
  let constant = try ConstantsDeclSyntax(signatures: [
    OperatorSignatureSyntax(name: first, arity: 0), OperatorSignatureSyntax(name: second, arity: 2),
  ], spelling: .constant)
  #expect(variable.description == "VARIABLE x, y")
  #expect(constant.description == "CONSTANT First, Second(_, _)")
  #expect(try VariablesDeclSyntax([x]).description == "VARIABLES x")
  #expect(try ConstantsDeclSyntax([first]).description == "CONSTANTS First")
  #expect(try ConstantsDeclSyntax([first], spelling: .constant).description == "CONSTANT First")
  #expect(VariablesDeclSyntax.Spelling(rawValue: "CONSTANT") == nil)
  #expect(ConstantsDeclSyntax.Spelling(rawValue: "VARIABLE") == nil)

  let module = try ModuleSyntax(name: "Spelling") {
    variable
    constant
  }
  let read = try Parser.parse(source: module.syntaxTextBytes).requireSingleCompleteModule()
  #expect(read.syntaxTextBytes == module.syntaxTextBytes)
  let declarations = read.declarations
  try #require(declarations.count == 2)
  guard case .variables(let readVariables) = declarations[0], case .constants(let readConstants) = declarations[1] else {
    Issue.record("Expected variable and constant declarations.")
    return
  }
  #expect(readVariables.spelling == .variable)
  #expect(readVariables.nameTokens.map(\.text) == ["x", "y"])
  #expect(readConstants.spelling == .constant)
  #expect(readConstants.signatures.map(\.arity) == [0, 2])
}

@Test func declarationSpellingProjectionPreservesAuthoredKeywordAndTrivia() throws {
  let source = [
    "---- MODULE Spelling ----",
    "VARIABLE x, (* λ *) y",
    "VARIABLES z",
    "CONSTANT First, (* π *) Second(_, _)",
    "CONSTANTS Third",
    "====",
    "",
  ].joined(separator: "\r\n")
  let parsed = try Parser.parse(source: source).requireSingleCompleteModule()
  #expect(parsed.syntaxTextBytes == Array(source.utf8))
  #expect(parsed.variableDeclarations.map(\.spelling) == [.variable, .variables])
  #expect(parsed.constantDeclarations.map(\.spelling) == [.constant, .constants])
  let variable = try #require(parsed.variableDeclarations.first)
  let constant = try #require(parsed.constantDeclarations.first)
  #expect(variable.keyword.text == "VARIABLE")
  #expect(constant.keyword.text == "CONSTANT")
  #expect(variable.nameTokens.last?.leadingTrivia == Array(" (* λ *) ".utf8))
  #expect(constant.signatures.last?.name.leadingTrivia == Array(" (* π *) ".utf8))

  let variables = try Parser.parseDeclaration(source: "VARIABLE x").requireCompleteSyntax()
  guard case .variables(let singular) = variables else {
    Issue.record("Expected a single variable declaration fragment.")
    return
  }
  #expect(singular.spelling == .variable)
}
