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

// TLAPlusParser adaptation: Read a TLA+ module and preserve unparsed source with a single EOF.

import TLAPlusSyntax

extension Parser {
  mutating func parseSourceFile() -> SourceFileSyntax {
    var children: [RawSyntax] = []
    if !atDelimiter(startingWith: 45), !at(.keyword, "MODULE"), !at(.endOfFile) {
      diagnose("unexpectedBeforeModule", "Unexpected source before the module header.")
      var preamble: [RawSyntax] = []
      var loopProgress = LoopProgressCondition()
      while !atModuleHeader, !at(.endOfFile), hasProgressed(&loopProgress) {
        preamble.append(consumeAnyToken())
      }
      children.append(RawSyntax(.unexpectedNodes, preamble))
    }

    if at(.endOfFile) {
      diagnoseMissing("missingModule", "Expected a module header.")
    } else {
      var module = parseModule()
      if !hasAbandonedParsing, at(.endOfFile) {
        // ModuleSyntax currently owns EOF so an edited module retains final trivia.
        module.append(consumeAnyToken())
        children.append(RawSyntax(.module, module))
        return SourceFileSyntax(children: children, diagnostics: diagnostics)
      }

      // An incomplete file can retain the parsed fields without inventing an
      // EOF for the module before the real source suffix.
      children.append(contentsOf: module)
      if !hasAbandonedParsing {
        if atModuleHeader {
          diagnose("extraModule", "Expected a single module in the file.")
        } else {
          diagnose("unexpectedAfterModule", "Unexpected source after the module terminator.")
        }
      }
    }

    if let remainder = consumeRemainingTokens() {
      children.append(remainder)
    }
    children.append(consumeAnyToken())
    return SourceFileSyntax(children: children, diagnostics: diagnostics)
  }

  /// Parse the fields before EOF in the shared module layout.
  private mutating func parseModule() -> [RawSyntax] {
    let openingDashes = expectDelimiter(startingWith: 45, spelling: "----", code: "missingModuleOpening")
    let moduleKeyword = expect(.keyword, "MODULE", diagnostic: "missingModuleKeyword")
    let name = expectIdentifier()
    let closingDashes = expectDelimiter(startingWith: 45, spelling: "----", code: "missingModuleHeaderEnd")
    let declarations = parseDeclarationList()
    var fields = [openingDashes, moduleKeyword, name, closingDashes, declarations]
    if !hasAbandonedParsing {
      fields.append(expectDelimiter(startingWith: 61, spelling: "====", code: "missingModuleEnd"))
    }
    return fields
  }

  private mutating func parseDeclarationList() -> RawSyntax {
    var declarations: [RawSyntax] = []
    if at(.keyword, "EXTENDS") {
      declarations.append(parseIdentifierList(.extendsDeclaration))
    }

    var loopProgress = LoopProgressCondition()
    while !hasAbandonedParsing, !at(.endOfFile), !atDelimiter(startingWith: 61),
      hasProgressed(&loopProgress)
    {
      if at(.keyword, "VARIABLE") || at(.keyword, "VARIABLES") {
        declarations.append(parseIdentifierList(.variablesDeclaration))
      } else if atDefinitionStart {
        let name = expectIdentifier()
        let definingToken = expect(.punctuation, "==", diagnostic: "missingDefiningOperator")
        if at(.keyword, "INSTANCE") {
          declarations.append(parseInstance(name: name, definingToken: definingToken))
          continue
        }
        let body = parseSequenceExpression()
        declarations.append(RawSyntax(.operatorDeclaration, [name, definingToken, body]))
      } else if at(.keyword, "EXTENDS") {
        diagnose("misplacedExtends", "EXTENDS must precede the module declarations.")
        declarations.append(parseIdentifierList(.extendsDeclaration))
      } else if atModuleHeader {
        abandonParsing("unsupportedNestedModule", "Nested modules are outside the supported grammar.")
      } else if at(.keyword) || at(.identifier) && ["(", "["].contains(peek().text) {
        abandonParsing("unsupportedDeclaration", "This declaration is outside the supported grammar.")
      } else {
        abandonParsing("unexpectedModuleMember", "Expected a declaration or the module terminator.")
      }
    }

    return RawSyntax(.declarationList, declarations)
  }

  private mutating func parseIdentifierList(_ kind: SyntaxKind) -> RawSyntax {
    var fields = [consumeAnyToken()]
    repeat {
      if atDefinitionStart {
        diagnoseMissing("missingIdentifier", "Expected an identifier in the declaration list.")
        fields.append(missingToken(.identifier))
        break
      }
      fields.append(expectIdentifier())
      guard let comma = consume(if: .punctuation, ",") else { break }
      fields.append(comma)
    } while true
    return RawSyntax(kind, fields)
  }

  var atDefinitionStart: Bool {
    guard at(.identifier) else { return false }
    let next = peek()
    return next.tokenKind == .punctuation && next.text == "=="
  }

  private var atModuleHeader: Bool {
    guard atDelimiter(startingWith: 45) else { return false }
    let next = peek()
    return next.tokenKind == .keyword && next.text == "MODULE"
  }

  private func atDelimiter(startingWith byte: UInt8) -> Bool {
    at(.delimiter) && currentToken.spelling.first == byte
  }

  private mutating func expectDelimiter(startingWith byte: UInt8, spelling: String, code: String) -> RawSyntax {
    if atDelimiter(startingWith: byte) {
      return consumeAnyToken()
    }
    diagnoseMissing(code, "Expected '\(spelling)'.")
    return missingToken(.delimiter, spelling)
  }
}
