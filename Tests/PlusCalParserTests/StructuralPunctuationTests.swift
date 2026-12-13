import PlusCalParser
import TLAPlusSyntax
import Testing

@Test(arguments: [
  """
  (* --algorithm Aliases {
    define { View ≜ INSTANCE Base WITH X ← 1
             Ready ≜ Mark∷ TRUE }
    { print Ready; }
  } *)
  """,
  """
  (* --algorithm Aliases
    define View ≜ INSTANCE Base WITH X ← 1
           Ready ≜ Mark∷ TRUE
    end define;
    begin print Ready;
    end algorithm; *)
  """,
])
func plusCalEmbeddedDefinitionsPreserveTLAUnicodePunctuation(_ source: String) throws {
  let bytes = Array(source.utf8)
  let file = PlusCalParser.Parser.parse(source: bytes)
  let algorithm = try file.requireSingleCompleteAlgorithm()
  let definitions = try #require(algorithm.definitionBlock?.definitions)
  try #require(definitions.count == 2)
  let instance = try #require(definitions[0].as(InstanceDeclSyntax.self))
  #expect(instance.substitutions.map(\.arrow.text) == ["←"])
  let ready = try #require(definitions[1].as(OperatorDeclSyntax.self))
  #expect(ready.equalEqual.text == "≜")
  #expect(ready.body.as(LabeledExprSyntax.self)?.doubleColon.text == "∷")
  #expect(file.syntaxTextBytes == bytes)
}
