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
  private let markerRange: Range<Int>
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
        diagnostics.append(error)
      }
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

  /// Marker words start at the first non-whitespace byte after the comment opener.
  private init?(source: [UInt8], commentRange: Range<Int>, isClosed: Bool) {
    var tla = TLAPlusParser.Parser(
      source,
      startingAt: commentRange.lowerBound + 2,
      endingBefore: commentRange.upperBound - (isClosed ? 2 : 0)
    )
    let dashes = tla.currentToken
    guard dashes.tokenKind == .punctuation, dashes.text == "--",
      dashes.leadingTrivia.allSatisfy({ $0 == 32 || $0 == 9 || $0 == 10 || $0 == 13 })
    else { return nil }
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

    self.tla = tla
    self.isFair = isFair
    self.isClosed = isClosed
    self.commentRange = commentRange
    self.markerRange = markerRange
    self.marker = RawSyntax(
      RawTokenSyntax(kind: .keyword, spelling: Array(source[markerRange]), leadingTrivia: dashes.leadingTrivia)
    )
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
    let bodyOpen = try expect("{", code: "plusCal.unsupportedStatement")
    let loop = try parseWhileStmt()
    let bodyClose = try expect("}", code: "plusCal.unsupportedStatement")
    let close = try expect("}")
    guard tla.currentToken.tokenKind == .endOfFile else {
      throw diagnostic("plusCal.trailingAlgorithmSource", "Unexpected source before the comment delimiter.")
    }

    // EOF owns trivia within the bounded TLA+ view. The physical comment
    // closer owns those same bytes when the view is placed in the full file.
    let trailingTrivia = tla.currentToken.leadingTrivia
    _ = tla.consumeAnyToken()
    let opener = RawSyntax(RawTokenSyntax(kind: .delimiter, spelling: [40, 42]))
    let closer = RawSyntax(RawTokenSyntax(kind: .delimiter, spelling: [42, 41], leadingTrivia: trailingTrivia))
    return RawSyntax(.plusCalAlgorithm, [opener, marker, name, open, variable, bodyOpen, loop, bodyClose, close, closer])
  }

  private mutating func parseVariableDecl() throws(ParseDiagnostic) -> RawSyntax {
    let code = "plusCal.unsupportedVariableDeclaration"
    guard at("variable", kind: .identifier) || at("variables", kind: .identifier) else {
      throw diagnostic(code, "Expected one initialized variable.")
    }
    let keyword = consumeKeyword()
    let name = try expectIdentifier()
    let equals = try expect("=", code: code)
    let initial = try parseExpression(stoppingBefore: [";", ","])
    let semicolon = try expect(";", code: code)
    return RawSyntax(.plusCalVariableDecl, [keyword, name, equals, initial, semicolon])
  }

  private mutating func parseWhileStmt() throws(ParseDiagnostic) -> RawSyntax {
    let code = "plusCal.unsupportedStatement"
    let label = try expectStatementIdentifier(
      code: code, message: "Expected a label before the while statement."
    )
    let colon = try expect(":", code: code)
    if at("+") || at("-") {
      throw diagnostic("plusCal.unsupportedFairness", "Fairness annotations on labels are outside the supported grammar.")
    }
    guard at("while", kind: .identifier) else {
      throw diagnostic(code, "Expected a while statement.")
    }
    let whileKeyword = consumeKeyword()
    let leftParen = try expect("(")
    let condition = try parseExpression(stoppingBefore: [")"])
    let rightParen = try expect(")")
    let open = try expect("{", code: code)
    let assignment = try parseAssignmentStmt()
    let close = try expect("}", code: code)
    var fields = [label, colon, whileKeyword, leftParen, condition, rightParen, open, assignment, close]
    if at(";") {
      fields.append(tla.consumeAnyToken())
    }
    return RawSyntax(.plusCalWhileStmt, fields)
  }

  private mutating func parseAssignmentStmt() throws(ParseDiagnostic) -> RawSyntax {
    let code = "plusCal.unsupportedStatement"
    let target = try expectStatementIdentifier(code: code, message: "Expected an assignment to an identifier.")
    let assign = try expect(":=", code: code)
    let value = try parseExpression(stoppingBefore: [";", "}", "||"])
    var fields = [target, assign, value]
    if at(";") {
      fields.append(tla.consumeAnyToken())
    } else if at("||") {
      throw diagnostic(code, "Simultaneous assignments are outside the supported grammar.")
    }
    return RawSyntax(.plusCalAssignmentStmt, fields)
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

  private func diagnostic(_ code: String, _ message: String) -> ParseDiagnostic {
    let token = tla.currentToken
    return ParseDiagnostic(code: code, message: message, range: token.offset..<(token.offset + token.spelling.count))
  }
}
