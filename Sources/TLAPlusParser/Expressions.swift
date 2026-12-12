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
  /// Parse a sequence of expressions. Each open group has its own sequence
  /// frame, and the fixed operator table determines when infix nodes can fold.
  ///
  /// The caller can stop the sequence before a separator or keyword. A
  /// parenthesized expression has its own terminator at the next nesting level.
  mutating func parseSequenceExpression(
    stoppingBefore isTerminator: (Lexer.Lexeme) -> Bool = { _ in false },
    nestingLevel: Int = 0
  ) -> RawSyntax {
    var frames = [ExpressionSequence()]

    // Each iteration consumes a token, fills an operand slot, or closes a
    // frame. Closing a frame can synthesize its delimiter at the same offset.
    while true {
      let index = frames.count - 1
      let atCallerTerminator = !hasAbandonedParsing && index == 0 && isTerminator(currentToken)
      let column = currentToken.column
      let outdented = column <= frames[index].layoutColumn

      if frames[index].expectsOperand {
        if !hasAbandonedParsing, outdented {
          abandonParsing("missingJunctionOperand", "Expected an expression to the right of the bullet.")
        }
        if !hasAbandonedParsing, !atCallerTerminator, let bullet = currentInfixOperator, bullet.isJunction {
          guard nestingLevel + index < maximumNestingLevel else {
            abandonParsing("maximumNestingLevel", "Expression nesting exceeds the parser limit.")
            continue
          }
          frames.append(
            ExpressionSequence(group: .junctionList(bullet), fields: [consumeAnyToken()], layoutColumn: column)
          )
          continue
        }
        if !hasAbandonedParsing, !atCallerTerminator,
          at(.punctuation, "(") || at(.punctuation, "<<") || at(.keyword, "IF")
        {
          if nestingLevel + index < maximumNestingLevel {
            let kind: ExprSyntax.Kind =
              at(.keyword, "IF") ? .conditional : at(.punctuation, "<<") ? .tuple : .parentheses
            let open = consumeAnyToken()
            if kind == .tuple, let close = consume(if: .punctuation, ">>") {
              frames[index].appendOperand(RawSyntax(.expression(.tuple), [open, close]))
            } else {
              frames.append(ExpressionSequence(group: kind, fields: [open], layoutColumn: frames[index].layoutColumn))
            }
          } else {
            abandonParsing("maximumNestingLevel", "Expression nesting exceeds the parser limit.")
          }
          continue
        }

        let operand = parsePrimaryExpression(atCallerTerminator: atCallerTerminator)
        frames[index].appendOperand(operand)
        continue
      }

      if !hasAbandonedParsing, !atCallerTerminator, !outdented, !frames[index].endsInMissingOperand {
        if let prime = consume(if: .punctuation, "'") {
          frames[index].appendPrime(prime)
          continue
        }
        if frames[index].layoutColumn >= 0, at(.punctuation, "::") {
          abandonParsing("unsupportedJunctionList", "Labeled junction items are outside the supported grammar.")
        } else if at(.punctuation), ["(", "[", ".", "!"].contains(currentToken.text) {
          abandonParsing("unsupportedExpression", "This postfix expression is outside the supported grammar.")
        } else if let incoming = currentInfixOperator {
          if incoming.isJunction && !frames[index].endsInJunction
            && currentToken.leadingTrivia.contains(where: { $0 == 10 || $0 == 13 })
          {
            abandonParsing("unsupportedJunctionList", "A junction at the beginning of a line requires layout parsing.")
          } else if let pending = frames[index].reduce(before: incoming) {
            abandonParsing(
              "precedenceConflict",
              "Use parentheses to disambiguate '\(pending.rawValue)' and '\(currentToken.text)'."
            )
            frames[index].preserveUnresolvedSequence()
          } else {
            let token = consumeAnyToken()
            frames[index].appendOperator(incoming, token)
            continue
          }
        }
      }

      var finished = frames.removeLast()
      let expression = finished.finish()
      guard let kind = finished.group else { return expression }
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
          frames.append(ExpressionSequence(group: kind, fields: finished.fields, layoutColumn: finished.layoutColumn))
          continue
        }
      } else if kind == .tuple, !hasAbandonedParsing, let comma = consume(if: .punctuation, ",") {
        finished.fields.append(comma)
        finished.resetOperands()
        frames.append(finished)
        continue
      } else {
        if outdented && !hasAbandonedParsing {
          abandonParsing("invalidJunctionIndentation", "Group delimiter falls outside the junction item.")
        }
        let delimiter = kind == .tuple ? ">>" : ")"
        let close =
          hasAbandonedParsing
          ? missingToken(.punctuation, delimiter)
          : expect(.punctuation, delimiter, diagnostic: kind == .tuple ? "missingRightAngle" : "missingRightParen")
        finished.fields.append(close)
      }
      let group = RawSyntax(.expression(kind), finished.fields)
      frames[index - 1].appendOperand(group)
    }
  }

  private mutating func parsePrimaryExpression(atCallerTerminator: Bool) -> RawSyntax {
    if hasAbandonedParsing {
      return RawSyntax(.expression(.missing), [])
    }
    if atCallerTerminator || at(.endOfFile) || at(.delimiter) || at(.punctuation, ")") || atDefinitionStart
      || at(.keyword, "VARIABLE") || at(.keyword, "VARIABLES") || at(.keyword, "EXTENDS")
      || at(.keyword, "THEN") || at(.keyword, "ELSE")
    {
      diagnoseMissing("missingExpression", "Expected an expression.")
      return RawSyntax(.expression(.missing), [])
    }

    switch currentToken.tokenKind {
    case .identifier:
      let name = consumeAnyToken()
      if let bang = consume(if: .punctuation, "!") {
        return RawSyntax(.expression(.qualifiedReference), [name, bang, expectIdentifier()])
      }
      return RawSyntax(.expression(.reference), [name])
    case .punctuation where currentToken.text == "[]" && peek().text == "[":
      return parseAlwaysStuttering()
    case .integer:
      return RawSyntax(.expression(.integer), [consumeAnyToken()])
    case .stringLiteral:
      return RawSyntax(.expression(.stringLiteral), [consumeAnyToken()])
    default:
      if currentInfixOperator?.isJunction == true {
        abandonParsing(
          "unsupportedJunctionList",
          "Indented conjunction and disjunction lists are outside the supported grammar."
        )
      } else {
        abandonParsing("unsupportedExpression", "This expression is outside the supported grammar.")
      }
      return RawSyntax(.expression(.missing), [])
    }
  }

  private var currentInfixOperator: ExprSyntax.Operator? {
    guard at(.punctuation) else { return nil }
    return ExprSyntax.Operator(spelling: currentToken.text)
  }
}

