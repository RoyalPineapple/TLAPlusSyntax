import TLAPlusSyntax

extension Parser {
  /// Follow SANY's numbered proof production through the closing QED step.
  mutating func parseStructuredProof() -> RawSyntax {
    let enclosingProof = inNumberedProof
    inNumberedProof = true
    defer { inNumberedProof = enclosingProof }

    var frames = [startNumberedProof()]
    // Each iteration consumes a step, closes a proof before the same token, or stops parsing.
    while !hasAbandonedParsing {
      let index = frames.count - 1
      guard atProofStepStart || atProofMarkerMissingEnd else {
        diagnoseMissing("missingProofQed", "Expected a numbered QED step to close the proof.")
        if let root = finishNumberedProof(in: &frames) { return root }
        continue
      }
      let writtenLevel = peek().text
      let level: Int
      if writtenLevel == "*" || writtenLevel == "+" {
        // Relative markers denote the current frame. The first marker in
        // a new frame takes the next level, including after explicit PROOF.
        if let current = frames[index].level {
          guard writtenLevel == "*" else {
            abandonParsing("invalidProofLevel", "Expected '<+>' at the start of a proof.")
            break
          }
          level = current
        } else if index > 0, let parent = frames[index - 1].level {
          guard parent < Int.max else {
            abandonParsing("invalidProofLevel", "The relative proof level exceeds the supported range.")
            break
          }
          level = parent + 1
        } else {
          level = 0
        }
      } else if let explicit = Int(writtenLevel) {
        level = explicit
      } else {
        abandonParsing("unsupportedProof", "The proof level exceeds the supported range.")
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
        fields.append(parseUseOrHide())
      } else if at(.keyword, "DEFINE") || atProofDefinitionStart || at(.keyword, "LOCAL") {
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
          && (at(.keyword, "PROOF") || startsSubproof(after: level))
        if startsTerminalProof || startsNestedProof, let disallowedProofAfter {
          diagnose("unexpectedStepProof", "Expected the next proof step after \(disallowedProofAfter).")
        }
        if startsTerminalProof {
          fields.append(parseTerminalProof())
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

  private func startsSubproof(after level: Int) -> Bool {
    guard atProofStepStart || atProofMarkerMissingEnd else { return false }
    let marker = peek().text
    return marker == "+" || (Int(marker).map { $0 > level } ?? false)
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
      || atInfixDefinitionStart || unaryOperatorDefinitionKind != nil
  }

  var atProofDefinitionBoundary: Bool {
    atProofStart || atProofMarkerMissingEnd || at(.delimiter) || at(.endOfFile)
  }

  private mutating func parseProofDefinitions() -> RawSyntax {
    var fields: [RawSyntax] = []
    if let keyword = consume(if: .keyword, "DEFINE") {
      fields.append(keyword)
    } else if at(.keyword, "LOCAL") {
      diagnose("unexpectedLocalProofDefinition", "Expected DEFINE before a step that starts with LOCAL.")
    }
    if !atProofDefinitionStart, !at(.keyword, "LOCAL") {
      if atProofDefinitionBoundary {
        diagnoseMissing("missingProofDefinition", "Expected an operator, function, or module definition after DEFINE.")
      } else {
        abandonParsing("unsupportedProofStep", "Expected a supported definition after DEFINE.")
      }
    }
    while !hasAbandonedParsing, atProofDefinitionStart || at(.keyword, "LOCAL") {
      if at(.keyword, "LOCAL") {
        fields.append(parseLocalDeclaration(inProofDefinition: true))
        continue
      }
      guard let declaration = parseDefinition() else {
        abandonParsing("unsupportedProofStep", "Expected a supported definition in the proof step.")
        break
      }
      fields.append(declaration)
    }
    return RawSyntax(.proofDefine, fields)
  }

  private mutating func parseProofAssertion(allowingPreviousFact: Bool = false) -> RawSyntax {
    if atAssumeProveStart { return parseAssumeProve() }
    return parseSequenceExpression(allowingPreviousFact: allowingPreviousFact)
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
    if let suffix = consumeAnonymousProofSuffix() {
      fields.append(suffix)
    } else if Self.isContiguousProofName(currentToken) {
      fields.append(consumeProofStepName())
    }
    while Self.isContiguousProofDots(currentToken) {
      fields.append(consumeAnyToken())
    }
    return RawSyntax(.proofStepMarker, fields)
  }

  private mutating func consumeAnonymousProofSuffix() -> RawSyntax? {
    let token = currentToken
    guard token.leadingTrivia.isEmpty, let byte = token.spelling.first,
      byte == UInt8(ascii: "*") || byte == UInt8(ascii: "-")
    else { return nil }
    if token.spelling.count == 1 { return consumeAnyToken() }

    // The marker owns the first byte even when the ordinary lexer joined
    // it with a body operator or marker dots. Restart at the remaining byte.
    lexemes.restart(at: token.offset + 1, column: token.column + 1)
    currentToken = lexemes.next() ?? lexemes.peek()
    return RawSyntax(RawTokenSyntax(kind: .punctuation, spelling: [byte]))
  }

  private var atProofMarkerMissingEnd: Bool {
    guard at(.punctuation, "<") else { return false }
    var lookahead = lexemes
    guard let level = lookahead.next(), level.tokenKind == .integer, level.leadingTrivia.isEmpty,
      ProofStepReferenceExprSyntax.isDecimalSpelling(level.spelling)
    else { return false }
    return Self.isContiguousProofDots(lookahead.peek())
  }

  /// A dotted marker starts the next step. A contiguous level and undotted name reference a step.
  var atProofStepReference: Bool {
    guard inNumberedProof, atProofStepStart, peek().text != "+" else { return false }
    var lookahead = lexemes
    _ = lookahead.next()
    _ = lookahead.next()
    guard let name = lookahead.next(), Self.isContiguousProofName(name) else { return false }
    while Self.isContiguousProofName(lookahead.peek()) { _ = lookahead.next() }
    return !Self.isContiguousProofDots(lookahead.peek())
  }

  mutating func parseProofStepReference() -> RawSyntax {
    let brackets = [consumeAnyToken(), consumeAnyToken(), consumeAnyToken()]
    return RawSyntax(.expression(.proofStepReference), brackets + [consumeProofStepName()])
  }

  private mutating func consumeProofStepName() -> RawSyntax {
    // The ordinary lexer splits fairness prefixes. A proof name instead
    // consumes the entire adjacent run, including WF_ and SF_ prefixes.
    let first = currentToken
    var spelling = first.spelling
    while Self.isContiguousProofName(lexemes.peek()), let part = lexemes.next() {
      spelling += part.spelling
    }
    currentToken = Lexer.Lexeme(
      tokenKind: ProofStepReferenceExprSyntax.nameTokenKind(spelling), spelling: spelling, leadingTrivia: first.leadingTrivia,
      offset: first.offset, column: first.column,
      diagnostics: first.diagnostics.filter { $0.code != "lexer.invalidIdentifier" }
    )
    return consumeAnyToken()
  }

  private static func isContiguousProofName(_ token: Lexer.Lexeme) -> Bool {
    guard token.leadingTrivia.isEmpty, !token.spelling.isEmpty else { return false }
    return token.spelling.allSatisfy(ProofStepReferenceExprSyntax.isNameByte)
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
