//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2014 - 2023 Apple Inc. and the Swift project authors
// Licensed under Apache License v2.0 with Runtime Library Exception
//
// See https://swift.org/LICENSE.txt for license information
// See https://swift.org/CONTRIBUTORS.txt for the list of Swift project authors
//
//===----------------------------------------------------------------------===//

// Adapted from SwiftParser's Parser.swift and TokenConsumer.swift at 51d9b4a7.
// The PlusCal grammar uses bounded comment contents and the shared TLA+ parser.

import PlusCalSyntax
import TLAPlusParser
import TLAPlusSyntax

/// Reads one embedded PlusCal algorithm in the surrounding source file.
public struct Parser {
  private var tla: TLAPlusParser.Parser
  private let marker: RawSyntax
  private let isFair: Bool
  private let isClosed: Bool
  private let commentRange: Range<Int>
  private let commentContent: ArraySlice<UInt8>
  private let markerRange: Range<Int>
  private var diagnostics: [ParseDiagnostic] = []
  private var dialect: AlgorithmSyntax.Dialect?

  /// Retains the complete file even when the algorithm is missing or unsupported.
  public static func parse(source: [UInt8]) -> PlusCalSyntax.SourceFileSyntax {
    let comments = TLAPlusParser.Parser.blockCommentRanges(in: source)
    var algorithm: RawSyntax?
    var algorithmRange: Range<Int>?
    var diagnostics: [ParseDiagnostic] = []
    var dialect: AlgorithmSyntax.Dialect?

    for comment in comments {
      guard var parser = Parser(source: source, commentRange: comment.range, isClosed: comment.isClosed) else {
        continue
      }
      if algorithmRange != nil {
        diagnostics.append(
          ParseDiagnostic(
            code: "plusCal.extraAlgorithm",
            message: "Expected a single embedded algorithm.",
            range: parser.markerRange
          )
        )
        break
      }

      algorithmRange = comment.range
      do throws(ParseDiagnostic) {
        algorithm = try parser.parseAlgorithm()
      } catch {
        parser.diagnostics.append(error)
      }
      diagnostics.append(contentsOf: parser.diagnostics)
      diagnostics.append(contentsOf: parser.tla.diagnostics)
      dialect = parser.dialect
    }

    if algorithmRange == nil {
      diagnostics.append(
        ParseDiagnostic(
          code: "plusCal.missingAlgorithm",
          message: "Expected an embedded PlusCal algorithm.",
          range: source.count..<source.count
        )
      )
    }

    return PlusCalSyntax.SourceFileSyntax(
      source: source,
      algorithm: algorithm,
      algorithmRange: algorithmRange,
      diagnostics: diagnostics,
      translationRange: algorithmRange.flatMap {
        translationRange(in: source, after: $0.upperBound, excluding: comments.map { $0.range })
      },
      dialect: dialect
    )
  }

  private init?(source: [UInt8], commentRange: Range<Int>, isClosed: Bool) {
    let content = source[(commentRange.lowerBound + 2)..<(commentRange.upperBound - (isClosed ? 2 : 0))]
    guard let match = Self.findMarker(in: content, source: source) else { return nil }
    self.tla = match.parser
    self.isFair = match.isFair
    self.isClosed = isClosed
    self.commentRange = commentRange
    self.commentContent = content
    self.markerRange = match.range
    self.marker = RawSyntax(RawTokenSyntax(
      kind: .keyword, spelling: Array(source[match.range]),
      leadingTrivia: Array(content[..<match.range.lowerBound])
    ))
  }

  /// Locate an algorithm directive on an outer-comment line. Mentioning the
  /// marker in prose or in a nested comment does not open an algorithm.
  private static func findMarker(
    in content: ArraySlice<UInt8>, source: [UInt8]
  ) -> (parser: TLAPlusParser.Parser, range: Range<Int>, isFair: Bool)? {
    var offset = content.startIndex
    var depth = 0
    var canStartMarker = true
    while offset < content.endIndex {
      let byte = content[offset]
      let next = offset + 1 < content.endIndex ? content[offset + 1] : nil
      if byte == 40, next == 42 {
        depth += 1
        canStartMarker = false
        offset += 2
        continue
      }
      if byte == 42, next == 41, depth > 0 {
        depth -= 1
        canStartMarker = false
        offset += 2
        continue
      }
      if byte == 10 || byte == 13 {
        canStartMarker = true
      } else if depth == 0, canStartMarker {
        if byte == 32 || byte == 9 || byte == 42 {
          offset += 1
          continue
        }
        if byte == 45, next == 45,
          (content[offset...].starts(with: "--algorithm".utf8) || content[offset...].starts(with: "--fair".utf8)),
          let match = parseMarker(source: source, at: offset, endingBefore: content.endIndex)
        {
          return match
        }
        canStartMarker = false
      }
      offset += 1
    }
    return nil
  }

