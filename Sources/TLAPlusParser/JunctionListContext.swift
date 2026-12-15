//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
// Ported from SANY's tla2sany/parser/JunctionListContext.java
// (github.com/tlaplus/tlaplus 5e4bb0c, MIT License).
//
//===----------------------------------------------------------------------===//

#if compiler(>=6)
@_spi(RawSyntax) internal import TLAPlusSyntax
#else
@_spi(RawSyntax) import TLAPlusSyntax
#endif

/// The stack of bulleted conjunction and disjunction lists the parser is in,
/// each identified by the kind and column of its first bullet. A token belongs
/// to the innermost list's current item only if it starts right of the
/// list's column; a bullet of the same kind in the same column starts the
/// next item.
struct JunctionListContext {
  enum JunctionListType {
    case conjunction
    case disjunction

    /// SANY's `AND` (`/\`, `∧`) and `OR` (`\/`, `∨`) tokens. `\land` and
    /// `\lor` are ordinary infix operators and never bullets.
    init?(_ lexeme: Lexer.Lexeme) {
      guard lexeme.rawTokenKind == .infixOperator || lexeme.rawTokenKind == .conjunctionBullet
        || lexeme.rawTokenKind == .disjunctionBullet
      else {
        return nil
      }
      switch lexeme.tokenText {
      case "/\\", "∧": self = .conjunction
      case "\\/", "∨": self = .disjunction
      default: return nil
      }
    }
  }

  private struct JunctionListInfo {
    let type: JunctionListType
    let column: Int
  }

  private var stack: [JunctionListInfo] = []

  mutating func startNewJunctionList(column: Int, type: JunctionListType) {
    stack.append(JunctionListInfo(type: type, column: column))
  }

  mutating func terminateCurrentJunctionList() {
    stack.removeLast()
  }

  /// Whether a bullet of `type` at `column` starts the next item of the
  /// current list.
  func isNewBullet(column: Int, type: JunctionListType?) -> Bool {
    guard let head = stack.last, let type else {
      return false
    }
    return head.column == column && head.type == type
  }

  /// Whether a token at `column` lies right of the current list's bullets.
  func isAboveCurrent(column: Int) -> Bool {
    guard let head = stack.last else {
      return true
    }
    return head.column < column
  }
}
