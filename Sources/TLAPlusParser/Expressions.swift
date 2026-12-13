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

// TLAPlusParser adaptation: Fold the supported TLA+ operator sequence into typed infix nodes.

import TLAPlusSyntax

extension Parser {
  /// Use a value for the caller's boundary so the optimizer can share one
  /// expression loop across the different contexts that invoke it.
  enum ExpressionTerminator {
    case none
    case definition(DefinitionTerminator)
    case substitution(DefinitionTerminator)
    case functionDomain(DefinitionTerminator)
    case assumeProve, proofList, proofBinding, witness
    case embedded(Set<String>)

    func callAsFunction(_ token: Lexer.Lexeme) -> Bool {
      switch self {
      case .none:
        return false
      case .definition(let end):
        return end(token)
      case .substitution(let end):
        return token.text == "," || end(token)
      case .functionDomain(let end):
        return end(token) || token.isSpelled(.definingOperator)
          || (token.tokenKind == .punctuation && (token.text == "," || token.text == "]"))
      case .assumeProve:
        return Parser.isAssumeProveSeparator(token)
      case .proofList:
        return Parser.isProofListSeparator(token)
      case .proofBinding:
        return token.tokenKind == .punctuation && (token.text == "," || token.text == ":")
      case .witness:
        return token.tokenKind == .punctuation && token.text == ","
      case .embedded(let spellings):
        return spellings.contains(token.text)
      }
    }
  }