  private static func parseMarker(
    source: [UInt8], at offset: Int, endingBefore end: Int
  ) -> (parser: TLAPlusParser.Parser, range: Range<Int>, isFair: Bool)? {
    var tla = TLAPlusParser.Parser(
      source, startingAt: offset, endingBefore: end
    )
    let dashes = tla.currentToken
    guard dashes.tokenKind == .punctuation, dashes.text == "--" else { return nil }
    _ = tla.consumeAnyToken()

    guard tla.currentToken.tokenKind == .identifier, tla.currentToken.leadingTrivia.isEmpty else { return nil }
    let isFair = tla.currentToken.text == "fair"
    if isFair {
      _ = tla.consumeAnyToken()
    }
    let keyword = tla.currentToken
    guard keyword.tokenKind == .identifier, keyword.text == "algorithm" else { return nil }
    let markerRange = dashes.offset..<(keyword.offset + keyword.spelling.count)
    _ = tla.consumeAnyToken()
    return (tla, markerRange, isFair)
  }

  private mutating func parseAlgorithm() throws(ParseDiagnostic) -> RawSyntax {
    let name = try expectIdentifier()
    dialect = at("{") ? .c : .p
    if !isClosed {
      throw ParseDiagnostic(
        code: "plusCal.unterminatedAlgorithmComment",
        message: "Expected '*)' to close the algorithm comment.",
        range: commentRange.upperBound..<commentRange.upperBound
      )
    }
    if isFair {
      throw ParseDiagnostic(
        code: "plusCal.unsupportedFairness",
        message: "Fair algorithms are outside the supported grammar.",
        range: markerRange
      )
    }

    guard dialect == .c else {
      throw diagnostic("plusCal.unsupportedDialect", "Only the C dialect is supported.")
    }
    let open = try expect("{")
    let variable = try parseVariableDecl()
    let definitionBlock: RawSyntax?
    if at("define", kind: .identifier) {
      definitionBlock = try parseDefinitionBlock()
    } else {
      definitionBlock = nil
    }
    let bodyOpen = try expect("{", code: "plusCal.unsupportedStatement")
    let loop = try parseWhileStmt()
    let bodyClose = try expect("}", code: "plusCal.unsupportedStatement")
    let close = try expect("}")
    // EOF owns trivia within the bounded TLA+ view. The physical comment
    // closer owns those bytes and any decorative asterisks in the full file.
    let trailingTrivia = try trailingCommentTrivia()
    _ = tla.consumeAnyToken()
    let opener = RawSyntax(RawTokenSyntax(kind: .delimiter, spelling: [40, 42]))
    let closer = RawSyntax(RawTokenSyntax(kind: .delimiter, spelling: [42, 41], leadingTrivia: trailingTrivia))
    var fields = [opener, marker, name, open, variable]
    if let definitionBlock { fields.append(definitionBlock) }
    fields.append(contentsOf: [bodyOpen, loop, bodyClose, close, closer])
    return RawSyntax(.plusCalAlgorithm, fields)
  }

  private func trailingCommentTrivia() throws(ParseDiagnostic) -> [UInt8] {
    let token = tla.currentToken
    if token.tokenKind == .endOfFile { return token.leadingTrivia }

    let decoration = commentContent[token.offset...]
    guard token.leadingTrivia.contains(where: { $0 == 10 || $0 == 13 }),
      decoration.allSatisfy({ byte in byte == 42 || byte == 32 || byte == 9 || byte == 10 || byte == 13 })
    else {
      throw diagnostic("plusCal.trailingAlgorithmSource", "Unexpected source before the comment delimiter.")
    }
    return token.leadingTrivia + decoration
  }

