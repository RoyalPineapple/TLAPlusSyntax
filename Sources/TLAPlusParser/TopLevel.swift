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
// Adapted for TLAPlusSyntax from swift-syntax 604.0.0.
//
//===----------------------------------------------------------------------===//

#if compiler(>=6)
@_spi(RawSyntax) internal import TLAPlusSyntax
#else
@_spi(RawSyntax) import TLAPlusSyntax
#endif

extension Parser {
  /// Consumes and returns all remaining tokens in the source file.
  mutating func consumeRemainingTokens() -> [RawSyntax] {
    var extraneousTokens = [RawSyntax]()
    while !self.at(.endOfFile) {
      extraneousTokens.append(RawSyntax(consumeAnyToken()))
    }
    return extraneousTokens
  }

  /// If the maximum nesting level has been reached, return the remaining tokens in the source file
  /// as unexpected nodes that have the `isMaximumNestingLevelOverflow` bit set.
  /// Check this in places that are likely to cause deep recursion and if this returns non-nil, abort parsing.
  mutating func remainingTokensIfMaximumNestingLevelReached() -> RawUnexpectedNodesSyntax? {
    if nestingLevel > self.maximumNestingLevel && !self.at(.endOfFile) {
      let remainingTokens = self.consumeRemainingTokens()
      return RawUnexpectedNodesSyntax(elements: remainingTokens, isMaximumNestingLevelOverflow: true, arena: self.arena)
    } else {
      return nil
    }
  }

  /// Parse the top level items in a file into a source file.
  ///
  /// This function is the true parsing entry point that the high-level
  /// ``Parser/parse(source:)`` API calls. It follows SANY's
  /// `CompilationUnit()`: the text before the first module header and after
  /// the module's closing `====` is module prose.
  mutating func parseSourceFile() -> RawSourceFileSyntax {
    // SANY's lexer starts in DEFAULT mode, which skips everything before
    // `---- MODULE`.
    self.lexemes.perform(stateTransition: .push(newState: .beforeModule), currentToken: &self.currentToken)
    self.belchDEF(previous: nil)
    let module = self.parseModule(isOutermost: true)
    let (unexpectedBeforeEndOfFileToken, endOfFile) = self.expectEndOfFile()

    return .init(
      module: module,
      unexpectedBeforeEndOfFileToken,
      endOfFile: endOfFile,
      arena: self.arena
    )
  }

  /// Faster `.expect(.endOfFile)`.
  mutating func expectEndOfFile() -> (unexpected: RawUnexpectedNodesSyntax?, endOfFileToken: RawTokenSyntax) {
    return (
      unexpected: RawUnexpectedNodesSyntax(self.consumeRemainingTokens(), arena: self.arena),
      endOfFileToken: self.consume(if: .endOfFile)!
    )
  }
}

// MARK: Modules

extension Parser {
  /// Whether the parser is at SANY's `_BM0` token, `----` `-`* ` `* `MODULE`:
  /// a separator followed by `MODULE` with only spaces between them.
  var atModuleHeader: Bool {
    mutating get {
      guard self.at(.separator) else {
        return false
      }
      let next = self.peek()
      guard next.isKeyword(.MODULE), self.currentToken.trailingTriviaText.allSatisfy({ $0 == UInt8(ascii: " ") }),
        next.leadingTriviaByteLength == 0
      else {
        return false
      }
      return true
    }
  }

  /// SANY's `Module()`: `BeginModule() Extends() Body() EndModule()`.
  mutating func parseModule(isOutermost: Bool = false) -> RawModuleDeclSyntax {
    let header = self.parseModuleHeader()
    let extendsClause = self.parseExtendsClause()
    let units = self.parseUnitList(incremental: isOutermost && (recordUnitRanges || parseLookup != nil))
    if isOutermost, self.at(.moduleEnd) {
      // The rest of the file after the outermost module is prose.
      self.lexemes.perform(stateTransition: .push(newState: .closingModule), currentToken: &self.currentToken)
    }
    let (unexpectedBeforeModuleEnd, moduleEnd) = self.expect(.moduleEnd)
    return RawModuleDeclSyntax(
      header: header,
      extendsClause: extendsClause,
      units: units,
      unexpectedBeforeModuleEnd,
      moduleEnd: moduleEnd,
      arena: self.arena
    )
  }

