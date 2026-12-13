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

// The collection initializer follows SwiftSyntax's SequenceExprSyntax at
// 51d9b4a7. TLA+ joins each expression to an aligned bullet token.

extension JunctionListExprSyntax {
  public enum Junction: Sendable {
    case and, or

    fileprivate var `operator`: ExprSyntax.Operator {
      switch self {
      case .and: .and
      case .or: .or
      }
    }
  }

  /// Construct a conjunction or disjunction with one or more aligned bullets.
  public init(junction: Junction, elements: [ExprSyntax]) throws {
    try self.init(junction: junction, elements: elements, indentation: 2)
  }

  /// Obeys the requested bullet column and indents nested lists farther as needed.
  public init(junction: Junction, elements: [ExprSyntax], indentation: Int) throws {
    guard !elements.isEmpty else { throw SyntaxError.emptyList }
    guard indentation >= 0, indentation <= Int.max - 9 else { throw SyntaxError.invalidIndentation }
    let op = junction.operator
    let leadingTrivia = [UInt8(10)] + [UInt8](repeating: 32, count: indentation)
    var fields: [RawSyntax] = []
    fields.reserveCapacity(elements.count * 2)
    for element in elements {
      fields.append(.leaf(op.rawValue).withLeadingTrivia(leadingTrivia))
      fields.append(try Self.placingElement(element, below: indentation))
    }
    self.expression = ExprSyntax(node: RawSyntax(.expression(.junctionList(op)), fields))
    self.junction = op
  }

  package static func placingElement(_ element: some SyntaxProtocol, below indentation: Int) throws -> RawSyntax {
    let tokens = element.tokens()
    guard let first = tokens.first else { throw SyntaxError.expectedExpression }
    let multiline = tokens.contains { $0.leadingTrivia.contains(where: isLineBreak) }
    let isJunction = if case .expression(.junctionList) = element.kind { true } else { false }
    guard isJunction || multiline else { return element._syntaxNode.raw.prefixed(" ") }

    return aligning(element._syntaxNode.raw, tokens: tokens, first: first,
      originalColumn: sourceColumn(of: first), below: indentation)
  }

  /// Move a multi-item inline junction onto its own aligned line.
  /// A supplied prefix can place it there without an added line break.
  static func placingInlineJunction(_ element: ExprSyntax, after prefix: [UInt8]) -> RawSyntax? {
    guard case .junctionList = element.expressionKind, element.node.children.count > 2,
      !element.node.leadingTrivia.contains(where: isLineBreak)
    else { return nil }
    let tokens = element.tokens()
    guard let first = tokens.first else { return nil }
    let originalColumn = sourceColumn(of: first)
    let combined = prefix + first.leadingTrivia
    if combined.contains(where: isLineBreak), column(after: combined) == originalColumn {
      return element.node.withLeadingTrivia(combined)
    }

    let placed = aligning(element.node, tokens: tokens, first: first, originalColumn: originalColumn, below: -2)
    return placed.withLeadingTrivia(prefix + placed.leadingTrivia)
  }

  private static func sourceColumn(of token: TokenSyntax) -> Int {
    if token.leadingTrivia.contains(where: isLineBreak) { return column(after: token.leadingTrivia) }
    let root = token.root
    let start = token.positionAfterSkippingLeadingTrivia.utf8Offset - root.position.utf8Offset
    return column(after: root.syntaxTextBytes.prefix(start))
  }

  private static func aligning(
    _ raw: RawSyntax, tokens: [TokenSyntax], first: TokenSyntax, originalColumn: Int, below indentation: Int
  ) -> RawSyntax {
    let firstStartsLine = first.leadingTrivia.contains(where: isLineBreak)
    let smallestColumn = tokens.dropFirst().reduce(originalColumn) { smallest, token in
      guard token.leadingTrivia.contains(where: isLineBreak) else { return smallest }
      return min(smallest, column(after: token.leadingTrivia))
    }
    var shift = max(0, indentation + 2 - smallestColumn)
    if tokens.contains(where: { $0.leadingTrivia.contains(9) || $0.spelling.contains(9) }) {
      // A whole tab stop keeps tabs between tokens from changing relative column distances.
      shift = ((shift + 7) / 8) * 8
    }
    let padding = [UInt8](repeating: 32, count: shift)
    if firstStartsLine, padding.isEmpty { return raw }
    let firstTrivia = if firstStartsLine {
      first.leadingTrivia + padding
    } else {
      [10] + first.leadingTrivia + [UInt8](repeating: 32, count: originalColumn - column(after: first.leadingTrivia) + shift)
    }
    return shiftingLines(in: raw, padding: padding, firstTrivia: firstTrivia)
  }

  fileprivate static func isLineBreak(_ byte: UInt8) -> Bool { byte == 10 || byte == 13 }

