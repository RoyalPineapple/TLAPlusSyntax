import TLCSyntax
import TLAPlusSyntax

/// Reads TLC configuration source into a byte-preserving tree.
public struct Parser {
  private static let maximumDiagnostics = 100
  private static let maximumSetDepth = 128

  private var lexer: Lexer
  private var diagnostics: [ParseDiagnostic] = []

  public static func parse(source: String) -> ConfigurationSyntax {
    parse(source: Array(source.utf8))
  }

  public static func parse(source: [UInt8]) -> ConfigurationSyntax {
    var parser = Parser(lexer: Lexer(source))
    return parser.parseConfiguration()
  }

  private mutating func parseConfiguration() -> ConfigurationSyntax {
    var children: [RawSyntax] = []
    while !atEOF {
      if let kind = directiveKind {
        children.append(parseDirective(kind))
      } else {
        diagnose("tlc.expectedDirective", "Expected a TLC configuration directive.")
        var unexpected: [RawSyntax] = []
        repeat {
          unexpected.append(consume())
        } while !atSectionBoundary
        children.append(RawSyntax(.unexpectedNodes, unexpected))
      }
    }
    children.append(consume())
    return ConfigurationSyntax(children: children, diagnostics: diagnostics)
  }

  private mutating func parseDirective(_ kind: DirectiveKind) -> RawSyntax {
    var fields = [consume()]
    if kind.isConstantList {
      while !atSectionBoundary {
        if atWord || at("!") || at("(") || atAssignmentOperator {
          fields.append(parseConstantBinding())
        } else {
          fields.append(consumeUnexpected("tlc.expectedConstantBinding", "Expected a constant binding."))
        }
      }
    } else if kind.isNameList {
      while !atSectionBoundary {
        if atWord {
          fields.append(RawSyntax(.tlcValue, [consume()]))
        } else {
          fields.append(consumeUnexpected("tlc.expectedName", "Expected a name in the directive."))
        }
      }
    } else {
      if kind == .checkDeadlock {
        if atBoolean {
          fields.append(RawSyntax(.tlcValue, [consume()]))
        } else {
          diagnoseMissing("tlc.expectedBoolean", "Expected 'TRUE' or 'FALSE' after 'CHECK_DEADLOCK'.")
          fields.append(RawSyntax(.tlcValue, [missing(.keyword, "TRUE")]))
        }
      } else {
        fields.append(RawSyntax(.tlcValue, [expectWord()]))
      }
      if !atSectionBoundary {
        diagnose("tlc.unexpectedDirectiveToken", "Expected the next configuration directive.")
        var unexpected: [RawSyntax] = []
        repeat {
          unexpected.append(consume())
        } while !atSectionBoundary
        fields.append(RawSyntax(.unexpectedNodes, unexpected))
      }
    }
    return RawSyntax(.tlcDirective, fields)
  }

  private mutating func parseConstantBinding() -> RawSyntax {
    var fields = [expectWord()]
    while at("!") {
      fields.append(consume())
      fields.append(expectWord())
    }
    let hasArguments = at("(")
    if hasArguments {
      fields.append(contentsOf: parseArguments())
    }
    let isOverride = at("<-")
    let isEquality = at("=")
    if atAssignmentOperator {
      if hasArguments && isOverride {
        diagnose("tlc.invalidOverrideOperator", "Expected '=' after the constant arguments.")
      }
      fields.append(consume())
    } else {
      diagnoseMissing("tlc.expectedAssignmentOperator", "Expected '=' or '<-' in the constant binding.")
      fields.append(missing(.punctuation, "="))
    }
    if at("[") {
      fields.append(consume())
      let closingBracket = lexer.peek()
      if isOverride, directiveKind != nil, closingBracket.tokenKind == .punctuation, closingBracket.text == "]" {
        fields.append(consume(as: .identifier))
      } else {
        fields.append(expectWord())
      }
      fields.append(expect("]", code: "tlc.missingRightSquare"))
    } else if at("[]") {
      let brackets = lexer.currentToken
      let offset = brackets.offset + 1
      record(ParseDiagnostic(code: "tlc.expectedName", message: "Expected a module name.", range: offset..<offset))
      _ = consume()
      fields.append(RawSyntax(RawTokenSyntax(kind: .punctuation, spelling: [91], leadingTrivia: brackets.leadingTrivia)))
      fields.append(missing(.identifier))
      fields.append(.leaf("]"))
    }
    if isOverride && at("{") {
      diagnose("tlc.expectedOverrideTarget", "Expected a single token as the override target.")
      fields.append(missingValue(preserving: consumeOpaqueSet()))
    } else if isOverride, directiveKind != nil, !lexer.currentToken.leadingTrivia.contains(where: { $0 == 10 || $0 == 13 }) {
      // The override takes one token. A directive on the next line remains a recovery boundary.
      fields.append(consumeDirectiveAsValue())
    } else if isOverride {
      fields.append(parseScalarValue(allowNegative: false))
    } else {
      fields.append(parseValue(allowingModelValueNames: isEquality))
    }
    return RawSyntax(.tlcConstantBinding, fields)
  }