  private static let variableDeclarationBoundaries: Set<String> = [
    "begin", "define", "macro", "procedure", "process", "fair",
  ]
  // The translator requires a separator before a C body or a macro. In
  // particular, a left brace can begin a set anywhere an operand is expected.
  private static let variableInitializerTerminators = variableDeclarationBoundaries.subtracting(["macro"])
    .union([",", ";", "}"])

  private mutating func parseVariableDecl() throws(ParseDiagnostic) -> RawSyntax {
    guard at("variable", kind: .identifier) || at("variables", kind: .identifier) else {
      throw diagnostic("plusCal.unsupportedVariableDeclaration", "Expected an initialized variable declaration.")
    }
    let keyword = consumeKeyword()
    var bindings: [RawSyntax] = []
    repeat {
      bindings.append(try parseVariableBinding())
    } while !at("{") && !at("}") && tla.currentToken.tokenKind != .endOfFile
      && !Self.variableDeclarationBoundaries.contains(tla.currentToken.text)
    return RawSyntax(.plusCalVariableDecl, [keyword, RawSyntax(.plusCalVariableBindingList, bindings)])
  }

  private mutating func parseVariableBinding() throws(ParseDiagnostic) -> RawSyntax {
    let name = try expectIdentifier()
    guard at("=") || at("\\in") else {
      throw diagnostic("plusCal.unsupportedVariableDeclaration", "Expected '=' or '\\in' to initialize the variable.")
    }
    let initializerOperator = tla.consumeAnyToken()
    let initialValue: RawSyntax
    if Self.variableInitializerTerminators.contains(tla.currentToken.text) {
      initialValue = recoverMissingExpression("Expected a TLA+ expression to initialize the variable.")
    } else {
      initialValue = try parseExpression(stoppingBefore: Self.variableInitializerTerminators)
    }

    var fields = [name, initializerOperator, initialValue]
    if at(",") || at(";") {
      fields.append(tla.consumeAnyToken())
    }
    return RawSyntax(.plusCalVariableBinding, fields)
  }

  private mutating func parseDefinitionBlock() throws(ParseDiagnostic) -> RawSyntax {
    let keyword = consumeKeyword()
    let leftBrace = try expect("{", code: "plusCal.missingDefinitionBlockOpen")
    var definitions: [RawSyntax] = []
    while !at("}"), tla.currentToken.tokenKind != .endOfFile {
      let unsupported = diagnostic(
        "plusCal.unsupportedDefinition", "Expected a named TLA+ operator definition with an expression body."
      )
      guard let definition = tla.parseEmbeddedOperatorDefinition(), definition.kind == .operatorDeclaration else {
        throw unsupported
      }
      definitions.append(definition)
    }
    let rightBrace = try expect("}", code: "plusCal.missingDefinitionBlockClose")
    var fields = [keyword, leftBrace, RawSyntax(.plusCalDefinitionList, definitions), rightBrace]
    if at(";") { fields.append(tla.consumeAnyToken()) }
    return RawSyntax(.plusCalDefinitionBlock, fields)
  }

  private mutating func parseWhileStmt() throws(ParseDiagnostic) -> RawSyntax {
    let code = "plusCal.unsupportedStatement"
    var fields: [RawSyntax] = []
    if !at("while", kind: .identifier) {
      let label = try expectStatementIdentifier(
        code: code, message: "Expected a label or a while statement."
      )
      fields = [label, try expect(":", code: code)]
      if at("+") || at("-") {
        throw diagnostic("plusCal.unsupportedFairness", "Fairness annotations on labels are outside the supported grammar.")
      }
    }
    guard at("while", kind: .identifier) else {
      throw diagnostic(code, "Expected a while statement.")
    }
    let whileKeyword = consumeKeyword()
    let leftParen = try expect("(")
    let condition = try parseExpression(stoppingBefore: [")"])
    let rightParen = try expect(")")
    let open = try expect("{", code: code)
    let assignments = try parseAssignmentList()
    let close = try expect("}", code: code)
    fields += [whileKeyword, leftParen, condition, rightParen, open, assignments, close]
    if at(";") {
      fields.append(tla.consumeAnyToken())
    }
    return RawSyntax(.plusCalWhileStmt, fields)
  }

