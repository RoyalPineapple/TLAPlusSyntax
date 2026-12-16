//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
// Ported from SANY's tla2sany/parser/OperatorStack.java
// (github.com/tlaplus/tlaplus 5e4bb0c, MIT License).
// Copyright (c) 2003 Compaq Corporation. All rights reserved.
//
//===----------------------------------------------------------------------===//

#if compiler(>=6)
@_spi(RawSyntax) internal import TLAPlusSyntax
#else
@_spi(RawSyntax) import TLAPlusSyntax
#endif

/// One level of SANY's `OperatorStack`: the operands and operators of the
/// expression being parsed, reduced by precedence as they are pushed.
///
/// Where SANY throws a `ParseException` the stack instead inserts a missing
/// operand or a missing operator, so that every input reduces to one tree. A
/// precedence conflict between two operators is reduced as if the left one
/// bound tighter; `TLAPlusParserDiagnostics` reports conflicts from the tree.
struct OperatorStack {
  enum OperatorNode {
    case token(RawTokenSyntax)
    /// SANY's `VoidOperator`, pushed by `finalReduce`; it never reduces.
    case void
    /// The postfix `[` of a function application, `f[args]`.
    case functionApplication(
      leftSquare: RawTokenSyntax,
      arguments: RawExprListSyntax,
      unexpectedBeforeRightSquare: RawUnexpectedNodesSyntax?,
      rightSquare: RawTokenSyntax
    )
  }

  enum Element {
    case expression(RawExprSyntax)
    case `operator`(Operator, OperatorNode)

    var isOperator: Bool {
      if case .operator = self { return true }
      return false
    }
  }

  var elements: [Element] = []

  /// SANY's `preInEmptyTop`: the stack is empty or its top is a prefix or
  /// infix operator, so an operand comes next.
  var preInEmptyTop: Bool {
    guard let top = elements.last else {
      return true
    }
    if case .operator(let op, _) = top {
      return op.isPrefix || op.isInfix
    }
    return false
  }
}

extension Operator {
  /// The operator of a missing infix token the stack inserts between two
  /// adjacent operands. It binds more loosely than any TLA+ operator.
  static let missing = Operator(identifier: "", low: 1, high: 1, associativity: .none, fixity: .infix)
}

extension Parser {
  /// SANY's `pushOnStack` followed by `reduceStack` (which SANY skips while the
  /// stack holds one element).
  mutating func pushOperator(_ op: Operator, _ node: OperatorStack.OperatorNode, on stack: inout OperatorStack) {
    if op.identifier != Operator.missing.identifier {
      self.lastOperator = op
    }
    stack.elements.append(.operator(op, node))
    if stack.elements.count != 1 {
      self.reduceStack(&stack)
    }
  }

  /// Pushes the operator token `token`, looking up its precedence.
  mutating func pushOperator(token: RawTokenSyntax, on stack: inout OperatorStack) {
    let op = Operators.operator(token.tokenText) ?? .missing
    self.pushOperator(op, .token(token), on: &stack)
  }

  /// Records SANY's "Precedence conflict between ops" on the operator at
  /// `index`, the operator SANY's message locates.
  private mutating func markPrecedenceConflict(_ stack: inout OperatorStack, at index: Int) {
    guard case .operator(let op, let node) = stack.elements[index] else {
      return
    }
    switch node {
    case .token(let token):
      stack.elements[index] = .operator(op, .token(self.withDiagnostic(.precedenceConflict, on: token)))
    case .functionApplication(let leftSquare, let arguments, let unexpectedBeforeRightSquare, let rightSquare):
      stack.elements[index] = .operator(
        op,
        .functionApplication(
          leftSquare: self.withDiagnostic(.precedenceConflict, on: leftSquare),
          arguments: arguments,
          unexpectedBeforeRightSquare: unexpectedBeforeRightSquare,
          rightSquare: rightSquare
        )
      )
    case .void:
      break
    }
  }

  private mutating func missingOperand() -> OperatorStack.Element {
    return .expression(RawExprSyntax(RawMissingExprSyntax(placeholder: self.missingToken(.identifier), arena: self.arena)))
  }

  private mutating func missingOperator() -> OperatorStack.Element {
    return .operator(.missing, .token(self.missingToken(.infixOperator, text: nil)))
  }

  private func expression(_ element: OperatorStack.Element) -> RawExprSyntax {
    guard case .expression(let expr) = element else {
      preconditionFailure("Expected an operand on the operator stack")
    }
    return expr
  }