  /// SANY's `BeginModule()`: `---- MODULE Name ----`.
  mutating func parseModuleHeader() -> RawModuleHeaderSyntax {
    let (unexpectedBeforeOpeningDashes, openingDashes) = self.expect(.separator)
    let (unexpectedBeforeModuleKeyword, moduleKeyword) = self.expect(.keyword(.MODULE))
    let (unexpectedBeforeName, name) = self.expectName(allowingFieldNames: true)
    let (unexpectedBeforeClosingDashes, closingDashes) = self.expect(.separator)
    return RawModuleHeaderSyntax(
      unexpectedBeforeOpeningDashes,
      openingDashes: openingDashes,
      unexpectedBeforeModuleKeyword,
      moduleKeyword: moduleKeyword,
      unexpectedBeforeName,
      name: name,
      unexpectedBeforeClosingDashes,
      closingDashes: closingDashes,
      arena: self.arena
    )
  }

  /// SANY's `Extends()`: `[EXTENDS Name (, Name)*]`.
  mutating func parseExtendsClause() -> RawExtendsClauseSyntax? {
    guard let extendsKeyword = self.consume(if: .keyword(.EXTENDS)) else {
      return nil
    }
    var elements: [RawModuleNameSyntax] = []
    var keepGoing: RawTokenSyntax? = nil
    var loopProgress = LoopProgressCondition()
    repeat {
      let (unexpectedBeforeName, name) = self.expectName(allowingFieldNames: true)
      keepGoing = self.consume(if: .comma)
      elements.append(
        RawModuleNameSyntax(unexpectedBeforeName, name: name, trailingComma: keepGoing, arena: self.arena)
      )
    } while keepGoing != nil && self.hasProgressed(&loopProgress)
    return RawExtendsClauseSyntax(
      extendsKeyword: extendsKeyword,
      modules: RawModuleNameListSyntax(elements: elements, arena: self.arena),
      arena: self.arena
    )
  }

  /// SANY's `Body()`: units until none starts.
  mutating func parseUnitList(incremental: Bool = false) -> RawUnitListSyntax {
    var elements: [RawDeclSyntax] = []
    var loopProgress = LoopProgressCondition()
    while !self.at(.endOfFile, .moduleEnd), self.hasProgressed(&loopProgress) {
      if let remainingTokens = self.remainingTokensIfMaximumNestingLevelReached() {
        let missing = RawMissingDeclSyntax(
          remainingTokens,
          placeholder: self.missingToken(.identifier),
          arena: self.arena
        )
        elements.append(RawDeclSyntax(missing))
        break
      }
      let unitStart = self.lexemes.offsetToStart(self.currentToken)
      let unit = incremental ? self.parseIncrementalUnit(at: unitStart) : self.parseUnit()
      if let unit, self.lexemes.offsetToStart(self.currentToken) != unitStart {
        elements.append(unit)
      } else {
        // A unit that consumed nothing (for example a definition head
        // `belchDEF` placed at a token that cannot start one) is dropped,
        // and its tokens are skipped as unexpected, so the list always
        // progresses.
        // Not a unit: skip tokens up to the next unit or the module's end.
        elements.append(RawDeclSyntax(self.parseUnexpectedUnitTokens()))
      }
    }
    return RawUnitListSyntax(elements: elements, arena: self.arena)
  }

  /// Consumes tokens that do not start a unit, up to a token that does, as
  /// a missing unit.
  mutating func parseUnexpectedUnitTokens() -> RawMissingDeclSyntax {
    var unexpected: [RawTokenSyntax] = []
    var loopProgress = LoopProgressCondition()
    repeat {
      unexpected.append(self.consumeAnyToken())
    } while !self.at(.endOfFile, .moduleEnd) && !self.atUnitStart && self.hasProgressed(&loopProgress)
    return RawMissingDeclSyntax(
      RawUnexpectedNodesSyntax(unexpected, arena: self.arena),
      placeholder: self.missingToken(.identifier),
      arena: self.arena
    )
  }
}
