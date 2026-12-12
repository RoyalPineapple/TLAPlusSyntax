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
    var frames = [ExpressionSequence(openingParen: nil)]

    // Each iteration consumes a token, fills an operand slot, or closes a
    // frame. Closing a frame can synthesize its delimiter at the same offset.
    while true {
      let index = frames.count - 1
      let atCallerTerminator = !hasAbandonedParsing && index == 0 && isTerminator(currentToken)

      if frames[index].expectsOperand {
        if !hasAbandonedParsing, !atCallerTerminator, at(.punctuation, "(") {
          if nestingLevel + index < maximumNestingLevel {
            let open = consumeAnyToken()
            frames.append(ExpressionSequence(openingParen: open))
          } else {
            abandonParsing("maximumNestingLevel", "Expression nesting exceeds the parser limit.")
          }
          continue
        }

        let operand = parsePrimaryExpression(atCallerTerminator: atCallerTerminator)
        frames[index].appendOperand(operand)
        continue
      }

      if !hasAbandonedParsing, !atCallerTerminator, !frames[index].endsInMissingOperand {
        if let prime = consume(if: .punctuation, "'") {
          frames[index].appendPrime(prime)
          continue
        }
        if at(.punctuation), ["(", "[", ".", "!"].contains(currentToken.text) {
          abandonParsing("unsupportedExpression", "This postfix expression is outside the supported grammar.")
        } else if let incoming = currentInfixOperator {
          if incoming.isJunction && currentToken.leadingTrivia.contains(where: { $0 == 10 || $0 == 13 }) {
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
      guard let open = finished.openingParen else { return expression }
      let close = hasAbandonedParsing
        ? missingToken(.punctuation, ")")
        : expect(.punctuation, ")", diagnostic: "missingRightParen")
      let group = RawSyntax(.expression(.parentheses), [open, expression, close])
      frames[index - 1].appendOperand(group)
    }
  }

  private mutating func parsePrimaryExpression(atCallerTerminator: Bool) -> RawSyntax {
    if hasAbandonedParsing {
      return RawSyntax(.expression(.missing), [])
    }
    if atCallerTerminator || at(.endOfFile) || at(.delimiter) || at(.punctuation, ")") || atDefinitionStart
      || at(.keyword, "VARIABLE") || at(.keyword, "VARIABLES") || at(.keyword, "EXTENDS")
    {
      diagnoseMissing("missingExpression", "Expected an expression.")
      return RawSyntax(.expression(.missing), [])
    }

    switch currentToken.tokenKind {
    case .identifier:
      return RawSyntax(.expression(.reference), [consumeAnyToken()])
    case .integer:
      return RawSyntax(.expression(.integer), [consumeAnyToken()])
    case .stringLiteral:
      return RawSyntax(.expression(.stringLiteral), [consumeAnyToken()])
    default:
      if currentInfixOperator?.isJunction == true {
        abandonParsing("unsupportedJunctionList", "Indented conjunction and disjunction lists are outside the supported grammar.")
      } else {
        abandonParsing("unsupportedExpression", "This expression is outside the supported grammar.")
      }
      return RawSyntax(.expression(.missing), [])
    }
  }

  private var currentInfixOperator: ExprSyntax.Operator? {
    guard at(.punctuation) else { return nil }
    switch currentToken.text {
    case "\\land", "∧": return .and
    case "\\lor", "∨": return .or
    case "∈": return .member
    default: return ExprSyntax.Operator(rawValue: currentToken.text)
    }
  }
}

private struct ExpressionSequence {
  let openingParen: RawSyntax?
  private var operands: [RawSyntax] = []
  private var operators: [(kind: ExprSyntax.Operator, token: RawSyntax)] = []

  init(openingParen: RawSyntax?) {
    self.openingParen = openingParen
  }

  var expectsOperand: Bool {
    operands.count == operators.count
  }

  var endsInMissingOperand: Bool {
    operands.last?.kind == .expression(.missing)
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
    while let pending = operators.last, pending.kind.rank >= incoming.rank {
      if pending.kind.rank == incoming.rank,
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

  // SANY only reduces an equal-rank pair when they are the same left
  // associative operator. In this slice each operator has an exact rank.
  var isLeftAssociative: Bool {
    switch self {
    case .add, .subtract, .multiply, .and, .or: true
    case .equal, .lessThan, .member, .range: false
    }
  }
}