  private func token(_ element: OperatorStack.Element) -> RawTokenSyntax {
    guard case .operator(_, .token(let token)) = element else {
      preconditionFailure("Expected an operator token on the operator stack")
    }
    return token
  }

  /// SANY's `reduceInfix`: `left op right` below the top become one operand.
  private mutating func reduceInfix(_ stack: inout OperatorStack) {
    let n = stack.elements.count - 1
    guard n >= 3 else { return }
    let expr = RawInfixOperatorExprSyntax(
      leftOperand: expression(stack.elements[n - 3]),
      operator: token(stack.elements[n - 2]),
      rightOperand: expression(stack.elements[n - 1]),
      arena: self.arena
    )
    stack.elements.removeSubrange(n - 2...n - 1)
    stack.elements[n - 3] = .expression(RawExprSyntax(expr))
  }

  /// SANY's `reducePrefix`: `op operand` below the top become one operand.
  private mutating func reducePrefix(_ stack: inout OperatorStack) {
    let n = stack.elements.count - 1
    guard n >= 2 else { return }
    let expr = RawPrefixOperatorExprSyntax(
      operator: token(stack.elements[n - 2]),
      operand: expression(stack.elements[n - 1]),
      arena: self.arena
    )
    stack.elements.remove(at: n - 1)
    stack.elements[n - 2] = .expression(RawExprSyntax(expr))
  }

  /// SANY's `reducePostfix`: `operand op` at the given operator index become one operand.
  private mutating func reducePostfix(_ stack: inout OperatorStack, at index: Int) {
    guard index > 0 else {
      stack.elements.insert(missingOperand(), at: 0)
      return
    }
    let operand = expression(stack.elements[index - 1])
    let reduced: RawExprSyntax
    switch stack.elements[index] {
    case .operator(_, .functionApplication(let leftSquare, let arguments, let unexpectedBeforeRightSquare, let rightSquare)):
      reduced = RawExprSyntax(
        RawFunctionApplicationExprSyntax(
          function: operand,
          leftSquare: leftSquare,
          arguments: arguments,
          unexpectedBeforeRightSquare,
          rightSquare: rightSquare,
          arena: self.arena
        )
      )
    case .operator(_, .token(let op)):
      reduced = RawExprSyntax(RawPostfixOperatorExprSyntax(operand: operand, operator: op, arena: self.arena))
    case .expression, .operator(_, .void):
      preconditionFailure("Expected a postfix operator on the operator stack")
    }
    stack.elements.remove(at: index)
    stack.elements[index - 1] = .expression(reduced)
  }

