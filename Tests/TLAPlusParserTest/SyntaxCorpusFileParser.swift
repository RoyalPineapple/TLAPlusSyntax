//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
// Ported from tlaplus's test/util/SyntaxCorpusFileParser.java at tlaplus
// 5e4bb0c (MIT License, LICENSES/TLAPlus.txt): reads the corpus files of
// test/tla2sany/corpus and test/pcal/parser/corpus.
//
//===----------------------------------------------------------------------===//

import Foundation

struct CorpusParseError: Error, CustomStringConvertible {
  var description: String
  init(_ description: String) { self.description = description }
}

enum SyntaxCorpusFileParser {
  private enum TokenKind: Equatable {
    case identifier
    case lparen
    case rparen
    case colon
  }

  private struct Token {
    var lexeme: String
    var kind: TokenKind
  }

  private static func tokenize(_ input: String) throws -> [Token] {
    var tokens: [Token] = []
    var lexeme: String? = nil
    for scalar in input.unicodeScalars {
      let category = scalar.properties.generalCategory
      let isLetter = [.uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter]
        .contains(category)
      if isLetter || category == .decimalNumber || scalar == "_" {
        lexeme = (lexeme ?? "") + String(scalar)
        continue
      }
      if let finished = lexeme {
        tokens.append(Token(lexeme: finished, kind: .identifier))
        lexeme = nil
      }
      if scalar.properties.isWhitespace {
        continue
      } else if scalar == ":" {
        tokens.append(Token(lexeme: ":", kind: .colon))
      } else if scalar == "(" {
        tokens.append(Token(lexeme: "(", kind: .lparen))
      } else if scalar == ")" {
        tokens.append(Token(lexeme: ")", kind: .rparen))
      } else {
        throw CorpusParseError("Unhandled char \(scalar)")
      }
    }
    if let finished = lexeme {
      tokens.append(Token(lexeme: finished, kind: .identifier))
    }
    return tokens
  }

  private struct ParserState {
    var current = 0
    let tokens: [Token]

    var isAtEnd: Bool { current == tokens.count }

    func check(_ kind: TokenKind) -> Bool {
      !isAtEnd && tokens[current].kind == kind
    }

    mutating func consume(_ kind: TokenKind) throws -> Token {
      guard check(kind) else {
        throw CorpusParseError("Expected \(kind) at token \(current)")
      }
      current += 1
      return tokens[current - 1]
    }
  }

  private static func parseAst(_ parser: inout ParserState) throws -> AstNode {
    _ = try parser.consume(.lparen)
    let nodeKind = try parser.consume(.identifier)
    guard AstNode.isKind(nodeKind.lexeme) else {
      throw CorpusParseError("Unknown AST node kind \(nodeKind.lexeme)")
    }
    let node = AstNode(nodeKind.lexeme)
    while !parser.isAtEnd && !parser.check(.rparen) {
      if parser.check(.lparen) {
        node.addChild(try parseAst(&parser))
      } else {
        let fieldName = try parser.consume(.identifier).lexeme
        _ = try parser.consume(.colon)
        node.addField(fieldName, try parseAst(&parser))
      }
    }
    _ = try parser.consume(.rparen)
    return node
  }

  static func parseAst(_ input: String) throws -> AstNode {
    var parser = ParserState(tokens: try tokenize(input))
    let tree = try parseAst(&parser)
    guard parser.isAtEnd else {
      throw CorpusParseError("Unparsed tokens remain")
    }
    return tree
  }

  struct CorpusTest: CustomStringConvertible {
    enum Attribute: String, CaseIterable {
      case skip
      case error
    }

    let file: URL
    let name: String
    let tlaplusInput: String
    let expectedAst: AstNode?
    let attributes: [Attribute]

    init(file: URL, header: String, tlaplusInput: String, expectedAst: String) throws {
      self.file = file
      let lines = header.split(separator: "\n", omittingEmptySubsequences: false)
        .map { $0.hasSuffix("\r") ? String($0.dropLast()) : String($0) }
      self.name = lines.prefix { !$0.hasPrefix(":") }.joined(separator: "\n")
        .trimmingCharacters(in: .whitespacesAndNewlines)
      self.attributes = try lines.filter { $0.hasPrefix(":") }.map { tag in
        let tagName = tag.trimmingCharacters(in: .whitespaces).dropFirst().lowercased()
        guard let attribute = Attribute(rawValue: tagName) else {
          throw CorpusParseError("Invalid test attribute \(tag)")
        }
        return attribute
      }
      self.tlaplusInput = tlaplusInput
      self.expectedAst = attributes.contains(.error) ? nil : try parseAst(expectedAst)
    }

    var description: String { name }
  }

  /// `^===+\|\|\|\r?\n(?<testName>.*?(?=\r?\n===+\|\|\|))\r?\n===+\|\|\|\r?\n`
  /// (multiline, dot matches newline).
  private static let headerRegex = try! NSRegularExpression(
    pattern: #"^===+\|\|\|\r?\n(.*?(?=\r?\n===+\|\|\|))\r?\n===+\|\|\|\r?\n"#,
    options: [.anchorsMatchLines, .dotMatchesLineSeparators]
  )

  /// `^---+\|\|\|\r?\n` (multiline).
  private static let separatorRegex = try! NSRegularExpression(
    pattern: #"^---+\|\|\|\r?\n"#,
    options: [.anchorsMatchLines]
  )

  static func corpusTests(file: URL, content: String) throws -> [CorpusTest] {
    let text = content as NSString
    let whole = NSRange(location: 0, length: text.length)
    let headers = headerRegex.matches(in: content, range: whole)
    var separators = separatorRegex.matches(in: content, range: whole)[...]
    var tests: [CorpusTest] = []
    for (index, header) in headers.enumerated() {
      let testName = text.substring(with: header.range(at: 1))
      // Java's Matcher.find continues after the previous separator match.
      guard let separator = separators.popFirst() else {
        throw CorpusParseError("\(file.path): Test \(testName) does not have separator")
      }
      let headerEnd = header.range.upperBound
      let input = text.substring(with: NSRange(location: headerEnd, length: separator.range.location - headerEnd))
      let astEnd = index + 1 < headers.count ? headers[index + 1].range.location : text.length
      let ast = text.substring(with: NSRange(location: separator.range.upperBound, length: astEnd - separator.range.upperBound))
      tests.append(try CorpusTest(file: file, header: testName, tlaplusInput: input, expectedAst: ast))
    }
    if tests.isEmpty {
      throw CorpusParseError("\(file.path): Failed to find any tests")
    }
    return tests
  }

  static func allTests(under corpusDirectory: URL) throws -> [CorpusTest] {
    let files = FileManager.default.enumerator(at: corpusDirectory, includingPropertiesForKeys: nil)!
      .compactMap { $0 as? URL }
      .filter { $0.pathExtension == "txt" }
      .sorted { $0.path < $1.path }
    return try files.flatMap { file in
      try corpusTests(file: file, content: String(contentsOf: file, encoding: .utf8))
    }
  }
}