  private mutating func parseAssignmentList() throws(ParseDiagnostic) -> RawSyntax {
    let code = "plusCal.unsupportedStatement"
    var assignments: [RawSyntax] = []
    while !at("}"), tla.currentToken.tokenKind != .endOfFile {
      let start = tla.currentToken.offset
      assignments.append(try parseAssignmentStmt())
      guard tla.currentToken.offset > start else {
        throw diagnostic(code, "Expected an assignment in the while body.")
      }
    }
    guard !assignments.isEmpty else {
      throw diagnostic(code, "Expected at least one assignment in the while body.")
    }
    return RawSyntax(.plusCalStatementList, assignments)
  }

  private mutating func parseAssignmentStmt() throws(ParseDiagnostic) -> RawSyntax {
    let code = "plusCal.unsupportedStatement"
    if atIdentifier(followedBy: ":") {
      throw diagnostic(code, "Labels on assignments inside a while body are outside the supported grammar.")
    }
    let target = try expectStatementIdentifier(code: code, message: "Expected an assignment to an identifier.")
    let assign = try expect(":=", code: code)
    let value = try parseAssignmentValue()
    var fields = [target, assign, value]
    if at(";") {
      fields.append(tla.consumeAnyToken())
    } else if at("||") {
      throw diagnostic(code, "Simultaneous assignments are outside the supported grammar.")
    }
    return RawSyntax(.plusCalAssignmentStmt, fields)
  }

  private mutating func parseAssignmentValue() throws(ParseDiagnostic) -> RawSyntax {
    if at(";") || at("}") {
      return recoverMissingExpression("Expected a TLA+ expression after ':='.")
    }
    guard let expression = tla.parseExpression(stoppingBefore: [";", "}", "||"]) else {
      if atIdentifier(followedBy: ":=") || atIdentifier(followedBy: ":") {
        throw diagnostic("plusCal.missingStatementSeparator", "Expected ';' before the next statement.")
      }
      throw diagnostic("plusCal.invalidExpression", "Expected a supported TLA+ expression.")
    }
    return expression._syntaxNode.raw
  }

  private func atIdentifier(followedBy punctuation: String) -> Bool {
    guard tla.currentToken.tokenKind == .identifier else { return false }
    let next = tla.peek()
    return next.tokenKind == .punctuation && next.text == punctuation
  }

  private func at(_ text: String, kind: TokenKind = .punctuation) -> Bool {
    tla.currentToken.tokenKind == kind && tla.currentToken.text == text
  }

  private mutating func expect(
    _ text: String,
    code: String = "plusCal.unexpectedToken"
  ) throws(ParseDiagnostic) -> RawSyntax {
    guard at(text) else {
      throw diagnostic(code, "Expected '\(text)'.")
    }
    return tla.consumeAnyToken()
  }

  private mutating func consumeKeyword() -> RawSyntax {
    let token = tla.currentToken
    _ = tla.consumeAnyToken()
    return RawSyntax(RawTokenSyntax(kind: .keyword, spelling: token.spelling, leadingTrivia: token.leadingTrivia))
  }

  private mutating func expectIdentifier(code: String = "plusCal.expectedIdentifier") throws(ParseDiagnostic) -> RawSyntax {
    guard tla.currentToken.tokenKind == .identifier,
      (try? IdentifierSyntax(validating: tla.currentToken.text)) != nil
    else {
      throw diagnostic(code, "Expected an identifier.")
    }
    return tla.consumeAnyToken()
  }

  private mutating func expectStatementIdentifier(code: String, message: String) throws(ParseDiagnostic) -> RawSyntax {
    guard !WhileStmtSyntax.statementKeywords.contains(tla.currentToken.text) else {
      throw diagnostic(code, message)
    }
    return try expectIdentifier(code: code)
  }

  private mutating func parseExpression(stoppingBefore terminators: Set<String>) throws(ParseDiagnostic) -> RawSyntax {
    guard let expression = tla.parseExpression(stoppingBefore: terminators) else {
      throw diagnostic("plusCal.invalidExpression", "Expected a supported TLA+ expression.")
    }
    return expression._syntaxNode.raw
  }

  private mutating func recoverMissingExpression(_ message: String) -> RawSyntax {
    diagnostics.append(diagnostic("plusCal.invalidExpression", message))
    return RawSyntax(.expression(.missing), [])
  }

  private func diagnostic(_ code: String, _ message: String) -> ParseDiagnostic {
    let token = tla.currentToken
    return ParseDiagnostic(code: code, message: message, range: token.offset..<(token.offset + token.spelling.count))
  }
}
