import TLAPlusSyntax

extension Parser {
  /// Follow SANY's numbered proof production through the closing QED step.
  mutating func parseStructuredProof() -> RawSyntax {
    var frames = [startNumberedProof()]
    // Each iteration consumes a step, closes a proof before the same token, or stops parsing.
    while !hasAbandonedParsing {
      let index = frames.count - 1
      guard atProofStepStart || atProofMarkerMissingEnd else {
        diagnoseMissing("missingProofQed", "Expected a numbered QED step to close the proof.")
        if let root = finishNumberedProof(in: &frames) { return root }
        continue
      }
      guard let level = Int(peek().text) else {
        abandonParsing("unsupportedProof", "Expected an explicit numeric proof level.")
        break
      }
      if let currentLevel = frames[index].level, level != currentLevel {
        if index > 0, level < currentLevel {
          diagnoseMissing("missingProofQed", "Expected QED at level \(currentLevel) before the enclosing step.")
          if let root = finishNumberedProof(in: &frames) { return root }
          continue
        }
        abandonParsing("invalidProofLevel", "Expected a step at proof level \(currentLevel).")
        break
      }
      if frames[index].level == nil, index > 0, let parentLevel = frames[index - 1].level, level <= parentLevel {
        diagnose("invalidProofLevel", "Expected a subproof level greater than \(parentLevel).")
        if let root = finishNumberedProof(in: &frames) { return root }
        continue
      }
      frames[index].level = level

      let marker = parseProofStepMarker()
      var fields = [marker]
      let qed = consume(if: .keyword, "QED")
      var disallowedProofAfter: String? = nil
      if let qed {
        fields.append(RawSyntax(.proofQed, [qed]))
      } else if atUseOrHideKeyword {
        disallowedProofAfter = "USE or HIDE"
        fields.append(parseUseOrHide(inProof: true))
      } else if at(.keyword, "DEFINE") || atProofDefinitionStart {
        disallowedProofAfter = "a definition step"
        fields.append(parseProofDefinitions())
      } else if at(.keyword, "SUFFICES") {
        let keyword = consumeAnyToken()
        fields.append(RawSyntax(.proofSuffices, [keyword, parseProofAssertion()]))
      } else if at(.keyword, "CASE") {
        let keyword = consumeAnyToken()
        fields.append(RawSyntax(.proofCase, [keyword, parseSequenceExpression()]))
      } else if at(.keyword, "PICK") {
        fields.append(parsePickProofStep())
      } else if at(.keyword, "TAKE") {
        disallowedProofAfter = "TAKE"
        let keyword = consumeAnyToken()
        fields.append(RawSyntax(.proofTake, [keyword] + parseProofBindings()))
      } else if at(.keyword, "WITNESS") {
        disallowedProofAfter = "WITNESS"
        fields.append(parseWitnessProofStep())
      } else if at(.keyword, "HAVE") {
        disallowedProofAfter = "HAVE"
        let keyword = consumeAnyToken()
        fields.append(RawSyntax(.proofHave, [keyword, parseSequenceExpression()]))
      } else if at(.keyword, "INSTANCE") {
        disallowedProofAfter = "INSTANCE"
        fields.append(parseInstance())
      } else {
        fields.append(parseProofAssertion(allowingPreviousFact: frames[index].fields.last?.kind == .proofStep))
      }
      if !hasAbandonedParsing {
        let startsTerminalProof = atTerminalProofStart
        let startsNestedProof = !startsTerminalProof
          && (at(.keyword, "PROOF") || (nextNumberedProofLevel.map { $0 > level } ?? false))
        if startsTerminalProof || startsNestedProof, let disallowedProofAfter {
          diagnose("unexpectedStepProof", "Expected the next proof step after \(disallowedProofAfter).")
        }
        if startsTerminalProof {
          fields.append(parseTerminalProof(allowingStepReferences: true))
        } else if startsNestedProof {
          if frames.count < maximumNestingLevel {
            frames[index].pending = (fields, qed != nil)
            frames.append(startNumberedProof())
            continue
          }
          abandonParsing("maximumNestingLevel", "Proof nesting exceeds the parser limit.")
        }
      }
      frames[index].fields.append(RawSyntax(.proofStep, fields))
      if qed != nil, let root = finishNumberedProof(in: &frames) { return root }
    }

    while true {
      if let root = finishNumberedProof(in: &frames) { return root }
    }
  }

