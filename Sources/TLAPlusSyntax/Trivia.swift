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

// Adapted from SwiftSyntax Trivia.swift and generated/TriviaPieces.swift
// at 51d9b4a7. TLA+ comments nest, and trivia can contain malformed UTF-8.

/// Comments include their delimiters. A line comment excludes its newline.
public enum TriviaPiece: Equatable, Sendable {
  case spaces(Int)
  case tabs(Int)
  case newlines(Int)
  case carriageReturns(Int)
  case carriageReturnLineFeeds(Int)
  case lineComment(String)
  case blockComment(String)
  case unexpectedBytes([UInt8])

  fileprivate func append(to bytes: inout [UInt8]) {
    switch self {
    case .spaces(let n): bytes.append(contentsOf: repeatElement(32, count: max(n, 0)))
    case .tabs(let n): bytes.append(contentsOf: repeatElement(9, count: max(n, 0)))
    case .newlines(let n): bytes.append(contentsOf: repeatElement(10, count: max(n, 0)))
    case .carriageReturns(let n): bytes.append(contentsOf: repeatElement(13, count: max(n, 0)))
    case .carriageReturnLineFeeds(let n):
      for _ in 0..<max(n, 0) { bytes += [13, 10] }
    case .lineComment(let comment), .blockComment(let comment): bytes.append(contentsOf: comment.utf8)
    case .unexpectedBytes(let raw): bytes.append(contentsOf: raw)
    }
  }
}

/// Ordered whitespace and comments, including any unrecognized source bytes.
public struct Trivia: Sendable {
  /// The pieces this trivia consists of. Each ``TriviaPiece`` can represent
  /// multiple characters, such as an entire comment or 4 spaces.
  public let pieces: [TriviaPiece]

  /// Creates Trivia with the provided underlying pieces.
  public init(pieces: some Sequence<TriviaPiece>) {
    self.pieces = Array(pieces)
  }

  /// Whether the Trivia contains no pieces.
  public var isEmpty: Bool {
    pieces.isEmpty
  }

  public var syntaxTextBytes: [UInt8] {
    pieces.reduce(into: []) { bytes, piece in piece.append(to: &bytes) }
  }

  public var sourceLength: SourceLength { SourceLength(utf8Length: syntaxTextBytes.count) }

  /// Creates a new ``Trivia`` by appending the provided ``TriviaPiece`` to the end.
  public func appending(_ piece: TriviaPiece) -> Trivia {
    var copy = pieces
    copy.append(piece)
    return Trivia(pieces: copy)
  }

  /// Creates a new ``Trivia`` by appending the given trivia to the end.
  public func appending(_ trivia: Trivia) -> Trivia {
    var copy = pieces
    copy.append(contentsOf: trivia.pieces)
    return Trivia(pieces: copy)
  }

  /// Concatenates two collections of ``Trivia`` into one collection.
  public static func + (lhs: Trivia, rhs: Trivia) -> Trivia {
    return lhs.appending(rhs)
  }

  /// Concatenates two collections of ``Trivia`` into the left-hand side.
  public static func += (lhs: inout Trivia, rhs: Trivia) {
    lhs = lhs.appending(rhs)
  }
}

extension Trivia: Equatable {}

extension Trivia: Collection {
  /// The index of the first ``TriviaPiece`` within this trivia.
  public var startIndex: Int {
    return pieces.startIndex
  }

  /// The index one after the last ``TriviaPiece`` within this trivia.
  public var endIndex: Int {
    return pieces.endIndex
  }

  /// The index of the trivia piece after the piece at `index`.
  public func index(after index: Int) -> Int {
    return pieces.index(after: index)
  }

  /// The ``TriviaPiece`` at `index`.
  public subscript(_ index: Int) -> TriviaPiece {
    return pieces[index]
  }
}

extension Trivia: ExpressibleByArrayLiteral {
  /// Creates Trivia from the provided pieces.
  public init(arrayLiteral elements: TriviaPiece...) {
    self.pieces = elements
  }
}

extension Trivia: CustomStringConvertible {
  public var description: String { String(decoding: syntaxTextBytes, as: UTF8.self) }
}

extension Trivia {
  public static var space: Self { .spaces(1) }
  public static var tab: Self { .tabs(1) }
  public static var newline: Self { .newlines(1) }
  public static var carriageReturnLineFeed: Self { .carriageReturnLineFeeds(1) }
  public static func spaces(_ count: Int) -> Self { [.spaces(count)] }
  public static func tabs(_ count: Int) -> Self { [.tabs(count)] }
  public static func newlines(_ count: Int) -> Self { [.newlines(count)] }
  public static func carriageReturns(_ count: Int) -> Self { [.carriageReturns(count)] }
  public static func carriageReturnLineFeeds(_ count: Int) -> Self { [.carriageReturnLineFeeds(count)] }
  public static func lineComment(_ text: String) -> Self { [.lineComment(text)] }
  public static func blockComment(_ text: String) -> Self { [.blockComment(text)] }

  /// Decompose the bytes of a token's leading trivia without invoking the parser.
  public init(bytes: [UInt8]) {
    var pieces: [TriviaPiece] = []
    var i = 0
    func pair(_ first: UInt8, _ second: UInt8) -> Bool {
      i + 1 < bytes.count && bytes[i] == first && bytes[i + 1] == second
    }
    while i < bytes.count {
      let start = i
      if i == 0, bytes.starts(with: [0xEF, 0xBB, 0xBF]) {
        pieces.append(.unexpectedBytes(Array(bytes.prefix(3))))
        i += 3
      } else if pair(13, 10) {
        repeat { i += 2 } while pair(13, 10)
        pieces.append(.carriageReturnLineFeeds((i - start) / 2))
      } else if pair(92, 42) || pair(40, 42) {
        let line = bytes[i] == 92
        i += 2
        var closed = line
        if line {
          while i < bytes.count, bytes[i] != 10, bytes[i] != 13 { i += 1 }
        } else {
          var depth = 1
          while i < bytes.count && depth > 0 {
            if pair(40, 42) {
              i += 2
              depth += 1
            } else if pair(42, 41) {
              i += 2
              depth -= 1
            } else {
              i += 1
            }
          }
          closed = depth == 0
        }
        let raw = bytes[start..<i]
        let text = String(decoding: raw, as: UTF8.self)
        if closed, text.utf8.elementsEqual(raw) {
          pieces.append(line ? .lineComment(text) : .blockComment(text))
        } else {
          pieces.append(.unexpectedBytes(Array(raw)))
        }
      } else {
        let byte = bytes[i]
        repeat { i += 1 } while i < bytes.count && bytes[i] == byte && !pair(13, 10) && !pair(92, 42) && !pair(40, 42)
        switch byte {
        case 32: pieces.append(.spaces(i - start))
        case 9: pieces.append(.tabs(i - start))
        case 10: pieces.append(.newlines(i - start))
        case 13: pieces.append(.carriageReturns(i - start))
        default: pieces.append(.unexpectedBytes(Array(bytes[start..<i])))
        }
      }
    }
    self.init(pieces: pieces)
  }
}

extension TokenSyntax {
  /// The structured form of the existing byte-oriented leadingTrivia property.
  public var leadingTriviaPieces: Trivia { Trivia(bytes: leadingTrivia) }

  public func withLeadingTrivia(_ trivia: Trivia) -> Self {
    Self(Syntax(root: _syntaxNode.raw.withLeadingTrivia(trivia.syntaxTextBytes)))!
  }
}
