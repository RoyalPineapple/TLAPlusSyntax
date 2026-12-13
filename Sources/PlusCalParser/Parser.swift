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
  private static let maximumDiagnosticCount = 100
  private static let maximumStatementNestingLevel = 128

  private var tla: TLAPlusParser.Parser
  private let marker: RawSyntax
  private let isClosed: Bool
  private let commentRange: Range<Int>
  private let commentContent: ArraySlice<UInt8>
  private let markerRange: Range<Int>
  private var diagnostics: [ParseDiagnostic] = []
  private var dialect: AlgorithmSyntax.Dialect?

  /// Retains the complete file even when the algorithm is missing or unsupported.
  public static func parse(source: [UInt8]) -> PlusCalSyntax.SourceFileSyntax {
    parse(source: source, algorithmEnd: nil)
  }

  /// Parse a document whose enclosing comment also contains a prose epilogue.
  /// The supplied UTF-8 position must immediately follow the algorithm's final
  /// token. The parser verifies that boundary and preserves the entire comment.
  public static func parseDocument(
    source: [UInt8], algorithmEnd: AbsolutePosition
  ) -> PlusCalSyntax.SourceFileSyntax {
    parse(source: source, algorithmEnd: algorithmEnd.utf8Offset)
  }

  private static func parse(source: [UInt8], algorithmEnd: Int?) -> PlusCalSyntax.SourceFileSyntax {
    let structure = TLAPlusParser.Parser.sourceStructure(in: source)
    var algorithm: RawSyntax?
    var algorithmRange: Range<Int>?
    var diagnostics: [ParseDiagnostic] = []
    var dialect: AlgorithmSyntax.Dialect?

    for comment in structure.comments {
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
        algorithm = try parser.parseAlgorithm(source: source, algorithmEnd: algorithmEnd)
      } catch {
        parser.recordDiagnostic(error)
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
      diagnostics: Array(diagnostics.prefix(Self.maximumDiagnosticCount)),
      translationRegion: algorithmRange.flatMap {
        translationRegion(
          in: source, owning: $0, blockComments: structure.comments.map(\.range),
          moduleBoundaries: structure.moduleBoundaries
        )
      },
      dialect: dialect
    )
  }

  private init?(source: [UInt8], commentRange: Range<Int>, isClosed: Bool) {
    let content = source[(commentRange.lowerBound + 2)..<(commentRange.upperBound - (isClosed ? 2 : 0))]
    guard let match = Self.findMarker(in: content, source: source) else { return nil }
    self.tla = match.parser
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
    in content: ArraySlice<UInt8>, source: [UInt8], startsLine: Bool = true
  ) -> (parser: TLAPlusParser.Parser, range: Range<Int>)? {
    var offset = content.startIndex
    var depth = 0
    var canStartMarker = startsLine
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
  ) -> (parser: TLAPlusParser.Parser, range: Range<Int>)? {
    var tla = TLAPlusParser.Parser(
      source, startingAt: offset, endingBefore: end
    )
    let dashes = tla.currentToken
    guard dashes.tokenKind == .punctuation, dashes.text == "--" else { return nil }
    _ = tla.consumeAnyToken()

    guard tla.currentToken.tokenKind == .identifier, tla.currentToken.leadingTrivia.isEmpty else { return nil }
    if tla.currentToken.text == "fair" {
      _ = tla.consumeAnyToken()
    }
    let keyword = tla.currentToken
    guard keyword.tokenKind == .identifier, keyword.text == "algorithm" else { return nil }
    let markerRange = dashes.offset..<(keyword.offset + keyword.spelling.count)
    _ = tla.consumeAnyToken()
    return (tla, markerRange)
  }

  private mutating func parseAlgorithm(source: [UInt8], algorithmEnd: Int?) throws(ParseDiagnostic) -> RawSyntax {
    let name = try expectIdentifier()
    dialect = at("{") ? .c : .p
    if !isClosed {
      throw ParseDiagnostic(
        code: "plusCal.unterminatedAlgorithmComment",
        message: "Expected '*)' to close the algorithm comment.",
        range: commentRange.upperBound..<commentRange.upperBound
      )
    }
    let payload: (fields: [RawSyntax], end: Int)
    if dialect == .p {
      payload = try parsePAlgorithmBody()
    } else {
      payload = try parseCAlgorithmBody()
    }
    let end = payload.end
    let trailingTrivia: [UInt8]
    if let algorithmEnd {
      guard end == algorithmEnd else {
        throw ParseDiagnostic(
          code: "plusCal.algorithmBoundaryMismatch", message: "Expected the algorithm to end at the supplied position.",
          range: end..<end
        )
      }
      let suffix = commentContent[end...]
      if let match = Self.findMarker(in: suffix, source: source, startsLine: false) {
        throw ParseDiagnostic(
          code: "plusCal.extraAlgorithm", message: "Expected a single embedded algorithm.", range: match.range
        )
      }
      trailingTrivia = Array(suffix)
    } else {
      trailingTrivia = try consumeTrailingCommentTrivia()
    }
    let opener = RawSyntax(RawTokenSyntax(kind: .delimiter, spelling: [40, 42]))
    let closer = RawSyntax(RawTokenSyntax(kind: .delimiter, spelling: [42, 41], leadingTrivia: trailingTrivia))
    return RawSyntax(.plusCalAlgorithm, [opener, marker, name] + payload.fields + [closer])
  }

  private mutating func parseCAlgorithmBody() throws(ParseDiagnostic) -> (fields: [RawSyntax], end: Int) {
    let open = try expect("{")
    var fields = [open]
    fields.append(contentsOf: try parseAlgorithmDeclarations())
    let body: [RawSyntax]
    if atProcessDeclStart {
      body = [try parseProcessList()]
    } else {
      let bodyOpen = try expect("{", code: "plusCal.unsupportedStatement")
      let statements = try parseStatementList(isSequentialBody: true)
      let bodyClose = try expectClosingStatementBrace(code: "plusCal.unsupportedStatement")
      body = [bodyOpen, Self.foldingSingleWhileLabel(in: statements), bodyClose]
    }
    let end = tla.currentToken.offset + tla.currentToken.spelling.count
    let close = try expectClosingStatementBrace()
    fields.append(contentsOf: body)
    fields.append(close)
    return (fields, end)
  }

  private mutating func parsePAlgorithmBody() throws(ParseDiagnostic) -> (fields: [RawSyntax], end: Int) {
    var fields = try parseAlgorithmDeclarations()
    if atProcessDeclStart {
      fields.append(try parseProcessList())
    } else {
      fields.append(try expectKeyword("begin", code: "plusCal.unsupportedDialect"))
      fields.append(Self.foldingSingleWhileLabel(in: try parseStatementList(isSequentialBody: true)))
    }
    fields.append(try expectKeyword("end"))
    var end = tla.currentToken.offset + tla.currentToken.spelling.count
    fields.append(try expectKeyword("algorithm"))
    if at(";") {
      end = tla.currentToken.offset + tla.currentToken.spelling.count
      fields.append(tla.consumeAnyToken())
    }
    return (fields, end)
  }

  private mutating func parseAlgorithmDeclarations() throws(ParseDiagnostic) -> [RawSyntax] {
    var fields: [RawSyntax] = []
    if atVariableDeclStart { fields.append(try parseVariableDecl()) }
    if at("define", kind: .identifier) { fields.append(try parseDefinitionBlock()) }
    if let macros = try parseMacroList() { fields.append(macros) }
    var procedures: [RawSyntax] = []
    while at("procedure", kind: .identifier) {
      procedures.append(try parseProcedureDecl())
    }
    if !procedures.isEmpty { fields.append(RawSyntax(.plusCalProcedureList, procedures)) }
    return fields
  }

  private mutating func consumeTrailingCommentTrivia() throws(ParseDiagnostic) -> [UInt8] {
    let first = tla.currentToken
    let start = first.offset - first.leadingTrivia.count
    if first.tokenKind != .endOfFile {
      let unexpected = diagnostic("plusCal.trailingAlgorithmSource", "Unexpected source before the comment delimiter.")
      guard first.leadingTrivia.contains(where: { $0 == 10 || $0 == 13 }) else { throw unexpected }
      // The lexer already owns whitespace and nested or line comments. Star
      // decorations are the only tokens that can appear among that trivia.
      repeat {
        let token = tla.currentToken
        guard token.tokenKind == .punctuation, token.spelling.allSatisfy({ $0 == 42 }) else { throw unexpected }
        _ = tla.consumeAnyToken()
      } while tla.currentToken.tokenKind != .endOfFile
    }
    _ = tla.consumeAnyToken()
    return Array(commentContent[start...])
  }

  private static let variableDeclarationBoundaries: Set<String> = [
    "begin", "define", "macro", "procedure", "process", "fair",
  ]
  // The translator requires a separator before a C body or a macro. In
  // particular, a left brace can begin a set anywhere an operand is expected.
  private static let variableInitializerTerminators = variableDeclarationBoundaries.subtracting(["macro"])
    .union([",", ";", "}"])
  private static let procedureLocalInitializerTerminators: Set<String> = ["begin", ",", ";", "}"]

  private var atVariableDeclStart: Bool {
    at("variable", kind: .identifier) || at("variables", kind: .identifier)
  }

  private func atVariableDeclEnd(isProcedureLocal: Bool) -> Bool {
    at("{") || at("}") || tla.currentToken.tokenKind == .endOfFile
      || (isProcedureLocal ? at("begin", kind: .identifier) : Self.variableDeclarationBoundaries.contains(tla.currentToken.text))
  }

  private mutating func parseVariableDecl(isProcedureLocal: Bool = false) throws(ParseDiagnostic) -> RawSyntax {
    guard atVariableDeclStart else {
      throw diagnostic("plusCal.unsupportedVariableDeclaration", "Expected a variable declaration.")
    }
    let keyword = consumeKeyword()
    guard !atVariableDeclEnd(isProcedureLocal: isProcedureLocal) else {
      throw diagnostic("plusCal.unsupportedVariableDeclaration", "Expected a variable binding after the declaration keyword.")
    }
    var bindings: [RawSyntax] = []
    repeat {
      bindings.append(try parseVariableBinding(isProcedureLocal: isProcedureLocal))
    } while !atVariableDeclEnd(isProcedureLocal: isProcedureLocal)
    return RawSyntax(.plusCalVariableDecl, [keyword, RawSyntax(.plusCalVariableBindingList, bindings)])
  }

  private mutating func parseVariableBinding(isProcedureLocal: Bool) throws(ParseDiagnostic) -> RawSyntax {
    var fields = [try expectIdentifier()]
    if at("=") || (!isProcedureLocal && at("\\in")) {
      fields.append(tla.consumeAnyToken())
      let terminators = isProcedureLocal ? Self.procedureLocalInitializerTerminators : Self.variableInitializerTerminators
      if terminators.contains(tla.currentToken.text) {
        fields.append(recoverMissingExpression("Expected a TLA+ expression to initialize the variable."))
      } else {
        fields.append(try parseExpression(stoppingBefore: terminators))
      }
    } else if !at(","), !at(";"), !atVariableDeclEnd(isProcedureLocal: isProcedureLocal) {
      throw diagnostic("plusCal.unsupportedVariableDeclaration", "Expected an initializer or the end of the variable binding.")
    }
    if at(",") || at(";") {
      fields.append(tla.consumeAnyToken())
    }
    return RawSyntax(.plusCalVariableBinding, fields)
  }

  private mutating func parseDefinitionBlock() throws(ParseDiagnostic) -> RawSyntax {
    let isPStyle = dialect == .p
    var fields = [consumeKeyword()]
    if !isPStyle { fields.append(try expect("{", code: "plusCal.missingDefinitionBlockOpen")) }
    var definitions: [RawSyntax] = []
    let ending = isPStyle ? "end" : "}"
    let endingKind: TokenKind = isPStyle ? .identifier : .punctuation
    while !at(ending, kind: endingKind), tla.currentToken.tokenKind != .endOfFile {
      let start = tla.currentToken.offset - tla.currentToken.leadingTrivia.count
      let unsupported = diagnostic(
        "plusCal.unsupportedDefinition", "Expected a named TLA+ operator or indexed function definition."
      )
      guard let definition = tla.parseEmbeddedDefinition(stoppingBefore: ending, kind: endingKind),
        definition.kind == .operatorDeclaration || definition.kind == .functionDeclaration
      else {
        throw unsupported
      }
      diagnoseExpressionDelimiterIdentifiers(in: Syntax(root: definition, offset: start))
      definitions.append(definition)
    }
    fields.append(RawSyntax(.plusCalDefinitionList, definitions))
    let code = "plusCal.missingDefinitionBlockClose"
    if isPStyle {
      fields.append(try expectKeyword("end", code: code))
      fields.append(try expectKeyword("define", code: code))
    } else {
      fields.append(try expect("}", code: code))
    }
    if at(";") { fields.append(tla.consumeAnyToken()) }
    return RawSyntax(.plusCalDefinitionBlock, fields)
  }

  private mutating func parseMacroDecl() throws(ParseDiagnostic) -> RawSyntax {
    let code = "plusCal.invalidMacroDeclaration"
    let keyword = consumeKeyword()
    let name = try expectIdentifier(code: code)
    let leftParen = try expect("(", code: code)
    var parameters: [RawSyntax] = []
    if !at(")") {
      repeat {
        parameters.append(try expectIdentifier(code: code))
        guard at(",") else { break }
        parameters.append(tla.consumeAnyToken())
      } while true
    }
    let rightParen = try expect(")", code: code)
    var fields = [keyword, name, leftParen, RawSyntax(.plusCalMacroParameterList, parameters), rightParen]
    fields.append(contentsOf: try parseDeclaredBody(endingWith: "macro", code: code, isMacroBody: true))
    return RawSyntax(.plusCalMacroDecl, fields)
  }

  private mutating func parseMacroList() throws(ParseDiagnostic) -> RawSyntax? {
    var macros: [RawSyntax] = []
    while at("macro", kind: .identifier) {
      macros.append(try parseMacroDecl())
    }
    return macros.isEmpty ? nil : RawSyntax(.plusCalMacroDeclList, macros)
  }

  private mutating func parseProcedureDecl() throws(ParseDiagnostic) -> RawSyntax {
    let code = "plusCal.invalidProcedureDeclaration"
    var fields = [consumeKeyword(), try expectIdentifier(code: code), try expect("(", code: code)]
    fields.append(try parseProcedureParameters())
    fields.append(try expect(")", code: code))
    if atVariableDeclStart { fields.append(try parseVariableDecl(isProcedureLocal: true)) }
    fields.append(contentsOf: try parseDeclaredBody(endingWith: "procedure", code: code))
    return RawSyntax(.plusCalProcedureDecl, fields)
  }

  private mutating func parseProcedureParameters() throws(ParseDiagnostic) -> RawSyntax {
    let code = "plusCal.invalidProcedureParameter"
    var parameters: [RawSyntax] = []
    if !at(")") {
      repeat {
        var binding = [try expectIdentifier(code: code)]
        if at("=") {
          binding.append(tla.consumeAnyToken())
          if at(",") || at(")") {
            binding.append(recoverMissingExpression("Expected a TLA+ expression for the procedure parameter default."))
          } else {
            binding.append(try parseExpression(stoppingBefore: [",", ")"]))
          }
        }
        let isLast = at(")")
        if !isLast { binding.append(try expect(",", code: code)) }
        parameters.append(RawSyntax(.plusCalVariableBinding, binding))
        if isLast { break }
      } while true
    }
    return RawSyntax(.plusCalVariableBindingList, parameters)
  }

  private var atProcessDeclStart: Bool {
    at("process", kind: .identifier) || at("fair", kind: .identifier)
  }

  private mutating func parseProcessList() throws(ParseDiagnostic) -> RawSyntax {
    var processes: [RawSyntax] = []
    repeat {
      processes.append(try parseProcessDecl())
    } while atProcessDeclStart
    return RawSyntax(.plusCalProcessList, processes)
  }

  private mutating func parseProcessDecl() throws(ParseDiagnostic) -> RawSyntax {
    let code = "plusCal.invalidProcessDeclaration"
    let isPStyle = dialect == .p
    var fields: [RawSyntax] = []
    if at("fair", kind: .identifier) {
      fields.append(consumeKeyword())
      if at("+") { fields.append(tla.consumeAnyToken()) }
    }
    guard at("process", kind: .identifier) else {
      throw diagnostic(code, "Expected 'process' after its fairness modifier.")
    }
    fields.append(consumeKeyword())
    if !isPStyle { fields.append(try expect("(", code: code)) }
    fields.append(try expectIdentifier(code: code))
    guard at("=") || at("\\in") else {
      throw diagnostic(code, "Expected '=' or '\\in' in the process binding.")
    }
    fields.append(tla.consumeAnyToken())
    let boundaries: Set<String> = isPStyle ? ["variable", "variables", "begin"] : [")"]
    if boundaries.contains(tla.currentToken.text) {
      fields.append(recoverMissingExpression("Expected a TLA+ expression for the process binding."))
    } else {
      fields.append(try parseExpression(stoppingBefore: boundaries))
    }
    if !isPStyle { fields.append(try expect(")", code: code)) }
    if atVariableDeclStart { fields.append(try parseVariableDecl()) }
    fields.append(contentsOf: try parseDeclaredBody(
      endingWith: "process", code: code, openingBraceCode: "plusCal.unsupportedStatement"
    ))
    return RawSyntax(.plusCalProcessDecl, fields)
  }

  private mutating func parseDeclaredBody(
    endingWith keyword: String,
    code: String,
    isMacroBody: Bool = false,
    openingBraceCode: String? = nil
  ) throws(ParseDiagnostic) -> [RawSyntax] {
    var fields: [RawSyntax] = []
    if dialect == .p {
      fields.append(try expectKeyword("begin", code: code))
      fields.append(try parseStatementList(isMacroBody: isMacroBody))
      fields.append(try expectKeyword("end", code: code))
      fields.append(try expectKeyword(keyword, code: code))
    } else {
      fields.append(try expect("{", code: openingBraceCode ?? code))
      fields.append(try parseStatementList(isMacroBody: isMacroBody))
      fields.append(try expectClosingStatementBrace(code: code))
    }
    if at(";") { fields.append(tla.consumeAnyToken()) }
    return fields
  }

  private static func foldingSingleWhileLabel(in body: RawSyntax) -> RawSyntax {
    let statements = body.children
    guard statements.count == 1, statements[0].kind == .plusCalLabeledStmt else { return body }
    let labeled = statements[0].children
    guard labeled.count == 3, labeled[2].kind == .plusCalWhileStmt else { return body }
    let loop = RawSyntax(.plusCalWhileStmt, Array(labeled.prefix(2)) + labeled[2].children)
    return RawSyntax(.plusCalStatementList, [loop])
  }

  private mutating func parseWhileHeader() throws(ParseDiagnostic) -> [RawSyntax] {
    let code = "plusCal.unsupportedStatement"
    guard at("while", kind: .identifier) else {
      throw diagnostic(code, "Expected a while statement.")
    }
    let whileKeyword = consumeKeyword()
    if dialect == .p {
      let condition = try parsePCondition(endingBefore: "do", statement: "while")
      return [whileKeyword, condition, try expectKeyword("do", code: code)]
    }
    let leftParen = try expect("(")
    let condition = try parseExpression(stoppingBefore: [")"])
    let rightParen = try expect(")")
    return [whileKeyword, leftParen, condition, rightParen]
  }

  private struct StatementFrame {
    enum Alternative: Equatable { case none, branch, nested }

    struct Choice {
      var clauses: [RawSyntax] = []
      var clauseHeader: [RawSyntax]
      var isBraced: Bool
    }

    let kind: SyntaxKind
    var header: [RawSyntax]
    let label: [RawSyntax]
    var parentStatements: [RawSyntax]
    let isInWith: Bool
    let endKeywords: Set<String>
    var isBraced = false
    var alternative: Alternative = .none
    var choice: Choice?
    var elsifHeader: [RawSyntax]?

    var bodyIsBraced: Bool { choice?.isBraced ?? isBraced }

    var bodyEndKeywords: Set<String> {
      if bodyIsBraced { return [] }
      if choice != nil { return endKeywords.union(["or"]) }
      if kind == .plusCalIfStmt, alternative == .none { return endKeywords.union(["else"]) }
      return endKeywords
    }
  }

  private mutating func parseStatementList(
    isMacroBody: Bool = false, isSequentialBody: Bool = false
  ) throws(ParseDiagnostic) -> RawSyntax {
    let code = "plusCal.unsupportedStatement"
    let isPStyle = dialect == .p
    var frames: [StatementFrame] = []
    // A sequential outer loop used to be parsed separately. Preserve the same
    // nesting budget for the statements inside it when using a shared stack.
    var nestingDepth: Int {
      frames.count - (isSequentialBody && frames.first?.kind == .plusCalWhileStmt ? 1 : 0)
    }
    var statements: [RawSyntax] = []
    while true {
      let isBareBody = !isPStyle && frames.last?.bodyIsBraced == false
      let endKeywords: Set<String>
      let atBlockEnd: Bool
      if isPStyle {
        let isThenArm = frames.last?.kind == .plusCalIfStmt && frames.last?.alternative == StatementFrame.Alternative.none
        if isThenArm {
          endKeywords = ["end", "elsif", "else"]
        } else if frames.last?.choice != nil {
          endKeywords = ["end", "or"]
        } else {
          endKeywords = ["end"]
        }
        atBlockEnd = atStatementEndKeyword(in: endKeywords)
      } else {
        endKeywords = frames.last?.bodyEndKeywords ?? []
        atBlockEnd = at("}")
      }
      if atBlockEnd || tla.currentToken.tokenKind == .endOfFile
        || (isBareBody && (!statements.isEmpty || atStatementEndKeyword(in: endKeywords)))
      {
        let atIncompleteStandaloneBlock = frames.last?.kind == .plusCalBlockStmt
          && tla.currentToken.tokenKind == .endOfFile
        let atEmptyPElse = isPStyle && atBlockEnd && frames.last?.kind == .plusCalIfStmt
          && frames.last?.alternative == .branch
        guard !statements.isEmpty || atIncompleteStandaloneBlock || atEmptyPElse else {
          if frames.last?.choice != nil {
            throw diagnostic("plusCal.invalidEitherClause", "Expected a statement in the either clause.")
          }
          throw diagnostic(code, "Expected at least one statement in the block.")
        }
        let body = RawSyntax(.plusCalStatementList, statements)
        guard var frame = frames.popLast() else { return body }
        if var choice = frame.choice {
          choice.clauseHeader.append(body)
          if choice.isBraced {
            choice.clauseHeader.append(try expectClosingStatementBrace(code: code))
            if atSemicolonBeforeKeyword("or") { choice.clauseHeader.append(tla.consumeAnyToken()) }
          }
          choice.clauses.append(RawSyntax(.plusCalEitherClause, choice.clauseHeader))
          if at("or", kind: .identifier) {
            let orKeyword = consumeKeyword()
            startEitherClause(in: &choice, orKeyword: orKeyword)
            frame.choice = choice
            frames.append(frame)
            statements = []
            continue
          }
          guard choice.clauses.count >= 2 else {
            throw diagnostic("plusCal.invalidEitherClause", "Expected 'or' and another either clause.")
          }
          frame.header.append(RawSyntax(.plusCalEitherClauseList, choice.clauses))
          if isPStyle {
            try finishPStatement(in: &frame)
          } else if choice.isBraced {
            try finishStatement(&frame.header, endKeywords: frame.endKeywords)
          }
          frame.parentStatements.append(Self.labeled(RawSyntax(frame.kind, frame.header), with: frame.label))
          statements = frame.parentStatements
          continue
        }
        if isPStyle {
          if let elsifHeader = frame.elsifHeader {
            frame.header.append(RawSyntax(.plusCalElsifClause, elsifHeader + [body]))
            frame.elsifHeader = nil
          } else {
            frame.header.append(body)
          }
          if frame.kind == .plusCalIfStmt, frame.alternative == .none,
            at("elsif", kind: .identifier) || at("else", kind: .identifier)
          {
            if at("elsif", kind: .identifier) {
              let keyword = consumeKeyword()
              let condition = try parsePCondition(endingBefore: "then", statement: "elsif")
              frame.elsifHeader = [keyword, condition, try expectKeyword("then")]
            } else {
              frame.header.append(consumeKeyword())
              frame.alternative = .branch
            }
            frames.append(frame)
            statements = []
            continue
          }
          try finishPStatement(in: &frame)
          frame.parentStatements.append(Self.labeled(RawSyntax(frame.kind, frame.header), with: frame.label))
          statements = frame.parentStatements
          continue
        }
        frame.header.append(body)
        if frame.isBraced { frame.header.append(try expectClosingStatementBrace(code: code)) }
        if frame.kind == .plusCalIfStmt, frame.alternative == .none, frame.isBraced,
          atSemicolonBeforeKeyword("else")
        {
          frame.header.append(tla.consumeAnyToken())
        }
        if frame.kind == .plusCalIfStmt, frame.alternative == .none, at("else", kind: .identifier) {
          frame.header.append(consumeKeyword())
          if at("if", kind: .identifier) {
            let header = try parseIfHeader()
            try checkStatementNesting(depth: nestingDepth + 2)
            frame.alternative = .nested
            frames.append(frame)
            var alternative = StatementFrame(
              kind: .plusCalIfStmt, header: header, label: [], parentStatements: [],
              isInWith: frame.isInWith, endKeywords: frame.endKeywords
            )
            startStatementBody(in: &alternative)
            frames.append(alternative)
          } else {
            frame.alternative = .branch
            startStatementBody(in: &frame)
            frames.append(frame)
          }
          statements = []
          continue
        }
        if frame.isBraced { try finishStatement(&frame.header, endKeywords: frame.endKeywords) }
        var statement = RawSyntax(frame.kind, frame.header)
        while frames.last?.alternative == .nested {
          frame = frames.removeLast()
          frame.header.append(statement)
          statement = RawSyntax(frame.kind, frame.header)
        }
        frame.parentStatements.append(Self.labeled(statement, with: frame.label))
        statements = frame.parentStatements
        continue
      }

      let start = tla.currentToken.offset
      let isInWith = frames.last?.isInWith == true
      let label: [RawSyntax]
      if atIdentifier(followedBy: ":") {
        guard !isMacroBody, !isInWith else {
          throw diagnostic(code, "Labels inside this block are outside the supported grammar.")
        }
        label = try parseStatementLabel()
      } else {
        label = []
      }
      if let (kind, header) = try parseNestedStatementHeader(allowsWhile: !isMacroBody && !isInWith) {
        try checkStatementNesting(depth: nestingDepth + 1)
        var frame = StatementFrame(
          kind: kind, header: header, label: label, parentStatements: statements,
          isInWith: isInWith || kind == .plusCalWithStmt, endKeywords: endKeywords
        )
        if kind == .plusCalEitherStmt {
          var choice = StatementFrame.Choice(clauseHeader: [], isBraced: false)
          startEitherClause(in: &choice)
          frame.choice = choice
        } else if kind == .plusCalBlockStmt {
          frame.isBraced = true
        } else if !isPStyle {
          startStatementBody(in: &frame)
        }
        frames.append(frame)
        statements = []
      } else {
        let statement = try parseSimpleStatement(endKeywords: endKeywords, allowsGoto: !isMacroBody)
        statements.append(Self.labeled(statement, with: label))
      }
      guard tla.currentToken.offset > start else {
        throw diagnostic(code, "Expected a statement in the block.")
      }
    }
  }

  private mutating func finishPStatement(in frame: inout StatementFrame) throws(ParseDiagnostic) {
    let closingKeyword: String
    switch frame.kind {
    case .plusCalIfStmt: closingKeyword = "if"
    case .plusCalWithStmt: closingKeyword = "with"
    case .plusCalEitherStmt: closingKeyword = "either"
    default: closingKeyword = "while"
    }
    frame.header.append(try expectKeyword("end"))
    frame.header.append(try expectKeyword(closingKeyword))
    try finishStatement(&frame.header, endKeywords: frame.endKeywords)
  }

  private mutating func startStatementBody(in frame: inout StatementFrame) {
    frame.isBraced = at("{")
    if frame.isBraced { frame.header.append(tla.consumeAnyToken()) }
  }

  private mutating func startEitherClause(in choice: inout StatementFrame.Choice, orKeyword: RawSyntax? = nil) {
    choice.clauseHeader = orKeyword.map { [$0] } ?? []
    choice.isBraced = dialect != .p && at("{")
    if choice.isBraced { choice.clauseHeader.append(tla.consumeAnyToken()) }
  }

  private func checkStatementNesting(depth: Int) throws(ParseDiagnostic) {
    if depth >= Self.maximumStatementNestingLevel {
      throw diagnostic("plusCal.maximumStatementNestingLevel", "Statement nesting exceeds the parser limit.")
    }
  }

  private mutating func parseNestedStatementHeader(allowsWhile: Bool) throws(ParseDiagnostic) -> (SyntaxKind, [RawSyntax])? {
    if dialect == .c, at("{") { return (.plusCalBlockStmt, [tla.consumeAnyToken()]) }
    guard tla.currentToken.tokenKind == .identifier else { return nil }
    switch tla.currentToken.text {
    case "with": return (.plusCalWithStmt, try parseWithHeader())
    case "if": return (.plusCalIfStmt, try parseIfHeader())
    case "either": return (.plusCalEitherStmt, [consumeKeyword()])
    case "while":
      guard allowsWhile else {
        throw diagnostic("plusCal.unsupportedStatement", "While statements inside this block are outside the supported grammar.")
      }
      return (.plusCalWhileStmt, try parseWhileHeader())
    default: return nil
    }
  }

  private mutating func parseIfHeader() throws(ParseDiagnostic) -> [RawSyntax] {
    let code = "plusCal.unsupportedStatement"
    let keyword = consumeKeyword()
    if dialect == .p {
      let condition = try parsePCondition(endingBefore: "then", statement: "if")
      return [keyword, condition, try expectKeyword("then", code: code)]
    }
    let leftParen = try expect("(", code: code)
    let condition: RawSyntax
    if at(")") {
      condition = recoverMissingExpression("Expected a TLA+ expression for the if condition.")
    } else {
      condition = try parseExpression(stoppingBefore: [")"])
    }
    let rightParen = try expect(")", code: code)
    return [keyword, leftParen, condition, rightParen]
  }

  private mutating func parsePCondition(endingBefore keyword: String, statement: String) throws(ParseDiagnostic) -> RawSyntax {
    if at(keyword, kind: .identifier) {
      return recoverMissingExpression("Expected a TLA+ expression for the \(statement) condition.")
    }
    return try parseExpression(stoppingBefore: [keyword])
  }

  private mutating func parseStatementLabel() throws(ParseDiagnostic) -> [RawSyntax] {
    let code = "plusCal.unsupportedStatement"
    if LabeledStmtSyntax.implicitLabels.contains(tla.currentToken.text) {
      throw diagnostic(code, "The implicit labels Done and Error cannot label a statement.")
    }
    var fields = [try expectStatementIdentifier(code: code, message: "Expected a statement label.")]
    fields.append(try expect(":", code: code))
    if at("+") || at("-") {
      fields.append(tla.consumeAnyToken())
    }
    return fields
  }

  private static func labeled(_ statement: RawSyntax, with label: [RawSyntax]) -> RawSyntax {
    label.isEmpty ? statement : RawSyntax(.plusCalLabeledStmt, label + [statement])
  }

  private mutating func parseSimpleStatement(endKeywords: Set<String>, allowsGoto: Bool) throws(ParseDiagnostic) -> RawSyntax {
    if at("await", kind: .identifier) || at("when", kind: .identifier) {
      return try parseExpressionStatement(
        .plusCalGuardStmt, endKeywords: endKeywords, missingMessage: "Expected a TLA+ expression for the guard."
      )
    }
    if at("print", kind: .identifier) {
      return try parseExpressionStatement(
        .plusCalPrintStmt, endKeywords: endKeywords, missingMessage: "Expected a TLA+ expression for print."
      )
    }
    if at("assert", kind: .identifier) {
      return try parseExpressionStatement(
        .plusCalAssertStmt, endKeywords: endKeywords, missingMessage: "Expected a TLA+ expression for the assertion."
      )
    }
    if at("goto", kind: .identifier) {
      guard allowsGoto else {
        throw diagnostic("plusCal.unsupportedStatement", "A goto statement cannot appear in a macro body.")
      }
      return try parseGotoStmt(endKeywords: endKeywords)
    }
    if at("call", kind: .identifier) {
      return try parseInvocation(.plusCalCallStmt, endKeywords: endKeywords)
    }
    if at("skip", kind: .identifier) || at("return", kind: .identifier) {
      let kind: SyntaxKind = at("return", kind: .identifier) ? .plusCalReturnStmt : .plusCalSkipStmt
      var fields = [consumeKeyword()]
      try finishStatement(&fields, endKeywords: endKeywords)
      return RawSyntax(kind, fields)
    }
    if atIdentifier(followedBy: "(") {
      return try parseInvocation(.plusCalMacroCallStmt, endKeywords: endKeywords)
    }
    return try parseAssignmentStmt(endKeywords: endKeywords)
  }

  private mutating func parseGotoStmt(endKeywords: Set<String>) throws(ParseDiagnostic) -> RawSyntax {
    let keyword = consumeKeyword()
    let target: RawSyntax
    if tla.currentToken.tokenKind == .stringLiteral, GotoStmtSyntax.quotedTarget(from: tla.currentToken.text) != nil {
      target = tla.consumeAnyToken()
    } else {
      target = try expectStatementIdentifier(code: "plusCal.invalidGotoTarget", message: "Expected a goto label.")
    }
    var fields = [keyword, target]
    try finishStatement(&fields, endKeywords: endKeywords)
    return RawSyntax(.plusCalGotoStmt, fields)
  }

  private mutating func parseAssignmentStmt(endKeywords: Set<String>) throws(ParseDiagnostic) -> RawSyntax {
    var first = try parseAssignmentFields(endKeywords: endKeywords, code: "plusCal.unsupportedStatement")
    guard at("||") else {
      try finishStatement(&first, endKeywords: endKeywords)
      return RawSyntax(.plusCalAssignmentStmt, first)
    }
    var group = [RawSyntax(.plusCalAssignmentStmt, first)]
    while at("||") {
      group.append(tla.consumeAnyToken())
      let member = try parseAssignmentFields(endKeywords: endKeywords, code: "plusCal.invalidMultipleAssignment")
      group.append(RawSyntax(.plusCalAssignmentStmt, member))
    }
    try finishStatement(&group, endKeywords: endKeywords)
    return RawSyntax(.plusCalMultipleAssignmentStmt, group)
  }

  private mutating func parseAssignmentFields(
    endKeywords: Set<String>, code: String
  ) throws(ParseDiagnostic) -> [RawSyntax] {
    let target = try parseAssignmentTarget(code: code)
    let assign = try expect(":=", code: code)
    let value = try parseStatementExpression(
      stoppingBefore: [";", "}", "||"], endKeywords: endKeywords,
      allowingPreviousValue: target.kind == .plusCalIndexedAssignmentTarget || target.kind == .plusCalAssignmentPath,
      missingMessage: "Expected a TLA+ expression after ':='."
    )
    return [target, assign, value]
  }

  private mutating func parseAssignmentTarget(code: String) throws(ParseDiagnostic) -> RawSyntax {
    let name = try expectStatementIdentifier(code: code, message: "Expected an assignment to an identifier.")
    var components: [RawSyntax] = []
    while at("[") || at("[]") || at(".") {
      if at(".") {
        let period = tla.consumeAnyToken()
        let field = try expectAssignmentFieldName()
        components.append(RawSyntax(.plusCalAssignmentField, [period, field]))
      } else {
        components.append(try parseAssignmentIndex())
      }
    }
    guard let first = components.first else { return name }
    if components.count == 1, first.kind == .plusCalAssignmentIndex, first.children.count == 3 {
      return RawSyntax(.plusCalIndexedAssignmentTarget, [name] + first.children)
    }
    return RawSyntax(.plusCalAssignmentPath, [name] + components)
  }

  private mutating func expectAssignmentFieldName() throws(ParseDiagnostic) -> RawSyntax {
    let field = tla.currentToken
    guard field.tokenKind == .identifier || field.tokenKind == .keyword || at("_"),
      let name = try? RecordFieldNameSyntax(validating: field.text), name.allowsExceptPath
    else {
      throw diagnostic("plusCal.invalidAssignmentTarget", "Expected a record field after '.'.")
    }
    _ = tla.consumeAnyToken()
    return RawSyntax(RawTokenSyntax(kind: .identifier, spelling: field.spelling, leadingTrivia: field.leadingTrivia))
  }

  private mutating func parseAssignmentIndex() throws(ParseDiagnostic) -> RawSyntax {
    // The shared TLA+ lexer reads adjacent brackets as the temporal
    // operator. In a target they delimit a missing index instead.
    if at("[]") {
      let brackets = tla.currentToken
      _ = tla.consumeAnyToken()
      let rightOffset = brackets.offset + 1
      recordDiagnostic(ParseDiagnostic(
        code: "plusCal.invalidExpression", message: "Expected a TLA+ expression for the assignment index.",
        range: rightOffset..<(rightOffset + 1)
      ))
      let left = RawSyntax(RawTokenSyntax(kind: .punctuation, spelling: [91], leadingTrivia: brackets.leadingTrivia))
      return RawSyntax(.plusCalAssignmentIndex, [
        left, RawSyntax(.expression(.missing), []), .leaf("]"),
      ])
    }
    let code = "plusCal.invalidAssignmentTarget"
    let leftSquare = try expect("[", code: code)
    var fields = [leftSquare]
    repeat {
      if at("]") || at(",") || at(":=") {
        fields.append(recoverMissingExpression("Expected a TLA+ expression for the assignment index."))
      } else {
        fields.append(try parseExpression(stoppingBefore: ["]", ",", ":="], afterIndexSeparator: true))
      }
      guard at(",") else { break }
      fields.append(tla.consumeAnyToken())
    } while true
    if at(":=") {
      recordDiagnostic(diagnostic(code, "Expected ']' to close the assignment index."))
      fields.append(RawSyntax(RawTokenSyntax(kind: .punctuation, spelling: [93], presence: .missing)))
    } else {
      fields.append(try expect("]", code: code))
    }
    return RawSyntax(.plusCalAssignmentIndex, fields)
  }

  private mutating func parseExpressionStatement(
    _ kind: SyntaxKind, endKeywords: Set<String>, missingMessage: String
  ) throws(ParseDiagnostic) -> RawSyntax {
    let keyword = consumeKeyword()
    let condition = try parseStatementExpression(
      stoppingBefore: [";", "}"], endKeywords: endKeywords,
      missingMessage: missingMessage
    )
    var fields = [keyword, condition]
    try finishStatement(&fields, endKeywords: endKeywords)
    return RawSyntax(kind, fields)
  }

  private mutating func parseWithHeader() throws(ParseDiagnostic) -> [RawSyntax] {
    let code = "plusCal.invalidWithBinding"
    let isPStyle = dialect == .p
    let end = isPStyle ? "do" : ")"
    let endKind: TokenKind = isPStyle ? .identifier : .punctuation
    var header = [consumeKeyword()]
    if !isPStyle { header.append(try expect("(", code: code)) }
    var bindings: [RawSyntax] = []
    repeat {
      let name = try expectIdentifier(code: code)
      guard at("=") || at("\\in") else {
        throw diagnostic(code, "Expected '=' or '\\in' in the with binding.")
      }
      let bindingOperator = tla.consumeAnyToken()
      let domain: RawSyntax
      if at(end, kind: endKind) || at(",") || at(";") {
        domain = recoverMissingExpression("Expected a TLA+ expression for the with binding.")
      } else {
        domain = try parseExpression(stoppingBefore: [end, ",", ";"])
      }
      var fields = [name, bindingOperator, domain]
      if at(",") || at(";") { fields.append(tla.consumeAnyToken()) }
      bindings.append(RawSyntax(.plusCalVariableBinding, fields))
    } while !at(end, kind: endKind)
    header.append(RawSyntax(.plusCalVariableBindingList, bindings))
    if isPStyle {
      header.append(try expectKeyword(end, code: code))
    } else {
      header.append(try expect(end, code: code))
    }
    return header
  }

  private mutating func parseInvocation(_ kind: SyntaxKind, endKeywords: Set<String>) throws(ParseDiagnostic) -> RawSyntax {
    let isProcedure = kind == .plusCalCallStmt
    let callee = isProcedure ? "procedure" : "macro"
    let code = isProcedure ? "plusCal.invalidProcedureCall" : "plusCal.invalidMacroCall"
    var fields: [RawSyntax] = []
    if isProcedure { fields.append(consumeKeyword()) }
    fields.append(try expectStatementIdentifier(
      code: isProcedure ? code : "plusCal.unsupportedStatement", message: "Expected a \(callee) name."
    ))
    fields.append(try expect("(", code: code))
    let boundaries = endKeywords.union([";", "}"])
    let terminators = boundaries.union([",", ")"])
    var arguments: [RawSyntax] = []
    if !at(")"), !boundaries.contains(tla.currentToken.text) {
      repeat {
        if terminators.contains(tla.currentToken.text) {
          arguments.append(recoverMissingExpression("Expected a TLA+ expression for the \(callee) argument."))
        } else {
          arguments.append(try parseExpression(stoppingBefore: terminators))
        }
        guard at(",") else { break }
        arguments.append(tla.consumeAnyToken())
      } while true
    }
    fields.append(RawSyntax(.plusCalMacroArgumentList, arguments))
    if boundaries.contains(tla.currentToken.text) {
      recordDiagnostic(diagnostic(code, "Expected ')' to close the \(callee) argument list."))
      fields.append(RawSyntax(RawTokenSyntax(kind: .punctuation, spelling: [41], presence: .missing)))
    } else {
      fields.append(try expect(")", code: code))
    }
    try finishStatement(&fields, endKeywords: endKeywords)
    return RawSyntax(kind, fields)
  }

  private mutating func finishStatement(_ fields: inout [RawSyntax], endKeywords: Set<String>) throws(ParseDiagnostic) {
    if at(";") {
      fields.append(tla.consumeAnyToken())
    } else if !at("}"), !(dialect == .c && at("{")), tla.currentToken.tokenKind != .endOfFile,
      !atStatementEndKeyword(in: endKeywords)
    {
      throw diagnostic("plusCal.missingStatementSeparator", "Expected ';' before the next statement.")
    }
  }

  private mutating func expectClosingStatementBrace(
    code: String = "plusCal.unexpectedToken"
  ) throws(ParseDiagnostic) -> RawSyntax {
    if tla.currentToken.tokenKind == .endOfFile {
      recordDiagnostic(diagnostic("plusCal.missingRightBrace", "Expected '}' before the end of the algorithm comment."))
      return RawSyntax(RawTokenSyntax(kind: .punctuation, spelling: [125], presence: .missing))
    }
    return try expect("}", code: code)
  }

  private func atStatementEndKeyword(in endKeywords: Set<String>) -> Bool {
    tla.currentToken.tokenKind == .identifier && endKeywords.contains(tla.currentToken.text)
  }

  private mutating func parseStatementExpression(
    stoppingBefore terminators: Set<String>, endKeywords: Set<String>, allowingPreviousValue: Bool = false,
    missingMessage: String
  ) throws(ParseDiagnostic) -> RawSyntax {
    if terminators.contains(tla.currentToken.text) || atStatementEndKeyword(in: endKeywords) {
      return recoverMissingExpression(missingMessage)
    }
    let boundaries = terminators.union(endKeywords)
    guard let expression = tla.parseExpression(
      stoppingBefore: boundaries, allowingPreviousValue: allowingPreviousValue
    ) else {
      if atIdentifier(followedBy: ":=") || atIdentifier(followedBy: ":") || atIdentifier(followedBy: "(")
        || atIdentifier(followedBy: "[") || atIdentifier(followedBy: "[]") || atIdentifier(followedBy: ".")
      {
        throw diagnostic("plusCal.missingStatementSeparator", "Expected ';' before the next statement.")
      }
      throw diagnostic("plusCal.invalidExpression", "Expected a supported TLA+ expression.")
    }
    diagnoseExpressionDelimiterIdentifiers(in: expression)
    return expression._syntaxNode.raw
  }

  private func atIdentifier(followedBy punctuation: String) -> Bool {
    guard tla.currentToken.tokenKind == .identifier else { return false }
    let next = tla.peek()
    return next.tokenKind == .punctuation && next.text == punctuation
  }

  private func atSemicolonBeforeKeyword(_ keyword: String) -> Bool {
    guard at(";") else { return false }
    let next = tla.peek()
    return next.tokenKind == .identifier && next.text == keyword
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

  private mutating func expectKeyword(
    _ text: String,
    code: String = "plusCal.unexpectedToken"
  ) throws(ParseDiagnostic) -> RawSyntax {
    guard at(text, kind: .identifier) else {
      throw diagnostic(code, "Expected '\(text)'.")
    }
    return consumeKeyword()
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

  private mutating func parseExpression(
    stoppingBefore terminators: Set<String>, afterIndexSeparator: Bool = false
  ) throws(ParseDiagnostic) -> RawSyntax {
    guard let expression = tla.parseExpression(stoppingBefore: terminators) else {
      throw diagnostic("plusCal.invalidExpression", "Expected a supported TLA+ expression.")
    }
    diagnoseExpressionDelimiterIdentifiers(in: expression, afterIndexSeparator: afterIndexSeparator)
    return expression._syntaxNode.raw
  }

  private mutating func diagnoseExpressionDelimiterIdentifiers(
    in expression: some SyntaxProtocol, afterIndexSeparator: Bool = false
  ) {
    guard let token = PlusCalExpressionBoundary.firstDelimiter(in: expression, afterIndexSeparator: afterIndexSeparator)
    else { return }
    let start = token.positionAfterSkippingLeadingTrivia.utf8Offset
    recordDiagnostic(ParseDiagnostic(
      code: "plusCal.invalidExpression", message: "Unexpected PlusCal delimiter '\(token.text)' in a TLA+ expression.",
      range: start..<(start + token.spelling.count)
    ))
  }

  private mutating func recoverMissingExpression(_ message: String) -> RawSyntax {
    recordDiagnostic(diagnostic("plusCal.invalidExpression", message))
    return RawSyntax(.expression(.missing), [])
  }

  private mutating func recordDiagnostic(_ diagnostic: ParseDiagnostic) {
    if diagnostics.count < Self.maximumDiagnosticCount {
      diagnostics.append(diagnostic)
    }
  }

  private func diagnostic(_ code: String, _ message: String) -> ParseDiagnostic {
    let token = tla.currentToken
    return ParseDiagnostic(code: code, message: message, range: token.offset..<(token.offset + token.spelling.count))
  }
}