  /// Parse a sequence of expressions. Each open group has its own sequence
  /// frame, and the fixed operator table determines when infix nodes can fold.
  ///
  /// The caller can stop the sequence before a separator or keyword. A
  /// parenthesized expression has its own terminator at the next nesting level.
  mutating func parseSequenceExpression(
    stoppingBefore isTerminator: ExpressionTerminator = .none,
    allowingOperatorArgument: Bool = false,
    allowingPreviousFact: Bool = false,
    allowingPreviousValue: Bool = false,
    allowingProofOperators: Bool = false,
    recoveringFunctionDomain: Bool = false,
    nestingLevel: Int = 0
  ) -> RawSyntax {
    var frames = [
      ExpressionSequence(
        inheritedPreviousValue: allowingPreviousValue, usesCallerTerminator: true,
        allowsOperatorArgument: allowingOperatorArgument
      )
    ]
    if allowingPreviousFact, let token = consume(if: .punctuation, "@") {
      frames[0].appendOperand(RawSyntax(.expression(.previousFact), [token]))
    }

    // Each iteration consumes a token, fills an operand slot, or closes a
    // frame. Closing a frame can synthesize its delimiter at the same offset.
    while true {
      let index = frames.count - 1
      let usesCallerTerminator = frames[index].allowsCallerTerminator
      let boundary = usesCallerTerminator ? isTerminator : .none
      let atCallerTerminator = !hasAbandonedParsing && boundary(currentToken)
      let column = currentToken.column
      let outdented = column <= frames[index].layoutColumn
      let recoveringOuterDomain = recoveringFunctionDomain && index == 0

      if !hasAbandonedParsing, case .exceptPath = frames[index].bracketPhase {
        parseExceptPathStep(in: &frames, nestingLevel: nestingLevel, outdented: outdented)
        continue
      }

      if frames[index].expectsOperand {
        if !hasAbandonedParsing, !atCallerTerminator, !outdented, !frames[index].isParsingActionFrame, atProofStepReference {
          frames[index].appendOperand(parseProofStepReference())
          continue
        }
        if frames[index].isParsingActionFrame,
          hasAbandonedParsing || outdented || !atDelimitedActionFrame
        {
          let subscriptExpression = parseActionFrameName(after: frames[index].layoutColumn)
          frames[index].appendOperand(subscriptExpression)
          continue
        }
        if !hasAbandonedParsing, outdented {
          if frames[index].group == .labeled {
            diagnoseMissing("missingExpression", "Expected an expression after '::'.")
            frames[index].appendOperand(RawSyntax(.expression(.missing), []))
            continue
          }
          if frames[index].group == .quantified {
            diagnoseMissing("missingExpression", "Expected an expression in the quantifier.")
            frames[index].appendOperand(RawSyntax(.expression(.missing), []))
            continue
          }
          if frames[index].group == .caseExpression {
            diagnoseMissing("missingExpression", "Expected an expression in the CASE arm.")
            frames[index].appendOperand(RawSyntax(.expression(.missing), []))
            continue
          }
          if frames[index].group == .lambda {
            diagnoseMissing("missingExpression", "Expected an expression after the LAMBDA signature.")
            frames[index].appendOperand(RawSyntax(.expression(.missing), []))
            continue
          }
          abandonParsing("missingJunctionOperand", "Expected an expression to the right of the bullet.")
        }
        if !hasAbandonedParsing, !atCallerTerminator, frames[index].group == .caseExpression,
          atCaseSeparator, peek().tokenKind == .keyword, peek().text == "OTHER"
        {
          diagnoseMissing("missingExpression", "Expected an expression before the OTHER arm.")
          frames[index].appendOperand(RawSyntax(.expression(.missing), []))
          continue
        }
        let isParsingLocalFunctionDomain = frames[index].isParsingLocalFunctionDomain
        if !hasAbandonedParsing, isParsingLocalFunctionDomain, currentToken.isSpelled(.definingOperator) {
          diagnoseMissing("missingExpression", "Expected a domain in the local function definition.")
          frames[index].appendOperand(RawSyntax(.expression(.missing), []))
          continue
        }
        if !hasAbandonedParsing, !atCallerTerminator, frames[index].canStartOperatorArgument,
          atBareOperatorArgument(stoppingBefore: boundary)
        {
          frames[index].appendOperand(RawSyntax(.expression(.operatorReference), [consumeAnyToken()]))
          continue
        }
        if !hasAbandonedParsing, !atCallerTerminator,
          atUnqualifiedSymbolicHead(after: frames[index].layoutColumn, stoppingBefore: boundary)
        {
          if peek().text == "!" {
            frames[index].appendOperand(RawSyntax(.expression(.operatorReference), [consumeAnyToken()]))
            continue
          }
          guard nestingLevel + index < maximumNestingLevel else {
            abandonParsing("maximumNestingLevel", "Expression nesting exceeds the parser limit.")
            continue
          }
          let callee = RawSyntax(.expression(.operatorReference), [consumeAnyToken()])
          let open = consumeAnyToken()
          frames.append(ExpressionSequence(
            group: .operatorApplication, fields: [callee, open], layoutColumn: frames[index].layoutColumn,
            inheritedPreviousValue: frames[index].allowsPreviousValue
          ))
          continue
        }
        if !hasAbandonedParsing, !atCallerTerminator,
          let head = labelHead(
            after: frames[index].layoutColumn, stoppingBefore: boundary
          )
        {
          guard nestingLevel + index < maximumNestingLevel else {
            abandonParsing("maximumNestingLevel", "Expression nesting exceeds the parser limit.")
            continue
          }
          let start = currentToken.offset
          let range = start..<(start + currentToken.spelling.count)
          let fields = parseLabelHead(head)
          var frame = ExpressionSequence(
            group: .labeled, fields: fields, layoutColumn: frames[index].layoutColumn,
            inheritedPreviousValue: frames[index].allowsPreviousValue, usesCallerTerminator: usesCallerTerminator
          )
          frame.labelRange = range
          frames.append(frame)
          continue
        }
        if !hasAbandonedParsing, !atCallerTerminator, let bullet = currentInfixOperator, bullet.isJunction {
          guard nestingLevel + index < maximumNestingLevel else {
            abandonParsing("maximumNestingLevel", "Expression nesting exceeds the parser limit.")
            continue
          }
          frames.append(
            ExpressionSequence(
              group: .junctionList(bullet), fields: [consumeAnyToken()], layoutColumn: column,
              inheritedPreviousValue: frames[index].allowsPreviousValue
            )
          )
          continue
        }
        if !hasAbandonedParsing, !atCallerTerminator,
          let kind = currentExpressionGroup(allowingLambda: frames[index].canStartOperatorArgument)
        {
          if nestingLevel + index < maximumNestingLevel {
            let quantifier = kind == .quantified ? currentToken.quantifier : nil
            let tupleOpening = kind == .tuple ? currentToken.tupleOpening : nil
            let open = consumeAnyToken()
            if kind.allowsEmptyContents, currentToken.column > frames[index].layoutColumn,
              tupleOpening != nil ? currentToken.isTupleClosing : at(.punctuation, kind.closingDelimiter.spelling)
            {
              frames[index].appendOperand(RawSyntax(.expression(kind), [open, consumeAnyToken()]))
            } else {
              var frame = ExpressionSequence(
                group: kind, fields: [open], layoutColumn: frames[index].layoutColumn,
                inheritedPreviousValue: frames[index].allowsPreviousValue,
                usesCallerTerminator: (kind == .quantified || kind == .letIn || kind == .caseExpression || kind == .lambda)
                  && usesCallerTerminator
              )
              frame.tupleOpening = tupleOpening
              if kind == .alwaysStuttering {
                frame.fields.append(consumeAnyToken())
                frame.actionPhase = .alwaysBody
              }
              if kind == .fairness {
                frame.actionPhase = .fairnessFrame
              }
              if kind == .except {
                startBracketFrame(in: &frame)
              }
              if kind == .setEnumeration {
                startSetFrame(in: &frame)
              }
              if kind == .caseExpression {
                startCaseArm(in: &frame, first: true)
              }
              if kind == .letIn {
                startLocalDefinitionOrBody(in: &frame)
              }
              if let quantifier {
                frame.quantifierAllowsMultipleBindings = quantifier != .choose
                parseQuantifierBinding(
                  into: &frame, requiresDomain: false, allowsDomain: !quantifier.isTemporal,
                  allowsUnboundedTuple: quantifier == .choose
                )
              }
              if kind == .lambda {
                parseLambdaSignature(in: &frame)
              }
              frames.append(frame)
            }
          } else {
            abandonParsing("maximumNestingLevel", "Expression nesting exceeds the parser limit.")
          }
          continue
        }
        if !hasAbandonedParsing, !atCallerTerminator, let prefix = currentPrefixOperator,
          unaryOperatorDefinitionKind != .prefixOperatorDeclaration
        {
          let token = consumeAnyToken()
          frames[index].appendOperator(.prefix(prefix), token)
          continue
        }

        let operand = parsePrimaryExpression(
          atCallerTerminator: atCallerTerminator, allowsPreviousValue: frames[index].allowsPreviousValue,
          allowingDefinitionHead: isParsingLocalFunctionDomain
            || (recoveringOuterDomain && !currentTokenStartsNewLine)
        )
        frames[index].appendOperand(operand)
        continue
      }

      if !hasAbandonedParsing, !atCallerTerminator, !outdented, frames[index].isParsingActionFrame {
        if at(.punctuation, "!"), frames[index].hasQualifiedReferenceBase {
          appendActionFrameMember(to: &frames[index])
          continue
        }
        if at(.punctuation, "("), frames[index].hasOperatorApplicationBase,
          !owesFairnessAction(frames) || atFairnessFrameArguments(after: frames[index].layoutColumn)
        {
          guard nestingLevel + index < maximumNestingLevel else {
            abandonParsing("maximumNestingLevel", "Expression nesting exceeds the parser limit.")
            continue
          }
          let base = frames[index].takeOperand()
          let open = consumeAnyToken()
          frames.append(ExpressionSequence(
            group: .operatorApplication, fields: [base, open], layoutColumn: frames[index].layoutColumn,
            inheritedPreviousValue: frames[index].allowsPreviousValue
          ))
          continue
        }
      }

      if !hasAbandonedParsing, !atCallerTerminator, !outdented, !frames[index].endsInMissingOperand,
        !frames[index].isParsingActionFrame
      {
        if at(.punctuation), Self.isPostfixOperator(currentToken.text) {
          if let pending = frames[index].reduce(before: ExprSyntax.postfixBinding) {
            abandonPrecedenceConflict(pending, in: &frames[index])
          } else {
            let kind: ExprSyntax.Kind = currentToken.text == "'" ? .prime : .postfixOperator
            frames[index].appendPostfix(kind, consumeAnyToken())
            continue
          }
        } else if currentToken.isSpelled(.labelSeparator) {
          abandonParsing("unsupportedLabel", "Expected a label name and optional identifier list before '\(currentToken.text)'.")
        } else if at(.punctuation, "!"), frames[index].hasQualifiedReferenceBase {
          let next = peek()
          let layoutColumn = frames[index].layoutColumn
          let atLayoutBoundary = next.column <= layoutColumn
          let atSuffixBoundary = atLayoutBoundary || boundary(next)
          let hasArguments = !atSuffixBoundary && next.tokenKind == .punctuation && next.text == "("
          if hasArguments, nestingLevel + index >= maximumNestingLevel {
            abandonParsing("maximumNestingLevel", "Expression nesting exceeds the parser limit.")
            continue
          }

          let base = frames[index].takeOperand()
          let bang = consumeAnyToken()
          if hasArguments {
            let open = consumeAnyToken()
            frames.append(
              ExpressionSequence(
                group: .subexpressionApplication, fields: [base, bang, open], layoutColumn: layoutColumn,
                inheritedPreviousValue: frames[index].allowsPreviousValue
              )
            )
          } else if !atSuffixBoundary, at(.integer), currentToken.spelling.allSatisfy({ (48...57).contains($0) }) {
            let indexToken = consumeAnyToken()
            frames[index].appendOperand(RawSyntax(.expression(.subexpressionIndex), [base, bang, indexToken]))
          } else if !atLayoutBoundary, at(.punctuation),
            SubexpressionNavigationExprSyntax.Selector(rawValue: currentToken.text) != nil
          {
            let selector = consumeAnyToken()
            frames[index].appendOperand(RawSyntax(.expression(.subexpressionNavigation), [base, bang, selector]))
          } else if !atLayoutBoundary, let colon = consume(if: .punctuation, ":") {
            // After a bang the colon is the selector, including inside a PICK bound.
            frames[index].appendOperand(RawSyntax(.expression(.subexpressionColon), [base, bang, colon]))
          } else {
            let qualifier = base.kind == .expression(.reference) ? base.children[0] : base
            let member: RawSyntax
            let atDefinitionBoundary = atExpressionDefinitionStart && (!recoveringOuterDomain || currentTokenStartsNewLine)
            if atSuffixBoundary || atDefinitionBoundary {
              diagnoseMissing("missingIdentifier", "Expected a qualified member name.")
              member = missingToken(.identifier)
            } else if (allowingProofOperators && atProofListOperatorReference)
              || atQualifiedOperatorMember(
                after: layoutColumn, allowingOperatorArgument: frames[index].canStartOperatorArgument,
                stoppingBefore: boundary
              )
            {
              member = consumeAnyToken()
            } else {
              member = expectIdentifier()
            }
            frames[index].appendOperand(RawSyntax(.expression(.qualifiedReference), [qualifier, bang, member]))
          }
          continue
        } else if at(.punctuation, ".") {
          if frames[index].endsInInteger, peek().tokenKind == .integer {
            let whole = frames[index].takeOperand().children[0]
            let dot = consumeAnyToken()
            let fraction = consumeAnyToken()
            frames[index].appendOperand(RawSyntax(.expression(.realLiteral), [whole, dot, fraction]))
            continue
          } else {
            let base = frames[index].takeOperand()
            let dot = consumeAnyToken()
            let name = expectFieldName(after: frames[index].layoutColumn, role: .member)
            frames[index].appendOperand(RawSyntax(.expression(.memberAccess), [base, dot, name]))
            continue
          }
        } else if at(.punctuation, "[") || at(.punctuation, "(") && frames[index].hasOperatorApplicationBase {
          if nestingLevel + index < maximumNestingLevel {
            let kind: ExprSyntax.Kind = at(.punctuation, "[") ? .functionEvaluation : .operatorApplication
            let base = frames[index].takeOperand()
            let open = consumeAnyToken()
            frames.append(
              ExpressionSequence(
                group: kind, fields: [base, open], layoutColumn: frames[index].layoutColumn,
                inheritedPreviousValue: frames[index].allowsPreviousValue
              )
            )
            continue
          }
          abandonParsing("maximumNestingLevel", "Expression nesting exceeds the parser limit.")
        } else if at(.punctuation), ["(", "[", "!"].contains(currentToken.text) {
          abandonParsing("unsupportedExpression", "This postfix expression is outside the supported grammar.")
        } else if let incoming = currentSequenceInfixOperator {
          // A line break does not terminate an infix sequence. The active
          // junction's column already controls whether the operator belongs here.
          if let pending = frames[index].reduce(
            before: incoming.binding, repeated: incoming.isLeftAssociative ? incoming : nil
          ) {
            abandonPrecedenceConflict(pending, in: &frames[index])
          } else {
            let token = consumeAnyToken()
            frames[index].appendOperator(incoming, token)
            continue
          }
        }
      }

      var finished = frames.removeLast()
      var expression = finished.finish()
      if let phase = finished.actionPhase {
        finishActionPhase(phase, in: &frames, frame: &finished, expression: expression, outdented: outdented)
        continue
      }
      if let phase = finished.bracketPhase {
        finishBracketPhase(phase, in: &frames, frame: &finished, expression: expression, outdented: outdented)
        continue
      }
      if let phase = finished.casePhase {
        finishCasePhase(phase, in: &frames, frame: &finished, expression: expression, outdented: outdented)
        continue
      }
      if let phase = finished.setPhase {
        switch phase {
        case .filterDomain(let prefix):
          if !hasAbandonedParsing, !outdented, let colon = consume(if: .punctuation, ":") {
            let binding = RawSyntax(.quantifierBinding, prefix + [expression])
            finished.fields.append(contentsOf: [binding, colon])
            finished.setPhase = .filterPredicate
            finished.resetOperands()
            frames.append(finished)
            continue
          }
          // As in SANY, the leading membership is an ordinary set element
          // when its domain ends at a comma or closing brace.
          let names = prefix.dropLast()
          let element: RawSyntax
          if names.count == 1 {
            element = RawSyntax(.expression(.reference), Array(names))
          } else {
            let tuple = names.map { name in
              name.kind == .token(.identifier) ? RawSyntax(.expression(.reference), [name]) : name
            }
            element = RawSyntax(.expression(.tuple), tuple)
          }
          expression = RawSyntax(.expression(.infix(.member)), [element, prefix.last!, expression])
          finished.setPhase = nil
        case .filterPredicate:
          finished.fields.append(expression)
          let set = finishBoundedSet(.setFilter, frame: &finished, outdented: outdented)
          frames[index - 1].appendOperand(set)
          continue
        case .mapDomain(let binding):
          finished.fields.append(RawSyntax(.quantifierBinding, binding + [expression]))
          if !hasAbandonedParsing, !outdented, let comma = consume(if: .punctuation, ",") {
            finished.fields.append(comma)
            startSetMapBinding(in: &finished)
            finished.resetOperands()
            frames.append(finished)
          } else {
            let set = finishBoundedSet(.setMap, frame: &finished, outdented: outdented)
            frames[index - 1].appendOperand(set)
          }
          continue
        }
      }
      if let binding = finished.quantifierBinding {
        finished.fields.append(RawSyntax(.quantifierBinding, binding + [expression]))
        finished.quantifierBinding = nil
        if !hasAbandonedParsing, !outdented, finished.quantifierAllowsMultipleBindings,
          let comma = consume(if: .punctuation, ",")
        {
          finished.fields.append(comma)
          parseQuantifierBinding(into: &finished, requiresDomain: true)
        } else {
          parseQuantifierColon(into: &finished)
        }
        finished.resetOperands()
        frames.append(finished)
        continue
      }
      guard let kind = finished.group else { return expression }
      if kind == .tuple, !hasAbandonedParsing, !outdented, currentToken.isTupleActionClosing {
        if finished.fields.count == 1 {
          let close = consumeAnyToken()
          finished.fields.append(contentsOf: [expression, close])
          finished.actionPhase = .frame(.nonstutteringAction)
          finished.resetOperands()
          frames.append(finished)
          continue
        }
        abandonParsing("invalidNonstutteringAction", "Expected one action expression before '\(currentToken.text)'.")
      }
      if let phase = finished.localDefinition {
        finishLocalDefinition(phase, in: &finished, expression: expression, outdented: outdented)
        finished.resetOperands()
        frames.append(finished)
        continue
      }
      if kind == .setEnumeration, finished.fields.count == 1, !hasAbandonedParsing, !outdented,
        at(.punctuation, ":")
      {
        let colon = consumeAnyToken()
        finished.fields.append(contentsOf: [expression, colon])
        startSetMapBinding(in: &finished)
        finished.resetOperands()
        frames.append(finished)
        continue
      }
      finished.fields.append(expression)
      if case .junctionList(let bullet) = kind {
        if !hasAbandonedParsing, column == finished.layoutColumn, currentInfixOperator == bullet {
          finished.fields.append(consumeAnyToken())
          finished.resetOperands()
          frames.append(finished)
          continue
        }
      } else if kind == .conditional {
        if finished.fields.count < 6 {
          let keyword = finished.fields.count == 2 ? "THEN" : "ELSE"
          let separator =
            hasAbandonedParsing
            ? missingToken(.keyword, keyword)
            : expect(.keyword, keyword, diagnostic: "missingConditionalKeyword")
          finished.fields.append(separator)
          finished.resetOperands()
          frames.append(finished)
          continue
        }
      } else if kind == .letIn || kind == .quantified || kind == .lambda {
        // The complete body is the final child.
      } else if kind == .labeled {
        if !hasAbandonedParsing, let range = finished.labelRange,
          frames[index - 1].labelChangesGrouping(of: expression)
        {
          recordDiagnostic(
            ParseDiagnostic(
              code: "labelPrecedenceConflict",
              message: "Parenthesize the label body to make its grouping explicit.",
              range: range
            )
          )
        }
      } else if kind.containsCommaSeparatedExpressions, !hasAbandonedParsing, !outdented,
        let comma = consume(if: .punctuation, ",")
      {
        finished.fields.append(comma)
        finished.resetOperands()
        frames.append(finished)
        continue
      } else {
        if outdented && !hasAbandonedParsing {
          abandonParsing("invalidJunctionIndentation", "Group delimiter falls outside the junction item.")
        }
        let (defaultDelimiter, diagnostic) = kind.closingDelimiter
        let delimiter = finished.tupleOpening?.closingSpelling ?? defaultDelimiter
        let close = if hasAbandonedParsing {
          missingToken(.punctuation, delimiter)
        } else if kind == .tuple, currentToken.isTupleClosing {
          consumeAnyToken()
        } else {
          expect(.punctuation, delimiter, diagnostic: diagnostic)
        }
        finished.fields.append(close)
      }
      let group = RawSyntax(.expression(kind), finished.fields)
      frames[index - 1].appendOperand(group)
    }
  }

