//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
// Ported from tlaplus's test/pcal/parser/PlusCalParserOutputTranslator.java at
// tlaplus 5e4bb0c (MIT License, LICENSES/TLAPlus.txt). The Java translator
// walks the AST of pcal's ParseAlgorithm; this one walks our algorithm node.
// pcal's AST has no braces, so a block's statements stand in its place.
//
//===----------------------------------------------------------------------===//

import TLAPlusParser
import TLAPlusSyntax

enum PlusCalParserOutputTranslator {
  /// The algorithm in `input`, parsed from its `--algorithm` or
  /// `--fair algorithm` as pcal's `PcalStart.find` locates it.
  static func parse(_ input: String) -> AlgorithmSyntax? {
    guard let offset = Parser.algorithmOffset(in: input) else {
      return nil
    }
    return Parser.parseAlgorithm(source: String(decoding: Array(input.utf8)[offset...], as: UTF8.self))
  }

  /// A `TLAExpr` of one token.
  static func translate(expression: ExprSyntax) throws -> AstNode {
    guard let identifier = expression.as(GeneralIdentifierExprSyntax.self), identifier.prefixElements.isEmpty,
      let name = identifier.name
    else {
      throw CorpusParseError("Expected a one-token expression: \(expression.trimmedDescription)")
    }
    return name.text == "TRUE" ? AstNode("boolean") : AstNode("identifier_ref")
  }

  static func translate(_ algorithm: AlgorithmSyntax) throws -> AstNode {
    // AST.Uniprocess
    guard algorithm.processes.isEmpty, let body = algorithm.body else {
      throw CorpusParseError("Unhandled multiprocess algorithm")
    }
    let start = AstNode("pcal_algorithm_start")
    if algorithm.fairKeyword != nil {
      start.addChild(AstNode("fair"))
    }
    let algorithmBody = AstNode("pcal_algorithm_body")
    for statement in body.statements {
      algorithmBody.addChildren(try translate(statement))
    }
    if algorithmBody.children.isEmpty {
      throw CorpusParseError("Empty algorithm body")
    }
    let pcalAlgorithm = AstNode("pcal_algorithm")
      .addChild(start)
      .addField("name", AstNode("identifier"))
      .addChild(algorithmBody)
    return AstNode("source_file").addChild(pcalAlgorithm)
  }

  static func translate(_ statement: StmtSyntax) throws -> [AstNode] {
    if let labeled = statement.as(LabeledStmtSyntax.self) {
      // AST.LabeledStmt
      return try translate(labeled.statement)
    }
    if let block = statement.as(BlockStmtSyntax.self) {
      return try block.statements.flatMap { try translate($0) }
    }
    if statement.is(SkipStmtSyntax.self) {
      // AST.Skip
      return [AstNode("pcal_skip")]
    }
    if let assertion = statement.as(AssertStmtSyntax.self) {
      // AST.Assert
      return [AstNode("pcal_assert").addChild(try translate(expression: assertion.condition))]
    }
    throw CorpusParseError("Unhandled statement \(statement.kind)")
  }
}
