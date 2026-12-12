import TLAPlusSyntax

extension Parser {
  /// Follow SANY's numbered proof production through the closing QED step.
  mutating func parseStructuredProof() -> RawSyntax {
    var steps: [RawSyntax] = []
    if let keyword = consume(if: .keyword, "PROOF") {
      steps.append(keyword)
    }
    var proofLevel: Int?
    var loopProgress = LoopProgressCondition()
    while !hasAbandonedParsing, atProofStepStart || atProofMarkerMissingEnd, hasProgressed(&loopProgress) {
      guard let level = Int(peek().text), proofLevel == nil || level == proofLevel else {
        abandonParsing("unsupportedProof", "Expected a flat sequence of steps at one numeric proof level.")
        break
      }
      proofLevel = level
      let marker = parseProofStepMarker()
      var fields = [marker]
      let qed = consume(if: .keyword, "QED")
      let isUseOrHide = qed == nil && atUseOrHideKeyword
      if let qed {
        fields.append(RawSyntax(.proofQed, [qed]))
      } else if isUseOrHide {
        fields.append(parseUseOrHide(inProof: true))
      } else if atUnsupportedProofStep {
        abandonParsing("unsupportedProofStep", "Expected an assertion, USE, HIDE, or QED.")
        fields.append(RawSyntax(.expression(.missing), []))
      } else {
        fields.append(parseSequenceExpression())
      }
      if !hasAbandonedParsing {
        if atTerminalProofStart {
          if isUseOrHide {
            diagnose("unexpectedStepProof", "Expected the next proof step after USE or HIDE.")
          }
          fields.append(parseTerminalProof(allowingStepReferences: true))
        } else if at(.keyword, "PROOF") {
          abandonParsing("unsupportedProof", "Nested proofs are outside the supported grammar.")
        }
      }
      steps.append(RawSyntax(.proofStep, fields))
      if qed != nil { return RawSyntax(.structuredProof, steps) }
    }
    if !hasAbandonedParsing {
      diagnoseMissing("missingProofQed", "Expected a numbered QED step to close the proof.")
    }
    return RawSyntax(.structuredProof, steps)
  }

  private var atUnsupportedProofStep: Bool {
    if atDefinitionStart || atParameterizedDefinitionStart { return true }
    return at(.keyword)
      && ["INSTANCE", "DEFINE", "HAVE", "WITNESS", "TAKE", "SUFFICES", "CASE", "PICK", "ASSUME"]
        .contains(currentToken.text)
  }

  private mutating func parseProofStepMarker() -> RawSyntax {
    var fields = [consumeAnyToken(), consumeAnyToken()]
    fields.append(expect(.punctuation, ">", diagnostic: "missingProofMarkerEnd"))
    if Self.isContiguousProofName(currentToken) {
      fields.append(consumeAnyToken())
    }
    while Self.isContiguousProofDots(currentToken) {
      fields.append(consumeAnyToken())
    }
    return RawSyntax(.proofStepMarker, fields)
  }

  private var atProofMarkerMissingEnd: Bool {
    guard at(.punctuation, "<") else { return false }
    var lookahead = lexemes
    guard let level = lookahead.next(), level.tokenKind == .integer, level.leadingTrivia.isEmpty,
      level.spelling.allSatisfy({ (48...57).contains($0) })
    else { return false }
    return Self.isContiguousProofDots(lookahead.peek())
  }

  /// A dotted marker starts the next step. A contiguous, undotted name can be a BY fact.
  var atProofStepReference: Bool {
    guard atProofStepStart, peek().tokenKind == .integer else { return false }
    var lookahead = lexemes
    _ = lookahead.next()
    _ = lookahead.next()
    guard let name = lookahead.next(), Self.isContiguousProofName(name) else { return false }
    return !Self.isContiguousProofDots(lookahead.peek())
  }

  mutating func parseProofStepReference() -> RawSyntax {
    RawSyntax(.proofStepReference, [consumeAnyToken(), consumeAnyToken(), consumeAnyToken(), consumeAnyToken()])
  }

  private static func isContiguousProofName(_ token: Lexer.Lexeme) -> Bool {
    guard token.leadingTrivia.isEmpty, !token.spelling.isEmpty else { return false }
    return token.spelling.allSatisfy {
      (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 95
    }
  }

  private static func isContiguousProofDots(_ token: Lexer.Lexeme) -> Bool {
    token.tokenKind == .punctuation && token.leadingTrivia.isEmpty && token.spelling.allSatisfy { $0 == 46 }
  }
}