  private mutating func parsePrimaryExpression(
    atCallerTerminator: Bool, allowsPreviousValue: Bool, allowingDefinitionHead: Bool
  ) -> RawSyntax {
    if hasAbandonedParsing {
      return RawSyntax(.expression(.missing), [])
    }
    if atCallerTerminator || atExpressionBoundary(allowingDefinitionHead: allowingDefinitionHead) {
      diagnoseMissing("missingExpression", "Expected an expression.")
      return RawSyntax(.expression(.missing), [])
    }

    switch currentToken.tokenKind {
    case .identifier:
      return RawSyntax(.expression(.reference), [consumeAnyToken()])
    case .punctuation where currentToken.text == "@":
      guard allowsPreviousValue else {
        abandonParsing("unexpectedPreviousValue", "'@' requires an enclosing EXCEPT replacement expression.")
        return RawSyntax(.expression(.missing), [])
      }
      return RawSyntax(.expression(.previousValue), [consumeAnyToken()])
    case .integer:
      return RawSyntax(.expression(.integer), [consumeAnyToken()])
    case .keyword where currentToken.text == "TRUE" || currentToken.text == "FALSE":
      return RawSyntax(.expression(.booleanLiteral), [consumeAnyToken()])
    case .keyword where currentToken.text == "BOOLEAN" || currentToken.text == "STRING":
      return RawSyntax(.expression(.builtinSet), [consumeAnyToken()])
    case .stringLiteral:
      return RawSyntax(.expression(.stringLiteral), [consumeAnyToken()])
    default:
      abandonParsing("unsupportedExpression", "This expression is outside the supported grammar.")
      return RawSyntax(.expression(.missing), [])
    }
  }

  private var currentTokenStartsNewLine: Bool {
    currentToken.leadingTrivia.contains { $0 == 10 || $0 == 13 }
  }

  private func atExpressionBoundary(allowingDefinitionHead: Bool = false) -> Bool {
    let atDefinitionBoundary = !allowingDefinitionHead && atExpressionDefinitionStart
    return at(.endOfFile) || at(.delimiter) || at(.punctuation, ")")
      || atDefinitionBoundary || at(.keyword, "INSTANCE")
      || atConstantsKeyword || atAssumptionKeyword || atUseOrHideKeyword
      || at(.keyword, "VARIABLE") || at(.keyword, "VARIABLES") || at(.keyword, "EXTENDS")
      || atTheoremKeyword || at(.keyword, "LOCAL") || at(.keyword, "RECURSIVE") || atProofStart
      || at(.keyword, "THEN") || at(.keyword, "ELSE") || at(.keyword, "IN") || at(.keyword, "EXCEPT")
      || at(.punctuation, "]") || at(.punctuation, "]_") || currentToken.isTupleClosing || currentToken.isTupleActionClosing
      || at(.punctuation, "}") || at(.punctuation, ",") || at(.punctuation, ":") || atMapsto || atRightArrow
  }

  private func atBareOperatorArgument(stoppingBefore isTerminator: ExpressionTerminator) -> Bool {
    // Prefix and junction spellings can also start a complete expression.
    atOperatorReferenceSymbol && followingTokenEndsExpression(stoppingBefore: isTerminator)
  }

  private var atOperatorReferenceSymbol: Bool {
    !atProofStepStart && OperatorReferenceExprSyntax.acceptsReferenceSymbol(currentToken.spelling, kind: currentToken.tokenKind)
  }

  private func atUnqualifiedSymbolicHead(
    after layoutColumn: Int, stoppingBefore isTerminator: ExpressionTerminator
  ) -> Bool {
    guard OperatorReferenceExprSyntax.acceptsUnqualifiedHead(currentToken.spelling, kind: currentToken.tokenKind) else {
      return false
    }
    let next = peek()
    return next.column > layoutColumn && next.tokenKind == .punctuation
      && (next.text == "(" || next.text == "!") && !isTerminator(next)
  }

  private func followingTokenEndsExpression(stoppingBefore isTerminator: ExpressionTerminator) -> Bool {
    var lookahead = self
    guard let next = lookahead.lexemes.next() else { return false }
    lookahead.currentToken = next
    return isTerminator(next) || lookahead.atExpressionBoundary()
  }