  /// SANY's `reduceStack`: reduces the stack as far as the operator on top
  /// allows.
  mutating func reduceStack(_ stack: inout OperatorStack) {
    var n: Int
    reduction: repeat {
      n = stack.elements.count - 1
      guard case .operator(let oR, _) = stack.elements[n] else {
        break reduction
      }
      // Recovery can place an operand immediately after a postfix
      // operator (for example, x'::y). Reduce that operator before
      // inserting a missing infix between the adjacent operands.
      if n >= 2, case .expression = stack.elements[n - 1],
        case .operator(let op, _) = stack.elements[n - 2], op.isPostfix
      {
        reducePostfix(&stack, at: n - 2)
        continue reduction
      }
      if oR.isPostfix {
        if n == 0 {
          // SANY: "Encountered postfix op on empty stack".
          stack.elements.insert(missingOperand(), at: 0)
          continue reduction
        }
        switch stack.elements[n - 1] {
        case .operator(let oL, _):
          if oL.isInfix || oL.isPrefix {
            // SANY: "Encountered postfix op following prefix or infix op".
            stack.elements.insert(missingOperand(), at: n)
            continue reduction
          }
          reducePostfix(&stack, at: n - 1)
        case .expression:
          guard n > 1 else {
            break reduction
          }
          switch stack.elements[n - 2] {
          case .operator(let oL, _):
            if !Operator.succ(oL, oR) && !Operator.prec(oL, oR) {
              // SANY: "Precedence conflict between ops", at oR. Reduce as
              // if oL bound tighter.
              markPrecedenceConflict(&stack, at: n)
            }
            if Operator.succ(oL, oR) || !Operator.prec(oL, oR) {
              if oL.isInfix {
                reduceInfix(&stack)
              } else if oL.isPrefix {
                reducePrefix(&stack)
              } else {
                stack.elements.insert(missingOperator(), at: n - 1)
                continue reduction
              }
            } else {
              break reduction
            }
          case .expression:
            // SANY: "follow each other without any intervening operator".
            stack.elements.insert(missingOperator(), at: n - 1)
            continue reduction
          }
        }
      } else if oR.isPrefix {
        if n == 0 {
          break reduction
        }
        switch stack.elements[n - 1] {
        case .operator(let oL, _):
          if oL.isPostfix {
            // SANY: "Encountered prefix op following postfix op".
            stack.elements.insert(missingOperator(), at: n)
            continue reduction
          }
          break reduction
        case .expression:
          // SANY: "Encountered prefix op following an expression".
          stack.elements.insert(missingOperator(), at: n)
          continue reduction
        }
      } else {
        // oR is infix.
        if n == 0 {
          if Operators.mixfix(oR) == nil {
            // SANY: "Encountered infix op on empty stack".
            stack.elements.insert(missingOperand(), at: 0)
            continue reduction
          }
          break reduction
        }
        switch stack.elements[n - 1] {
        case .operator(let oL, _):
          if oL.isInfix || oL.isPrefix {
            if Operators.mixfix(oR) == nil {
              // SANY: "Missing expression" or "Encountered infix op
              // following prefix or infix op".
              stack.elements.insert(missingOperand(), at: n)
              continue reduction
            }
            // A prefix reading of oR.
            if let mixR = Operators.mixfix(oR), Operator.succ(oL, mixR) || (oL == mixR && oL.assocLeft) {
              // SANY: "Precedence conflict between ops", at oL.
              markPrecedenceConflict(&stack, at: n - 1)
            }
            break reduction
          }
          reducePostfix(&stack, at: n - 1)
        case .expression:
          guard n > 1 else {
            break reduction
          }
          switch stack.elements[n - 2] {
          case .operator(var oL, _):
            if let mixL = Operators.mixfix(oL), n == 2 || stack.elements[n - 3].isOperator {
              oL = mixL
            }
            let reduces = Operator.succ(oL, oR) || (oL == oR && oL.assocLeft)
            let shifts = Operator.prec(oL, oR) || (oL == oR && oL.assocRight)
            if !reduces && !shifts {
              // SANY: "Precedence conflict between ops", at oL. Reduce as if
              // oL bound tighter.
              markPrecedenceConflict(&stack, at: n - 2)
            }
            if reduces || !shifts {
              if oL.isInfix {
                reduceInfix(&stack)
              } else if oL.isPrefix {
                reducePrefix(&stack)
              } else {
                // SANY: "Illegal combination of operators" (an operand
                // follows a postfix operator).
                stack.elements.insert(missingOperator(), at: n - 1)
                continue reduction
              }
            } else {
              break reduction
            }
          case .expression:
            stack.elements.insert(missingOperator(), at: n - 1)
            continue reduction
          }
        }
      }
    } while n != stack.elements.count - 1
  }

  /// SANY's `finalReduce`: reduces the stack to one operand.
  mutating func finalReduce(_ stack: inout OperatorStack) -> RawExprSyntax {
    if stack.elements.isEmpty {
      stack.elements.append(missingOperand())
    }
    stack.elements.append(.operator(.void, .void))
    self.reduceStack(&stack)
    precondition(stack.elements.count == 2, "The operator stack did not reduce to one operand")
    return expression(stack.elements[0])
  }

  /// SANY's `reduceRecord`: `operand . field` on top of the stack.
  mutating func reduceRecord(period: RawTokenSyntax, field: RawTokenSyntax, unexpectedBeforeField: RawUnexpectedNodesSyntax?, on stack: inout OperatorStack) {
    if case .operator(let op, _)? = stack.elements.last {
      if op.isPostfix, stack.elements.count >= 2, !stack.elements[stack.elements.count - 2].isOperator {
        reducePostfix(&stack, at: stack.elements.count - 1)
      } else {
        // SANY: "`.' follows operator" or "has no left hand side".
        stack.elements.append(missingOperand())
      }
    } else if stack.elements.isEmpty {
      stack.elements.append(missingOperand())
    }
    let base = expression(stack.elements[stack.elements.count - 1])
    let access = RawRecordFieldAccessExprSyntax(
      base: base,
      period: period,
      unexpectedBeforeField,
      field: field,
      arena: self.arena
    )
    stack.elements[stack.elements.count - 1] = .expression(RawExprSyntax(access))
  }
}