  private mutating func parseArguments() -> [RawSyntax] {
    var fields = [consume()]
    repeat {
      fields.append(parseValue())
      if at(",") {
        fields.append(consume())
      } else if canStartValue && !atBindingStart {
        diagnoseMissing("tlc.missingComma", "Expected ',' between constant arguments.")
        fields.append(missing(.punctuation, ","))
      } else {
        break
      }
    } while true
    fields.append(expect(")", code: "tlc.missingRightParen"))
    return fields
  }

  private mutating func parseValue(allowingModelValueNames: Bool = false) -> RawSyntax {
    guard at("{") else {
      if allowingModelValueNames, atContextualEqualityName { return consumeDirectiveAsValue() }
      return parseScalarValue()
    }
    var frames = [[consume()]]
    var expectsElement = true
    while let last = frames.indices.last {
      if expectsElement && allowingModelValueNames && atContextualSetElement {
        frames[last].append(consumeDirectiveAsValue())
      } else if expectsElement && !(atValueBoundary && frames[last].count == 1) {
        if at("{") {
          if frames.count == Self.maximumSetDepth {
            diagnose("tlc.maximumSetDepth", "Set nesting exceeds the parser limit.")
            frames[last].append(missingValue(preserving: consumeOpaqueSet()))
          } else {
            frames.append([consume()])
            continue
          }
        } else {
          frames[last].append(parseScalarValue())
        }
      }
      let nextIsModelValue = allowingModelValueNames && atContextualSetElement
      if at("}") || (atValueBoundary && !nextIsModelValue) {
        var fields = frames.removeLast()
        fields.append(expect("}", code: "tlc.missingRightBrace"))
        let value = RawSyntax(.tlcValue, fields)
        guard let parent = frames.indices.last else { return value }
        frames[parent].append(value)
        expectsElement = false
      } else if at(",") {
        frames[last].append(consume())
        expectsElement = true
      } else if canStartValue || nextIsModelValue {
        diagnoseMissing("tlc.missingComma", "Expected ',' between set elements.")
        frames[last].append(missing(.punctuation, ","))
        expectsElement = true
      } else {
        frames[last].append(consumeUnexpected("tlc.unexpectedSetToken", "Expected a set element or '}'."))
        expectsElement = false
      }
    }
    preconditionFailure("Incomplete set frame")
  }

  private var atContextualEqualityName: Bool {
    guard directiveKind != nil, !lexer.currentToken.leadingTrivia.contains(where: { $0 == 10 || $0 == 13 }) else {
      return false
    }
    let following = lexer.peek()
    if following.tokenKind == .endOfFile || DirectiveKind(rawValue: following.text) != nil { return true }
    // A word with its own assignment punctuation can start the next binding.
    // A plain payload word instead gives the directive its own recovery role.
    guard following.tokenKind == .identifier || following.tokenKind == .keyword,
      following.text != "TRUE", following.text != "FALSE"
    else { return false }
    let afterWord = lexer.peekAfterNext()
    return afterWord.tokenKind == .punctuation && ["=", "<-", "!", "("].contains(afterWord.text)
  }

  private var atContextualSetElement: Bool {
    guard directiveKind != nil else { return false }
    let following = lexer.peek()
    return following.tokenKind == .punctuation && (following.text == "," || following.text == "}")
  }

  private mutating func consumeDirectiveAsValue() -> RawSyntax {
    RawSyntax(.tlcValue, [consume(as: .identifier)])
  }