  /// Verify that moving a subtree has left each list's bullets aligned.
  static func hasAlignedBullets(in root: Syntax) -> Bool {
    var column = 0
    var junctionColumns: [SyntaxIdentifier: Int] = [:]
    for token in root.tokens() {
      column = Self.column(after: token.leadingTrivia, startingAt: column)
      if let parent = token.parent, case .expression(.junctionList) = parent.kind,
        token._syntaxNode.layoutIndexInParent % 2 == 0,
        let previous = junctionColumns.updateValue(column, forKey: parent.id), previous != column
      {
        return false
      }
      column = Self.column(after: token.spelling, startingAt: column)
    }
    return true
  }

  fileprivate static func column(after bytes: some BidirectionalCollection<UInt8>, startingAt start: Int = 0) -> Int {
    let lastBreak = bytes.lastIndex(where: isLineBreak)
    let line = lastBreak.map { bytes[bytes.index(after: $0)...] } ?? bytes[...]
    return line.reduce(into: lastBreak == nil ? start : 0) { column, byte in
      if byte == 9 {
        column += 8 - column % 8
      } else if !(0x80...0xBF).contains(byte) {
        column += 1
      }
    }
  }

  /// Shift token columns while retaining comment bytes and reusing unchanged layouts.
  fileprivate static func shiftingLines(in root: RawSyntax, padding: [UInt8], firstTrivia: [UInt8]) -> RawSyntax {
    var pending = [(node: root, visited: false)]
    var results: [(node: RawSyntax, changed: Bool)] = []
    var hasFirstToken = false
    while let (original, visited) = pending.popLast() {
      if let token = original.token {
        guard token.presence == .present else {
          results.append((original, false))
          continue
        }
        let trivia: [UInt8]
        if !hasFirstToken {
          trivia = firstTrivia
          hasFirstToken = true
        } else {
          trivia = original.leadingTrivia.contains(where: isLineBreak) ? original.leadingTrivia + padding : original.leadingTrivia
        }
        results.append((original.withLeadingTrivia(trivia), trivia != original.leadingTrivia))
      } else if visited {
        var rebuilt = original
        var children = original.children
        var changed = false
        for index in children.indices.reversed() {
          let result = results.removeLast()
          children[index] = result.node
          changed = changed || result.changed
        }
        if changed { rebuilt.children = children }
        results.append((rebuilt, changed))
      } else {
        pending.append((original, true))
        pending.append(contentsOf: original.children.reversed().map { ($0, false) })
      }
    }
    return results[0].node
  }
}

extension RawSyntax {
  /// Carry a multiline operand into a junction item as a block so that none of
  /// its delimiters or nested bullets outdent past the enclosing bullet.
  package func withExpressionTrivia(_ original: [UInt8], below parent: Syntax? = nil) -> RawSyntax {
    guard case .expression(let expressionKind) = kind else { return withLeadingTrivia(original) }
    if children.count == 1, children[0].token != nil, !leadingTrivia.contains(where: JunctionListExprSyntax.isLineBreak) {
      return withLeadingTrivia(original)
    }
    var enclosingColumn: Int?
    var ancestor = parent
    while let node = ancestor {
      if case .expression(.junctionList) = node.kind {
        let leadingTrivia = node.raw.leadingTrivia
        if leadingTrivia.contains(where: JunctionListExprSyntax.isLineBreak) {
          enclosingColumn = JunctionListExprSyntax.column(after: leadingTrivia)
        } else if let bullet = node.children(viewMode: .all).first {
          let start = bullet.positionAfterSkippingLeadingTrivia.utf8Offset - node.root.position.utf8Offset
          enclosingColumn = JunctionListExprSyntax.column(after: node.root.syntaxTextBytes.prefix(start))
        }
        break
      }
      ancestor = node.parent
    }
    if enclosingColumn == nil, case .junctionList = expressionKind {
      // A junction at the root may start at column zero.
      enclosingColumn = -2
    }
    guard let enclosingColumn,
      let layout = try? JunctionListExprSyntax.placingElement(ExprSyntax(node: self), below: enclosingColumn),
      layout.leadingTrivia.contains(where: JunctionListExprSyntax.isLineBreak)
    else { return withLeadingTrivia(original) }

    let column = JunctionListExprSyntax.column(after: layout.leadingTrivia)
    let prefix = original.dropLast(original.reversed().prefix { $0 == 32 || $0 == 9 }.count)
    let lineBreak: [UInt8]
    if let last = prefix.last, JunctionListExprSyntax.isLineBreak(last) {
      lineBreak = []
    } else {
      let context = layout.leadingTrivia
      let last = context.lastIndex(where: JunctionListExprSyntax.isLineBreak)!
      let start = context[last] == 10 && last > 0 && context[last - 1] == 13 ? last - 1 : last
      lineBreak = Array(context[start...last])
    }
    let spaces = [UInt8](repeating: 32, count: column)
    return layout.withLeadingTrivia(Array(prefix) + lineBreak + spaces)
  }
}