  private var nextNumberedProofLevel: Int? {
    guard atProofStepStart || atProofMarkerMissingEnd else { return nil }
    return Int(peek().text)
  }

  private mutating func startNumberedProof() -> NumberedProofFrame {
    var fields: [RawSyntax] = []
    if let keyword = consume(if: .keyword, "PROOF") {
      fields.append(keyword)
    }
    return NumberedProofFrame(fields: fields, level: nil, pending: nil)
  }

  /// A QED with its own subproof closes its frame once that subproof has returned.
  private func finishNumberedProof(in frames: inout [NumberedProofFrame]) -> RawSyntax? {
    while true {
      let completed = RawSyntax(.structuredProof, frames.removeLast().fields)
      guard let index = frames.indices.last else { return completed }
      let pending = frames[index].pending!
      frames[index].pending = nil
      frames[index].fields.append(RawSyntax(.proofStep, pending.fields + [completed]))
      if !pending.isQed { return nil }
    }
  }

  private var atProofDefinitionStart: Bool {
    atDefinitionStart || atParameterizedDefinitionStart || atIndexedLocalDefinitionStart
  }

  private mutating func parseProofDefinitions() -> RawSyntax {
    var fields: [RawSyntax] = []
    if let keyword = consume(if: .keyword, "DEFINE") {
      fields.append(keyword)
    }
    if !atProofDefinitionStart {
      if atProofStart || atProofMarkerMissingEnd || at(.delimiter) || at(.endOfFile) {
        diagnoseMissing("missingProofDefinition", "Expected an operator, function, or module definition after DEFINE.")
      } else {
        abandonParsing("unsupportedProofStep", "Expected a supported definition after DEFINE.")
      }
    }
    while !hasAbandonedParsing, atProofDefinitionStart {
      guard let declaration = parseDefinition() else {
        abandonParsing("unsupportedProofStep", "Expected a supported definition in the proof step.")
        break
      }
      fields.append(declaration)
    }
    return RawSyntax(.proofDefine, fields)
  }

  private mutating func parseProofAssertion(allowingPreviousFact: Bool = false) -> RawSyntax {
    if at(.keyword, "ASSUME") {
      return parseAssumeProve()
    }
    if atBoxedProofKeyword("ASSUME") {
      abandonParsing("unsupportedAssumeProve", "Boxed ASSUME/PROVE statements are outside the supported grammar.")
      return RawSyntax(.expression(.missing), [])
    }
    return parseSequenceExpression(allowingPreviousFact: allowingPreviousFact, allowingProofStepReferences: true)
  }

  private mutating func parsePickProofStep() -> RawSyntax {
    let keyword = consumeAnyToken()
    let bindings = parseProofBindings()
    let colon = hasAbandonedParsing
      ? missingToken(.punctuation, ":")
      : expect(.punctuation, ":", diagnostic: "missingPickColon")
    let statement = parseSequenceExpression()
    return RawSyntax(.proofPick, [keyword] + bindings + [colon, statement])
  }

  private mutating func parseProofBindings() -> [RawSyntax] {
    var fields: [RawSyntax] = []
    var requiresDomain = false
    repeat {
      var binding = parseBindingPrefix(after: -1, allowsMultipleNames: true, requiresDomain: requiresDomain)
      if binding.hasDomain {
        let domain = parseSequenceExpression(stoppingBefore: Self.isProofBindingSeparator)
        binding.fields.append(domain)
      }
      fields.append(RawSyntax(.quantifierBinding, binding.fields))
      guard binding.hasDomain, !hasAbandonedParsing, let comma = consume(if: .punctuation, ",") else { break }
      fields.append(comma)
      requiresDomain = true
    } while true
    return fields
  }

  private static func isProofBindingSeparator(_ token: Lexer.Lexeme) -> Bool {
    token.tokenKind == .punctuation && (token.text == "," || token.text == ":")
  }

  private mutating func parseWitnessProofStep() -> RawSyntax {
    var fields = [consumeAnyToken()]
    repeat {
      fields.append(parseSequenceExpression(stoppingBefore: { $0.tokenKind == .punctuation && $0.text == "," }))
      guard !hasAbandonedParsing, let comma = consume(if: .punctuation, ",") else { break }
      fields.append(comma)
    } while true
    return RawSyntax(.proofWitness, fields)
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

private struct NumberedProofFrame {
  var fields: [RawSyntax]
  var level: Int?
  /// A step is pending only while the next frame parses its subproof.
  var pending: (fields: [RawSyntax], isQed: Bool)?
}