  private func atQualifiedOperatorMember(
    after layoutColumn: Int, allowingOperatorArgument: Bool, stoppingBefore isTerminator: ExpressionTerminator
  ) -> Bool {
    // Qualified product symbols enter through the qualified-name grammar,
    // including the ASCII spellings excluded from bare operator arguments.
    if at(.punctuation), OperatorReferenceExprSyntax.isCartesianSpelling(currentToken.spelling) { return true }
    guard atOperatorReferenceSymbol else { return false }
    let next = peek()
    if next.column > layoutColumn, next.tokenKind == .punctuation, !isTerminator(next),
      next.text == "(" || next.text == "!"
    {
      return true
    }
    return allowingOperatorArgument && followingTokenEndsExpression(stoppingBefore: isTerminator)
  }

  private var atDelimitedActionFrame: Bool {
    currentToken.tupleOpening != nil || at(.punctuation) && ["(", "[", "{"].contains(currentToken.text)
  }

  private mutating func parseActionFrameName(after layoutColumn: Int) -> RawSyntax {
    if !hasAbandonedParsing {
      if currentToken.column > layoutColumn, at(.identifier), !atExpressionDefinitionStart {
        return RawSyntax(.expression(.reference), [expectIdentifier()])
      }
      diagnoseMissing("missingActionFrameExpression", "Expected a name or delimited expression for the action subscript.")
    }
    return RawSyntax(.expression(.missing), [])
  }

  private mutating func appendActionFrameMember(to frame: inout ExpressionSequence) {
    let base = frame.takeOperand()
    let qualifier = base.kind == .expression(.reference) ? base.children[0] : base
    let bang = consumeAnyToken()
    let member: RawSyntax
    if currentToken.column > frame.layoutColumn, !atExpressionDefinitionStart {
      member = expectIdentifier()
    } else {
      diagnoseMissing("missingIdentifier", "Expected a qualified action frame name.")
      member = missingToken(.identifier)
    }
    frame.appendOperand(RawSyntax(.expression(.qualifiedReference), [qualifier, bang, member]))
  }

  /// An action subscript can itself end in another action subscript.
  /// In WF_[B]_x(A), the final group still belongs to the outer WF_.
  private func owesFairnessAction(_ frames: [ExpressionSequence]) -> Bool {
    for frame in frames.reversed() {
      guard frame.isParsingActionFrame else { break }
      if frame.isParsingFairnessFrame { return true }
    }
    return false
  }

  /// A fairness frame takes an argument list only when a qualifier separator
  /// or the separate fairness-action opener follows it.
  private func atFairnessFrameArguments(after layoutColumn: Int) -> Bool {
    var lookahead = lexemes
    var depth = 1
    while let token = lookahead.next(), token.tokenKind != .delimiter, token.tokenKind != .endOfFile,
      token.column > layoutColumn
    {
      guard token.tokenKind == .punctuation else { continue }
      if token.text == "(" {
        depth += 1
        if depth > maximumNestingLevel { return false }
      } else if token.text == ")" {
        depth -= 1
        if depth == 0 {
          let next = lookahead.peek()
          return next.column > layoutColumn && next.tokenKind == .punctuation && ["!", "("].contains(next.text)
        }
      }
    }
    return false
  }

  private mutating func finishActionPhase(
    _ phase: ActionPhase, in frames: inout [ExpressionSequence], frame: inout ExpressionSequence,
    expression: RawSyntax, outdented: Bool
  ) {
    switch phase {
    case .alwaysBody:
      if outdented && !hasAbandonedParsing {
        abandonParsing("invalidJunctionIndentation", "Action delimiter falls outside the junction item.")
      }
      let close =
        hasAbandonedParsing
        ? missingToken(.punctuation, "]_")
        : expect(.punctuation, "]_", diagnostic: "missingActionFrame")
      frame.fields.append(contentsOf: [expression, close])
      frame.actionPhase = .frame(.alwaysStuttering)
      frame.resetOperands()
      frames.append(frame)
    case .frame(let kind):
      frame.fields.append(expression)
      let parentIndex = frames.count - 1
      frames[parentIndex].appendOperand(RawSyntax(.expression(kind), frame.fields))
    case .fairnessFrame:
      let open = expectFairnessDelimiter("(", diagnostic: "missingFairnessLeftParen", outdented: outdented)
      frame.fields.append(contentsOf: [expression, open])
      frame.actionPhase = .fairnessAction
      frame.resetOperands()
      frames.append(frame)
    case .fairnessAction:
      let close = expectFairnessDelimiter(")", diagnostic: "missingFairnessRightParen", outdented: outdented)
      frame.fields.append(contentsOf: [expression, close])
      let parentIndex = frames.count - 1
      frames[parentIndex].appendOperand(RawSyntax(.expression(.fairness), frame.fields))
    }
  }

  private mutating func expectFairnessDelimiter(_ text: String, diagnostic: String, outdented: Bool) -> RawSyntax {
    if !hasAbandonedParsing, outdented {
      abandonParsing("invalidJunctionIndentation", "Fairness delimiter falls outside the junction item.")
    }
    if hasAbandonedParsing {
      return missingToken(.punctuation, text)
    }
    return expect(.punctuation, text, diagnostic: diagnostic)
  }

  private enum LabelHead: Equatable {
    case bare, parameterized
  }

  private func labelHead(after layoutColumn: Int, stoppingBefore isTerminator: ExpressionTerminator) -> LabelHead? {
    if currentToken.isSpelled(.labelSeparator) { return .bare }
    guard at(.identifier) else { return nil }

    func isLabelSeparator(_ token: Lexer.Lexeme) -> Bool {
      token.isSpelled(.labelSeparator) && token.column > layoutColumn && !isTerminator(token)
    }

    let next = peek()
    if isLabelSeparator(next) { return .bare }
    guard next.tokenKind == .punctuation, next.text == "(", next.column > layoutColumn else { return nil }

    // The separator distinguishes a label from a call. Scan only bare
    // names and commas, leaving a nested call or expression to normal parsing.
    var lookahead = lexemes
    _ = lookahead.next()
    var expectsName = true
    while let token = lookahead.next(), token.column > layoutColumn {
      if token.tokenKind == .identifier && expectsName {
        expectsName = false
      } else if token.tokenKind == .punctuation, token.text == "," {
        expectsName = true
      } else if token.tokenKind == .punctuation, token.text == ")" {
        return isLabelSeparator(lookahead.peek()) ? .parameterized : nil
      } else {
        return nil
      }
    }
    return nil
  }

  private mutating func parseLabelHead(_ head: LabelHead) -> [RawSyntax] {
    var fields = [expectIdentifier()]
    if head == .parameterized {
      fields.append(consumeAnyToken())
      repeat {
        fields.append(expectIdentifier())
        guard let comma = consume(if: .punctuation, ",") else { break }
        fields.append(comma)
      } while true
      fields.append(consumeAnyToken())
    }
    fields.append(consumeAnyToken())
    return fields
  }

  private func currentExpressionGroup(allowingLambda: Bool) -> ExprSyntax.Kind? {
    if at(.punctuation, "[]"), peek().text == "[" { return .alwaysStuttering }
    if at(.punctuation, "(") { return .parentheses }
    if currentToken.tupleOpening != nil { return .tuple }
    if at(.punctuation, "{") { return .setEnumeration }
    if at(.punctuation, "[") { return .except }
    if at(.keyword, "IF") { return .conditional }
    if at(.keyword, "CASE") { return .caseExpression }
    if at(.keyword, "WF_") || at(.keyword, "SF_") { return .fairness }
    if at(.keyword, "LET") { return .letIn }
    if allowingLambda, at(.keyword, "LAMBDA") { return .lambda }
    if currentToken.quantifier != nil { return .quantified }
    return nil
  }

  private mutating func parseLambdaSignature(in frame: inout ExpressionSequence) {
    repeat {
      if currentToken.column <= frame.layoutColumn || atExpressionDefinitionStart {
        diagnoseMissing("missingIdentifier", "Expected a LAMBDA parameter.")
        frame.fields.append(missingToken(.identifier))
        break
      }
      frame.fields.append(expectIdentifier())
      guard currentToken.column > frame.layoutColumn, let comma = consume(if: .punctuation, ",") else { break }
      frame.fields.append(comma)
    } while true
    if currentToken.column > frame.layoutColumn, let colon = consume(if: .punctuation, ":") {
      frame.fields.append(colon)
    } else {
      diagnoseMissing("missingLambdaColon", "Expected ':' after the LAMBDA parameters.")
      frame.fields.append(missingToken(.punctuation, ":"))
    }
  }

  /// Read the names before a domain. A comma in the domain's frame instead
  /// separates two bindings. CHOOSE takes a single identifier or tuple.
  private mutating func parseQuantifierBinding(
    into frame: inout ExpressionSequence, requiresDomain: Bool, allowsDomain: Bool = true,
    allowsUnboundedTuple: Bool = false
  ) {
    let binding = parseBindingPrefix(
      after: frame.layoutColumn, allowsMultipleNames: frame.quantifierAllowsMultipleBindings,
      requiresDomain: requiresDomain, allowsDomain: allowsDomain, allowsUnboundedTuple: allowsUnboundedTuple
    )
    if binding.hasDomain {
      frame.quantifierBinding = binding.fields
    } else {
      frame.fields.append(RawSyntax(.quantifierBinding, binding.fields))
      parseQuantifierColon(into: &frame)
    }
  }

