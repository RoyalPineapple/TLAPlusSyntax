import SwiftSyntax
import SwiftParser
import TLAPlusSyntax
import TLAPlusParser

// Qualify names shared by the two libraries, as an editor supporting both would.
let swiftSource = "let answer = 42\n"
let tlaSource = "---- MODULE Answer ----\nAnswer == 42\n====\n"
let swiftTree: SwiftSyntax.SourceFileSyntax = SwiftParser.Parser.parse(source: swiftSource)
let tlaTree: TLAPlusSyntax.SourceFileSyntax = TLAPlusParser.Parser.parse(source: tlaSource)
let module = try tlaTree.requireSingleCompleteModule()
precondition(swiftTree.description == swiftSource)
precondition(tlaTree.description == tlaSource)
precondition(module.operatorDeclarations.first?.body.trimmedDescription == "42")