private struct ExpressionSequence {
  let group: ExprSyntax.Kind?
  let layoutColumn: Int
  var fields: [RawSyntax]
  private var operands: [RawSyntax] = []
  private var operators: [(kind: ExprSyntax.Operator, token: RawSyntax)] = []

  init(group: ExprSyntax.Kind? = nil, fields: [RawSyntax] = [], layoutColumn: Int = -1) {
    self.group = group
    self.fields = fields
    self.layoutColumn = layoutColumn
  }

  mutating func resetOperands() {
    operands.removeAll(keepingCapacity: true)
  }

  var expectsOperand: Bool {
    operands.count == operators.count
  }

  var endsInMissingOperand: Bool {
    operands.last?.kind == .expression(.missing)
  }

  var endsInJunction: Bool {
    if case .expression(.junctionList) = operands.last?.kind { return true }
    return false
  }

  mutating func appendOperand(_ operand: RawSyntax) {
    operands.append(operand)
  }

  mutating func appendPrime(_ token: RawSyntax) {
    let operand = operands.removeLast()
    operands.append(RawSyntax(.expression(.prime), [operand, token]))
  }

  mutating func appendOperator(_ kind: ExprSyntax.Operator, _ token: RawSyntax) {
    operators.append((kind, token))
  }

  /// Fold operators that bind before the incoming operator. Return the
  /// conflicting pending operator if the pair requires explicit grouping.
  mutating func reduce(before incoming: ExprSyntax.Operator) -> ExprSyntax.Operator? {
    while let pending = operators.last, pending.kind.binding.upperBound >= incoming.binding.lowerBound {
      if pending.kind.binding.lowerBound <= incoming.binding.upperBound,
        pending.kind != incoming || !incoming.isLeftAssociative
      {
        return pending.kind
      }
      reduceLastOperator()
    }
    return nil
  }

  mutating func preserveUnresolvedSequence() {
    var unresolved = [operands[0]]
    for (index, op) in operators.enumerated() {
      unresolved.append(contentsOf: [op.token, operands[index + 1]])
    }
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
    let left = operands.removeLast()
    operands.append(RawSyntax(.expression(.infix(op.kind)), [left, op.token, right]))
  }
}

private extension ExprSyntax.Operator {
  var isJunction: Bool {
    self == .and || self == .or
  }

}