  mutating func parseBindingPrefix(
    after layoutColumn: Int, allowsMultipleNames: Bool, requiresDomain: Bool, allowsDomain: Bool = true,
    allowsUnboundedTuple: Bool = false
  ) -> (fields: [RawSyntax], hasDomain: Bool) {
    let tupleOpening = currentToken.column > layoutColumn ? currentToken.tupleOpening : nil
    let isTuple = tupleOpening != nil
    if isTuple && !allowsDomain {
      diagnose("invalidTemporalTupleBinding", "Temporal quantifiers take unbounded identifier lists.")
    }
    let needsDomain = requiresDomain || (isTuple && allowsDomain && !allowsUnboundedTuple)
    var binding: [RawSyntax] = isTuple ? [consumeAnyToken()] : []
    repeat {
      if hasAbandonedParsing || currentToken.column <= layoutColumn || atDefinitionStart {
        if !hasAbandonedParsing {
          diagnoseMissing("missingIdentifier", "Expected a quantifier binding name.")
        }
        binding.append(missingToken(.identifier))
        break
      }
      binding.append(expectIdentifier())
      guard (allowsMultipleNames || isTuple), currentToken.column > layoutColumn,
        let comma = consume(if: .punctuation, ",")
      else { break }
      binding.append(comma)
    } while true

    if let tupleOpening {
      if !hasAbandonedParsing, currentToken.column > layoutColumn, currentToken.isTupleClosing {
        binding.append(consumeAnyToken())
      } else {
        let delimiter = tupleOpening.closingSpelling
        if !hasAbandonedParsing {
          diagnoseMissing("missingTupleBinderEnd", "Expected '\(delimiter)' after the tuple binding names.")
        }
        binding.append(missingToken(.punctuation, delimiter))
      }
    }

    if !hasAbandonedParsing, currentToken.column > layoutColumn {
      if currentToken.isMembershipOperator {
        if !allowsDomain && !isTuple {
          diagnose("boundedTemporalQuantifier", "Temporal quantifiers take unbounded identifier lists.")
        }
        binding.append(consumeAnyToken())
        return (binding, true)
      } else if needsDomain {
        diagnoseMissing("missingQuantifierMembership", "Expected '\\in' before the binding domain.")
      }
    }
    if needsDomain {
      binding.append(missingToken(.punctuation, MembershipSpelling.ascii.rawValue))
    }
    return (binding, needsDomain)
  }

  private mutating func parseQuantifierColon(into frame: inout ExpressionSequence) {
    if !hasAbandonedParsing, currentToken.column > frame.layoutColumn, let colon = consume(if: .punctuation, ":") {
      frame.fields.append(colon)
    } else {
      if !hasAbandonedParsing {
        diagnoseMissing("missingQuantifierColon", "Expected ':' before the quantified expression body.")
      }
      frame.fields.append(missingToken(.punctuation, ":"))
    }
  }

  private mutating func startSetFrame(in frame: inout ExpressionSequence) {
    if lookaheadPastTupleMembership(after: frame.layoutColumn) != nil {
      let binding = parseBindingPrefix(after: frame.layoutColumn, allowsMultipleNames: false, requiresDomain: true)
      frame.setPhase = .filterDomain(binding.fields)
      return
    }
    guard at(.identifier), currentToken.column > frame.layoutColumn else { return }
    let membership = peek()
    guard membership.column > frame.layoutColumn, membership.isMembershipOperator else { return }
    let name = consumeAnyToken()
    frame.setPhase = .filterDomain([name, consumeAnyToken()])
  }

  private func lookaheadPastTupleMembership(after layoutColumn: Int) -> Lexer.LexemeSequence? {
    guard currentToken.tupleOpening != nil, currentToken.column > layoutColumn else { return nil }
    var lookahead = lexemes
    while let name = lookahead.next(), name.tokenKind == .identifier, name.column > layoutColumn,
      let separator = lookahead.next(), separator.tokenKind == .punctuation, separator.column > layoutColumn
    {
      if separator.isTupleClosing {
        guard let membership = lookahead.next(),
          membership.column > layoutColumn, membership.isMembershipOperator else { return nil }
        return lookahead
      }
      guard separator.text == "," else { return nil }
    }
    return nil
  }

  private mutating func startSetMapBinding(in frame: inout ExpressionSequence) {
    let binding = parseBindingPrefix(after: frame.layoutColumn, allowsMultipleNames: true, requiresDomain: true)
    frame.setPhase = .mapDomain(binding.fields)
  }

  private mutating func finishBoundedSet(
    _ kind: ExprSyntax.Kind, frame: inout ExpressionSequence, outdented: Bool
  ) -> RawSyntax {
    if !hasAbandonedParsing, outdented {
      abandonParsing("invalidJunctionIndentation", "Set delimiter falls outside the junction item.")
    }
    let close =
      hasAbandonedParsing
      ? missingToken(.punctuation, "}")
      : expect(.punctuation, "}", diagnostic: "missingRightBrace")
    frame.fields.append(close)
    return RawSyntax(.expression(kind), frame.fields)
  }

  private var atMapsto: Bool {
    at(.punctuation, "|->") || at(.punctuation, "↦")
  }

  private var atRightArrow: Bool {
    at(.punctuation) && CaseArmSyntax.Arrow(rawValue: currentToken.text) != nil
  }

  private var atCaseSeparator: Bool {
    at(.punctuation) && CaseExprSyntax.Separator(rawValue: currentToken.text) != nil
  }

  private mutating func startCaseArm(in frame: inout ExpressionSequence, first: Bool = false) {
    if !hasAbandonedParsing, currentToken.column > frame.layoutColumn, at(.keyword, "OTHER") {
      if first {
        diagnose("caseStartsWithOther", "Expected a conditional arm before OTHER.")
      }
      let other = consumeAnyToken()
      let arrow = expectCaseArrow(after: frame.layoutColumn)
      frame.casePhase = .value(condition: other, arrow: arrow, isOther: true)
    } else {
      frame.casePhase = .condition
    }
  }

  private mutating func expectCaseArrow(after layoutColumn: Int) -> RawSyntax {
    if !hasAbandonedParsing, currentToken.column > layoutColumn, atRightArrow {
      return consumeAnyToken()
    }
    if !hasAbandonedParsing {
      diagnoseMissing("missingCaseArrow", "Expected '->' in the CASE arm.")
    }
    return missingToken(.punctuation, "->")
  }

  private mutating func finishCasePhase(
    _ phase: CasePhase, in frames: inout [ExpressionSequence], frame: inout ExpressionSequence,
    expression: RawSyntax, outdented: Bool
  ) {
    switch phase {
    case .condition:
      let arrow = expectCaseArrow(after: frame.layoutColumn)
      frame.casePhase = .value(condition: expression, arrow: arrow, isOther: false)
      frame.resetOperands()
      frames.append(frame)
    case .value(let condition, let arrow, let isOther):
      frame.fields.append(RawSyntax(.caseArm, [condition, arrow, expression]))
      if !isOther, !hasAbandonedParsing, !outdented, atCaseSeparator {
        frame.fields.append(consumeAnyToken())
        startCaseArm(in: &frame)
        frame.resetOperands()
        frames.append(frame)
      } else {
        let parentIndex = frames.count - 1
        let caseExpression = RawSyntax(.expression(.caseExpression), frame.fields)
        frames[parentIndex].appendOperand(caseExpression)
      }
    }
  }

  /// Dispatch identifier-led bracket forms before the first expression. An
  /// arrow or EXCEPT following a complete expression selects the other forms.
  private mutating func startBracketFrame(in frame: inout ExpressionSequence) {
    frame.bracketPhase = .base
    if let lookahead = lookaheadPastTupleMembership(after: frame.layoutColumn),
      hasFunctionConstructorArrow(in: lookahead, after: frame.layoutColumn)
    {
      startFunctionConstructorBinding(in: &frame)
      return
    }
    guard currentToken.column > frame.layoutColumn else { return }
    if let field = lookaheadRecordFieldName(), field.following.tokenKind == .punctuation,
      field.following.column > frame.layoutColumn
    {
      switch field.following.text {
      case "|->", "↦":
        startRecordField(in: &frame, kind: .recordLiteral, allowingContextual: true)
        return
      case ":" where !field.name.requiresContext:
        startRecordField(in: &frame, kind: .recordSet)
        return
      default:
        break
      }
    }

    guard at(.identifier) else { return }
    let separator = peek()
    guard separator.tokenKind == .punctuation, separator.column > frame.layoutColumn else { return }
    if separator.isMembershipOperator
      || (separator.text == "," && hasGroupedConstructorMembership(after: frame.layoutColumn))
    {
      startFunctionConstructorBinding(in: &frame)
    }
  }