  private mutating func consumeOpaqueSet() -> [RawSyntax] {
    var depth = 0
    var tokens: [RawSyntax] = []
    repeat {
      if at("{") { depth += 1 }
      if at("}") { depth -= 1 }
      tokens.append(consume())
    } while depth > 0 && !atSectionBoundary
    return tokens
  }

  private mutating func parseScalarValue(allowNegative: Bool = true) -> RawSyntax {
    if !atValueBoundary {
      if atWord {
        return RawSyntax(.tlcValue, [consume()])
      }
      if atBoolean || lexer.currentToken.tokenKind == .integer || lexer.currentToken.tokenKind == .stringLiteral {
        return RawSyntax(.tlcValue, [consume()])
      }
      if allowNegative && at("-") {
        let minus = consume()
        if lexer.currentToken.tokenKind == .integer {
          return RawSyntax(.tlcValue, [minus, consume()])
        }
        diagnoseMissing("tlc.expectedInteger", "Expected an integer after '-'.")
        return RawSyntax(.tlcValue, [minus, missing(.integer)])
      }
    }
    diagnoseMissing("tlc.expectedValue", "Expected a configuration value.")
    if atValueBoundary || at(",") { return missingValue() }
    return missingValue(preserving: [consume()])
  }

  private var atEOF: Bool { lexer.currentToken.tokenKind == .endOfFile }
  private var directiveKind: DirectiveKind? { lexer.directiveKind }
  private var atSectionBoundary: Bool { atEOF || directiveKind != nil }
  private var atBoolean: Bool { lexer.tokenKind == .keyword && directiveKind == nil }
  private var atWord: Bool { lexer.tokenKind == .identifier }
  private var atAssignmentOperator: Bool { at("=") || at("<-") }
  private var atBindingStart: Bool {
    guard atWord else { return false }
    let next = lexer.peek()
    return next.tokenKind == .punctuation && ["=", "<-", "!", "("].contains(next.text)
  }
  private var atValueBoundary: Bool {
    atSectionBoundary || atBindingStart || at("}") || at(")") || at("]") || atAssignmentOperator
  }
  private var canStartValue: Bool {
    atWord || atBoolean || lexer.currentToken.tokenKind == .integer || lexer.currentToken.tokenKind == .stringLiteral
      || at("-") || at("{")
  }

  private func at(_ text: String) -> Bool {
    lexer.currentToken.tokenKind == .punctuation && lexer.currentToken.text == text
  }

  private mutating func consume(as kind: TokenKind? = nil) -> RawSyntax {
    for diagnostic in lexer.currentToken.diagnostics { record(diagnostic) }
    return lexer.consumeAnyToken(as: kind)
  }

  private mutating func consumeUnexpected(_ code: String, _ message: String) -> RawSyntax {
    diagnose(code, message)
    return RawSyntax(.unexpectedNodes, [consume()])
  }

  private mutating func expectWord() -> RawSyntax {
    if atWord { return consume() }
    diagnoseMissing("tlc.expectedName", "Expected a name.")
    return missing(.identifier)
  }

  private mutating func expect(_ spelling: String, code: String) -> RawSyntax {
    if at(spelling) { return consume() }
    diagnoseMissing(code, "Expected '\(spelling)'.")
    return missing(.punctuation, spelling)
  }

  private func missing(_ kind: TokenKind, _ spelling: String = "") -> RawSyntax {
    RawSyntax(RawTokenSyntax(kind: kind, spelling: Array(spelling.utf8), presence: .missing))
  }

  private func missingValue(preserving tokens: [RawSyntax] = []) -> RawSyntax {
    let invalid = tokens.isEmpty ? [] : [RawSyntax(.unexpectedNodes, tokens)]
    return RawSyntax(.tlcValue, invalid + [missing(.identifier)])
  }

  private mutating func diagnose(_ code: String, _ message: String) {
    let token = lexer.currentToken
    record(ParseDiagnostic(code: code, message: message, range: token.offset..<(token.offset + token.spelling.count)))
  }

  private mutating func diagnoseMissing(_ code: String, _ message: String) {
    let token = lexer.currentToken
    let offset = token.offset - token.leadingTrivia.count
    record(ParseDiagnostic(code: code, message: message, range: offset..<offset))
  }

  private mutating func record(_ diagnostic: ParseDiagnostic) {
    if diagnostics.count < Self.maximumDiagnostics { diagnostics.append(diagnostic) }
  }
}