  private func hasGroupedConstructorMembership(after layoutColumn: Int) -> Bool {
    var lookahead = lexemes
    while let comma = lookahead.next(), comma.tokenKind == .punctuation, comma.text == ",",
      comma.column > layoutColumn, let name = lookahead.next(), name.tokenKind == .identifier,
      name.column > layoutColumn
    {
      let next = lookahead.peek()
      if next.column > layoutColumn, next.isMembershipOperator {
        return true
      }
    }
    return false
  }

  private mutating func startFunctionConstructorBinding(in frame: inout ExpressionSequence) {
    let binding = parseBindingPrefix(after: frame.layoutColumn, allowsMultipleNames: true, requiresDomain: true)
    frame.bracketPhase = .constructorDomain(binding.fields)
  }

  /// A leading tuple membership can also be the base of an action expression.
  private func hasFunctionConstructorArrow(in lookahead: Lexer.LexemeSequence, after layoutColumn: Int) -> Bool {
    var scanner = lookahead
    var bracketDepth = 0
    while let token = scanner.next(), token.tokenKind != .endOfFile, token.tokenKind != .delimiter,
      token.column > layoutColumn
    {
      guard token.tokenKind == .punctuation else { continue }
      switch token.text {
      case "[":
        bracketDepth += 1
      case "]", "]_":
        if bracketDepth == 0 { return false }
        bracketDepth -= 1
      case "|->", "↦":
        if bracketDepth == 0 { return true }
      default:
        break
      }
    }
    return false
  }

  private func lookaheadRecordFieldName() -> (name: RecordFieldNameSyntax, following: Lexer.Lexeme)? {
    guard at(.identifier) || at(.keyword) || at(.punctuation, "_") || at(.punctuation, "@"),
      let name = try? RecordFieldNameSyntax(validating: currentToken.text)
    else { return nil }
    return (name, peek())
  }

  private mutating func expectFieldName(after layoutColumn: Int, role: FieldNameRole) -> RawSyntax {
    guard currentToken.column > layoutColumn, !atDefinitionStart, !atParameterizedDefinitionStart,
      let field = lookaheadRecordFieldName(), role != .ordinary || !field.name.requiresContext
    else {
      diagnoseMissing("missingIdentifier", "Expected a field name.")
      return missingToken(.identifier)
    }
    if role == .exceptPath, !field.name.allowsExceptPath {
      diagnose("invalidExceptFieldName", "'@' cannot name a field in an EXCEPT path.")
    }
    let leadingTrivia = currentToken.leadingTrivia
    let spelling = currentToken.spelling
    _ = consumeAnyToken()
    return RawSyntax(RawTokenSyntax(kind: .identifier, spelling: spelling, leadingTrivia: leadingTrivia))
  }

  private mutating func startRecordField(
    in frame: inout ExpressionSequence,
    kind: ExprSyntax.Kind,
    allowingContextual: Bool = false
  ) {
    let name = expectFieldName(after: frame.layoutColumn, role: allowingContextual ? .firstLiteralField : .ordinary)
    let separator: RawSyntax
    if kind == .recordSet {
      separator = expect(.punctuation, ":", diagnostic: "missingRecordFieldSeparator")
    } else if atMapsto {
      separator = consumeAnyToken()
    } else {
      diagnoseMissing("missingRecordFieldSeparator", "Expected '|->' after the field name.")
      separator = missingToken(.punctuation, "|->")
    }
    frame.bracketPhase = .recordValue(kind, [name, separator])
  }

  private mutating func parseExceptPathStep(
    in frames: inout [ExpressionSequence], nestingLevel: Int, outdented: Bool
  ) {
    let index = frames.count - 1
    if outdented {
      abandonParsing("invalidJunctionIndentation", "EXCEPT path falls outside the junction item.")
    } else if frames[index].exceptPath.isEmpty {
      if let bang = consume(if: .punctuation, "!") {
        frames[index].exceptPath.append(bang)
      } else {
        abandonParsing("missingExceptPath", "Expected an EXCEPT path beginning with '!'.")
      }
    } else if let dot = consume(if: .punctuation, ".") {
      let name = expectFieldName(after: frames[index].layoutColumn, role: .exceptPath)
      frames[index].exceptPath.append(RawSyntax(.exceptField, [dot, name]))
    } else if at(.punctuation, "[") {
      guard nestingLevel + index < maximumNestingLevel else {
        abandonParsing("maximumNestingLevel", "Expression nesting exceeds the parser limit.")
        return
      }
      let open = consumeAnyToken()
      var frame = ExpressionSequence(
        fields: [open], layoutColumn: frames[index].layoutColumn,
        inheritedPreviousValue: frames[index].allowsPreviousValue
      )
      frame.bracketPhase = .exceptIndex
      frames.append(frame)
    } else if frames[index].exceptPath.count == 1 {
      abandonParsing("missingExceptPath", "Expected an index or field after '!'.")
    } else if let equals = consume(if: .punctuation, "=") {
      let path = RawSyntax(.exceptPath, frames[index].exceptPath)
      frames[index].exceptPath = [path, equals]
      frames[index].bracketPhase = .exceptValue
    } else {
      abandonParsing("missingExceptEquals", "Expected '=' after the EXCEPT path.")
    }
  }

  private mutating func finishBracketPhase(
    _ phase: BracketPhase, in frames: inout [ExpressionSequence], frame: inout ExpressionSequence,
    expression: RawSyntax, outdented: Bool
  ) {
    let parentIndex = frames.count - 1
    switch phase {
    case .base:
      frame.fields.append(expression)
      if !hasAbandonedParsing, !outdented, let close = consume(if: .punctuation, "]_") {
        frame.fields.append(close)
        frame.bracketPhase = nil
        frame.actionPhase = .frame(.stutteringAction)
      } else if !hasAbandonedParsing, !outdented, atRightArrow {
        frame.fields.append(consumeAnyToken())
        frame.bracketPhase = .functionSetRange
      } else if !hasAbandonedParsing, !outdented, let keyword = consume(if: .keyword, "EXCEPT") {
        frame.fields.append(keyword)
        frame.bracketPhase = .exceptPath
      } else {
        if !hasAbandonedParsing {
          abandonParsing("unsupportedExpression", "This bracket expression is outside the supported grammar.")
        }
        let unresolved = RawSyntax(.unexpectedNodes, frame.fields)
        frames[parentIndex].appendOperand(RawSyntax(.expression(.missing), [unresolved]))
        return
      }
      frame.resetOperands()
      frames.append(frame)

    case .exceptPath:
      // Path parsing stopped before a complete update. Retain the partial path.
      if !frame.exceptPath.isEmpty {
        frame.fields.append(RawSyntax(.unexpectedNodes, frame.exceptPath))
      }
      frame.fields.append(missingToken(.punctuation, "]"))
      frames[parentIndex].appendOperand(RawSyntax(.expression(.except), frame.fields))

    case .exceptIndex:
      frame.fields.append(expression)
      if !hasAbandonedParsing, !outdented, let comma = consume(if: .punctuation, ",") {
        frame.fields.append(comma)
        frame.resetOperands()
        frames.append(frame)
      } else {
        frame.fields.append(closeBracket(outdented: outdented))
        frames[parentIndex].exceptPath.append(RawSyntax(.exceptIndex, frame.fields))
      }

    case .exceptValue:
      frame.fields.append(RawSyntax(.exceptUpdate, frame.exceptPath + [expression]))
      if !hasAbandonedParsing, !outdented, let comma = consume(if: .punctuation, ",") {
        frame.fields.append(comma)
        frame.exceptPath.removeAll(keepingCapacity: true)
        frame.bracketPhase = .exceptPath
        frame.resetOperands()
        frames.append(frame)
      } else {
        let close = closeBracket(outdented: outdented)
        frame.fields.append(close)
        frames[parentIndex].appendOperand(RawSyntax(.expression(.except), frame.fields))
      }

    case .recordValue(let kind, let header):
      frame.fields.append(RawSyntax(.recordField, header + [expression]))
      if !hasAbandonedParsing, !outdented, let comma = consume(if: .punctuation, ",") {
        frame.fields.append(comma)
        startRecordField(in: &frame, kind: kind)
        frame.resetOperands()
        frames.append(frame)
      } else {
        let close = closeBracket(outdented: outdented)
        frame.fields.append(close)
        frames[parentIndex].appendOperand(RawSyntax(.expression(kind), frame.fields))
      }

    case .constructorDomain(let binding):
      frame.fields.append(RawSyntax(.quantifierBinding, binding + [expression]))
      if !hasAbandonedParsing, outdented {
        abandonParsing("invalidJunctionIndentation", "Function constructor separator falls outside the junction item.")
      }
      if !hasAbandonedParsing, let comma = consume(if: .punctuation, ",") {
        frame.fields.append(comma)
        startFunctionConstructorBinding(in: &frame)
        frame.resetOperands()
        frames.append(frame)
        return
      }
      if !hasAbandonedParsing, atMapsto {
        frame.fields.append(consumeAnyToken())
      } else {
        if !hasAbandonedParsing {
          diagnoseMissing("missingFunctionConstructorSeparator", "Expected '|->' after the function binding.")
        }
        frame.fields.append(missingToken(.punctuation, "|->"))
      }
      frame.bracketPhase = .constructorBody
      frame.resetOperands()
      frames.append(frame)

    case .constructorBody, .functionSetRange:
      let close = closeBracket(outdented: outdented)
      frame.fields.append(contentsOf: [expression, close])
      let kind: ExprSyntax.Kind
      if case .constructorBody = phase {
        kind = .functionConstructor
      } else {
        kind = .functionSet
      }
      frames[parentIndex].appendOperand(RawSyntax(.expression(kind), frame.fields))
    }
  }

  private mutating func closeBracket(outdented: Bool) -> RawSyntax {
    if !hasAbandonedParsing, outdented {
      abandonParsing("invalidJunctionIndentation", "Bracket delimiter falls outside the junction item.")
    }
    if hasAbandonedParsing {
      return missingToken(.punctuation, "]")
    }
    return expect(.punctuation, "]", diagnostic: "missingRightBracket")
  }

  private var currentPrefixOperator: ExprSyntax.PrefixOperator? {
    guard at(.punctuation) || at(.keyword) else { return nil }
    return ExprSyntax.PrefixOperator(spelling: currentToken.text)
  }

  private var atExpressionDefinitionStart: Bool {
    atDefinitionStart || atParameterizedDefinitionStart || atInfixDefinitionStart
      || unaryOperatorDefinitionKind != nil || atIndexedLocalDefinitionStart
  }

  private func currentLocalDefinitionKind() -> SyntaxKind? {
    if atDefinitionStart || atParameterizedDefinitionStart { return .operatorDeclaration }
    if atInfixDefinitionStart { return .infixOperatorDeclaration }
    if let unary = unaryOperatorDefinitionKind { return unary }
    // After LET or a completed definition, a binding head suffices for recovery.
    if lookaheadPastIndexedBindingName() != nil {
      return .functionDeclaration
    }
    return nil
  }

  /// Indexed expressions can also begin with a membership expression. Only a
  /// matching closing bracket and defining operator make one a subsequent definition.
  var atIndexedLocalDefinitionStart: Bool {
    guard var lookahead = lookaheadPastIndexedBindingName() else { return false }
    var depth = 1
    while let token = lookahead.next(), token.tokenKind != .endOfFile, token.tokenKind != .delimiter {
      guard token.tokenKind == .punctuation else { continue }
      switch token.text {
      case "[":
        depth += 1
      case "]", "]_":
        depth -= 1
        if depth == 0 {
          return token.text == "]" && lookahead.peek().isSpelled(.definingOperator)
        }
      default:
        break
      }
    }
    return false
  }

  private func lookaheadPastIndexedBindingName() -> Lexer.LexemeSequence? {
    guard at(.identifier), peek().tokenKind == .punctuation, peek().text == "[" else { return nil }
    var lookahead = lexemes
    _ = lookahead.next()
    guard let binder = lookahead.next() else { return nil }
    if binder.tupleOpening != nil { return lookahead }
    let separator = lookahead.peek()
    guard binder.tokenKind == .identifier, separator.tokenKind == .punctuation,
      separator.isMembershipOperator || separator.text == ","
    else { return nil }
    return lookahead
  }

  private mutating func startLocalDefinitionOrBody(in frame: inout ExpressionSequence) {
    while !hasAbandonedParsing, currentToken.column > frame.layoutColumn {
      if at(.keyword, "RECURSIVE") {
        frame.fields.append(parseRecursiveDeclaration(after: frame.layoutColumn))
        continue
      }
      guard let kind = currentLocalDefinitionKind() else { break }
      startLocalDefinition(kind, in: &frame)
      if frame.localDefinition != nil { return }
    }

    let hasDeclaration = frame.fields.count > 1
    if !hasAbandonedParsing, hasDeclaration, currentToken.column > frame.layoutColumn,
      let keyword = consume(if: .keyword, "IN")
    {
      frame.fields.append(keyword)
    } else {
      if !hasAbandonedParsing {
        let message = hasDeclaration
          ? "Expected IN or another local declaration."
          : "Expected a local declaration after LET."
        abandonParsing("unsupportedLetDefinition", message)
      }
      if hasDeclaration { frame.fields.append(missingToken(.keyword, "IN")) }
    }
    frame.localDefinition = nil
  }

  private mutating func startLocalDefinition(_ kind: SyntaxKind, in frame: inout ExpressionSequence) {
    switch kind {
    case .infixOperatorDeclaration:
      frame.localDefinitionHeader = consumeInfixDefinitionHead()
      frame.localDefinition = .body(kind)
      return
    case .prefixOperatorDeclaration, .postfixOperatorDeclaration:
      frame.localDefinitionHeader = consumeUnaryDefinitionHead()
      frame.localDefinition = .body(kind)
      return
    default:
      break
    }
    let name = expectIdentifier()
    if kind == .functionDeclaration {
      let open = consumeAnyToken()
      frame.localDefinitionHeader = [name, open]
      startLocalFunctionBinding(in: &frame)
    } else {
      let parameters = parseOperatorParameters()
      let equals =
        hasAbandonedParsing
        ? missingToken(.punctuation, "==")
        : expect(.definingOperator, diagnostic: "missingDefiningOperator")
      frame.localDefinitionHeader = [name] + parameters + [equals]
      if !hasAbandonedParsing, at(.keyword, "INSTANCE") {
        let inClosesLet = inClosesLetAfterInstanceKeyword()
        frame.localDefinitionHeader.append(contentsOf: parseInstantiationHeader(
          stoppingBefore: inClosesLet ? .letBody : .none
        ))
        if let keyword = consume(if: .keyword, "WITH") {
          frame.localDefinitionHeader.append(keyword)
          let header = parseInstanceSubstitutionHeader()
          frame.localDefinition = .instanceSubstitution(header)
        } else {
          finishLocalDeclaration(.instanceDeclaration, in: &frame)
        }
      } else {
        frame.localDefinition = .body(kind)
      }
    }
  }

  private func inClosesLetAfterInstanceKeyword() -> Bool {
    guard peek().text == "IN" else { return false }
    var following = self
    _ = following.consumeAnyToken()  // INSTANCE
    _ = following.consumeAnyToken()  // IN
    // IN can itself name an instance. A clause, another declaration, or the
    // actual IN delimiter must then follow before the LET body.
    return !following.at(.keyword, "WITH") && !following.at(.keyword, "IN")
      && !following.at(.keyword, "RECURSIVE") && !following.atExpressionDefinitionStart
  }

  private mutating func startLocalFunctionBinding(in frame: inout ExpressionSequence) {
    let binding = parseBindingPrefix(after: frame.layoutColumn, allowsMultipleNames: true, requiresDomain: true)
    frame.localDefinition = .functionDomain(binding.fields)
  }

  private mutating func finishLocalDefinition(
    _ phase: LocalDefinitionPhase, in frame: inout ExpressionSequence, expression: RawSyntax, outdented: Bool
  ) {
    switch phase {
    case .functionDomain(let binding):
      frame.localDefinitionHeader.append(RawSyntax(.quantifierBinding, binding + [expression]))
      if !hasAbandonedParsing, !outdented, let comma = consume(if: .punctuation, ",") {
        frame.localDefinitionHeader.append(comma)
        startLocalFunctionBinding(in: &frame)
      } else {
        let close = closeBracket(outdented: outdented)
        let equals =
          hasAbandonedParsing
          ? missingToken(.punctuation, "==")
          : expect(.definingOperator, diagnostic: "missingDefiningOperator")
        frame.localDefinitionHeader.append(contentsOf: [close, equals])
        frame.localDefinition = .body(.functionDeclaration)
      }
    case .body(let kind):
      frame.localDefinitionHeader.append(expression)
      finishLocalDeclaration(kind, in: &frame)
      startLocalDefinitionOrBody(in: &frame)
    case .instanceSubstitution(let header):
      frame.localDefinitionHeader.append(RawSyntax(.substitution, header + [expression]))
      if !hasAbandonedParsing, !outdented, let comma = consume(if: .punctuation, ",") {
        frame.localDefinitionHeader.append(comma)
        let next = parseInstanceSubstitutionHeader()
        frame.localDefinition = .instanceSubstitution(next)
      } else {
        finishLocalDeclaration(.instanceDeclaration, in: &frame)
        startLocalDefinitionOrBody(in: &frame)
      }
    }
  }

  private func finishLocalDeclaration(_ kind: SyntaxKind, in frame: inout ExpressionSequence) {
    frame.fields.append(RawSyntax(kind, frame.localDefinitionHeader))
    frame.localDefinitionHeader = []
    frame.localDefinition = nil
  }

  private mutating func abandonPrecedenceConflict(_ pending: SequenceOperator, in frame: inout ExpressionSequence) {
    abandonParsing(
      "precedenceConflict",
      "Use parentheses to disambiguate '\(pending.spelling)' and '\(currentToken.text)'."
    )
    frame.preserveUnresolvedSequence()
  }

  private var currentInfixOperator: ExprSyntax.Operator? {
    guard at(.punctuation), !atProofStepStart else { return nil }
    return ExprSyntax.Operator(spelling: currentToken.text)
  }

  private var currentSequenceInfixOperator: SequenceOperator? {
    if let op = currentInfixOperator { return .infix(op) }
    guard at(.punctuation), OperatorReferenceExprSyntax.isCartesianSpelling(currentToken.spelling) else { return nil }
    return .cartesianProduct
  }
}

private enum FieldNameRole {
  case ordinary, firstLiteralField, member, exceptPath
}

private enum BracketPhase {
  case base, exceptPath, exceptIndex, exceptValue
  case recordValue(ExprSyntax.Kind, [RawSyntax])
  case constructorDomain([RawSyntax]), constructorBody, functionSetRange
}

private enum SetPhase {
  case filterDomain([RawSyntax])
  case filterPredicate
  case mapDomain([RawSyntax])
}

private enum CasePhase {
  case condition
  case value(condition: RawSyntax, arrow: RawSyntax, isOther: Bool)
}

private enum ActionPhase {
  case alwaysBody
  case frame(ExprSyntax.Kind)
  case fairnessFrame
  case fairnessAction
}

private enum LocalDefinitionPhase {
  case functionDomain([RawSyntax])
  case body(SyntaxKind)
  case instanceSubstitution([RawSyntax])
}

private enum SequenceOperator: Equatable {
  case infix(ExprSyntax.Operator)
  case prefix(ExprSyntax.PrefixOperator)
  case cartesianProduct

  var binding: ClosedRange<Int> {
    switch self {
    case .infix(let op): op.binding
    case .prefix(let op): op.binding
    case .cartesianProduct: 100...130
    }
  }

  var spelling: String {
    switch self {
    case .infix(let op): op.rawValue
    case .prefix(let op): op.rawValue
    case .cartesianProduct: "\\X"
    }
  }

  var isLeftAssociative: Bool {
    switch self {
    case .infix(let op): op.isLeftAssociative
    case .prefix: false
    case .cartesianProduct: true
    }
  }
}

private struct ExpressionSequence {
  let group: ExprSyntax.Kind?
  let layoutColumn: Int
  let inheritedPreviousValue: Bool
  let usesCallerTerminator: Bool
  let allowsOperatorArgument: Bool
  var fields: [RawSyntax]
  var tupleOpening: TupleDelimiter?
  var labelRange: Range<Int>?
  var localDefinition: LocalDefinitionPhase?
  var localDefinitionHeader: [RawSyntax] = []
  var quantifierBinding: [RawSyntax]?
  var quantifierAllowsMultipleBindings = false
  var bracketPhase: BracketPhase?
  var setPhase: SetPhase?
  var casePhase: CasePhase?
  var actionPhase: ActionPhase?
  var exceptPath: [RawSyntax] = []
  private(set) var expectsOperand = true
  private var operands: [RawSyntax] = []
  private var operators: [(kind: SequenceOperator, token: RawSyntax)] = []

  init(
    group: ExprSyntax.Kind? = nil, fields: [RawSyntax] = [], layoutColumn: Int = -1,
    inheritedPreviousValue: Bool = false, usesCallerTerminator: Bool = false, allowsOperatorArgument: Bool = false
  ) {
    self.group = group
    self.fields = fields
    self.layoutColumn = layoutColumn
    self.inheritedPreviousValue = inheritedPreviousValue
    self.usesCallerTerminator = usesCallerTerminator
    self.allowsOperatorArgument = allowsOperatorArgument
  }

  var allowsPreviousValue: Bool {
    if case .exceptValue = bracketPhase { return true }
    return inheritedPreviousValue
  }

  var allowsCallerTerminator: Bool {
    if case .condition = casePhase { return false }
    return usesCallerTerminator && quantifierBinding == nil && localDefinition == nil
  }

  /// Bare operators and LAMBDA can occupy an entire argument or substitution value.
  var canStartOperatorArgument: Bool {
    (allowsOperatorArgument || group == .operatorApplication || group == .subexpressionApplication || isLocalSubstitution)
      && operands.isEmpty && operators.isEmpty
  }

  private var isLocalSubstitution: Bool {
    if case .instanceSubstitution = localDefinition { return true }
    return false
  }

  var isParsingLocalFunctionDomain: Bool {
    if case .functionDomain = localDefinition { return true }
    return false
  }

  var isParsingActionFrame: Bool {
    switch actionPhase {
    case .frame, .fairnessFrame: true
    default: false
    }
  }

  var isParsingFairnessFrame: Bool {
    if case .fairnessFrame = actionPhase { return true }
    return false
  }

  mutating func resetOperands() {
    operands.removeAll(keepingCapacity: true)
    expectsOperand = true
  }

  var endsInMissingOperand: Bool {
    operands.last?.kind == .expression(.missing)
  }

  var endsInInteger: Bool {
    operands.last?.kind == .expression(.integer)
  }

  var hasOperatorApplicationBase: Bool {
    let kind = operands.last?.kind
    return kind == .expression(.reference) || kind == .expression(.qualifiedReference)
  }

  var hasQualifiedReferenceBase: Bool {
    hasOperatorApplicationBase || operands.last?.kind == .expression(.operatorApplication)
      || operands.last?.kind == .expression(.operatorReference)
      || operands.last?.kind == .expression(.subexpressionIndex)
      || operands.last?.kind == .expression(.subexpressionApplication)
      || operands.last?.kind == .expression(.subexpressionColon)
      || operands.last?.kind == .expression(.subexpressionNavigation)
      || operands.last?.kind == .expression(.proofStepReference)
  }

  /// SANY requires the label to annotate a subexpression that would have
  /// the same grouping if the label were removed.
  func labelChangesGrouping(of body: RawSyntax) -> Bool {
    guard let pending = operators.last?.kind.binding else { return false }
    switch body.kind {
    case .expression(.infix(let op)): return pending.upperBound >= op.binding.lowerBound
    case .expression(.prime): return pending.upperBound >= ExprSyntax.postfixBinding.lowerBound
    default: return false
    }
  }

  mutating func appendOperand(_ operand: RawSyntax) {
    operands.append(operand)
    expectsOperand = false
  }

  mutating func takeOperand() -> RawSyntax {
    expectsOperand = true
    return operands.removeLast()
  }

  mutating func appendPostfix(_ kind: ExprSyntax.Kind, _ token: RawSyntax) {
    let operand = operands.removeLast()
    operands.append(RawSyntax(.expression(kind), [operand, token]))
  }

  mutating func appendOperator(_ kind: SequenceOperator, _ token: RawSyntax) {
    operators.append((kind, token))
    expectsOperand = true
  }

  /// Fold operators that bind before the incoming operator. Return the
  /// conflicting pending operator if the pair requires explicit grouping.
  mutating func reduce(before binding: ClosedRange<Int>, repeated: SequenceOperator? = nil) -> SequenceOperator? {
    while let pending = operators.last, pending.kind.binding.upperBound >= binding.lowerBound {
      // Fold a whole product chain at once, with one flat child allocation.
      if pending.kind == .cartesianProduct, repeated == .cartesianProduct { return nil }
      if pending.kind.binding.lowerBound <= binding.upperBound, pending.kind != repeated {
        return pending.kind
      }
      reduceLastOperator()
    }
    return nil
  }

  mutating func preserveUnresolvedSequence() {
    var unresolved: [RawSyntax] = []
    var operandIndex = 0
    for op in operators {
      switch op.kind {
      case .prefix:
        break
      case .infix, .cartesianProduct:
        unresolved.append(operands[operandIndex])
        operandIndex += 1
      }
      unresolved.append(op.token)
    }
    unresolved.append(operands[operandIndex])
    operands = [RawSyntax(.expression(.missing), [RawSyntax(.unexpectedNodes, unresolved)])]
    operators.removeAll()
  }

  mutating func finish() -> RawSyntax {
    while !operators.isEmpty {
      reduceLastOperator()
    }
    return operands[0]
  }

  private mutating func reduceLastOperator() {
    let op = operators.removeLast()
    let right = operands.removeLast()
    switch op.kind {
    case .infix(let kind):
      let left = operands.removeLast()
      operands.append(RawSyntax(.expression(.infix(kind)), [left, op.token, right]))
    case .prefix(let kind):
      operands.append(RawSyntax(.expression(.prefix(kind)), [op.token, right]))
    case .cartesianProduct:
      var children = [right, op.token]
      while let previous = operators.last, previous.kind == .cartesianProduct {
        children.append(operands.removeLast())
        children.append(operators.removeLast().token)
      }
      children.append(operands.removeLast())
      children.reverse()
      operands.append(RawSyntax(.expression(.cartesianProduct), children))
    }
  }
}

private extension ExprSyntax.Kind {
  var allowsEmptyContents: Bool {
    self == .tuple || self == .setEnumeration
  }

  var containsCommaSeparatedExpressions: Bool {
    allowsEmptyContents || self == .functionEvaluation || self == .operatorApplication || self == .subexpressionApplication
  }

  var closingDelimiter: (spelling: String, diagnostic: String) {
    switch self {
    case .tuple: (">>", "missingRightAngle")
    case .setEnumeration: ("}", "missingRightBrace")
    case .functionEvaluation: ("]", "missingRightBracket")
    default: (")", "missingRightParen")
    }
  }
}

private extension ExprSyntax.Operator {
  var isJunction: Bool {
    self == .and || self == .or
  }

}
