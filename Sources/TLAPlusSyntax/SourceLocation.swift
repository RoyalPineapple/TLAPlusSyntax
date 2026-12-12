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

// TLAPlusSyntax adaptation: physical byte locations only. TLA+ has no Swift source directives.
public struct SourceLocation: Hashable, Sendable {

  /// The line in the file where this location resides. 1-based.
  ///
  /// - SeeAlso: ``SourceLocation/presumedLine``
  public var line: Int

  /// The UTF-8 byte offset from the beginning of the line where this location
  /// resides. 1-based.
  public let column: Int

  /// The UTF-8 byte offset into the file where this location resides.
  public let offset: Int

  /// The file in which this location resides.
  ///
  /// - SeeAlso: ``SourceLocation/presumedFile``
  public let file: String

  /// The line of this location when respecting `#sourceLocation` directives.
  ///
  /// If the location hasn’t been adjusted using `#sourceLocation` directives,
  /// this is the same as `line`.
  public let presumedLine: Int

  /// The file in which the location resides when respecting `#sourceLocation`
  /// directives.
  ///
  /// If the location has been adjusted using `#sourceLocation` directives, this
  /// is the file mentioned in the last `#sourceLocation` directive before this
  /// location, otherwise this is the same as `file`.
  public let presumedFile: String

  /// Create a new source location at the specified `line` and `column` in `file`.
  ///
  /// - Parameters:
  ///   - line: 1-based, i.e. the first line in the file has line number 1
  ///   - column: The UTF-8 byte offset of the location with its line, i.e. the
  ///             number of bytes all characters in the line before the location
  ///             occupy when encoded as UTF-8. 1-based, i.e. the leftmost
  ///             column in the file has column 1.
  ///   - offset: The UTF-8 offset of the location within the entire file, i.e.
  ///             the number of bytes all source code before the location
  ///             occupies when encoded as UTF-8. 0-based, i.e. the first
  ///             location in the source file has `offset` 0.
  ///   - file: A string describing the name of the file in which this location
  ///           is contained.
  ///   - presumedLine: If the location has been adjusted using `#sourceLocation`
  ///                   directives, the adjusted line. If `nil`, this defaults to
  ///                   `line`.
  ///   - presumedFile: If the location has been adjusted using `#sourceLocation`
  ///                   directives, the adjusted file. If `nil`, this defaults to
  ///                   `file`.
  public init(
    line: Int,
    column: Int,
    offset: Int,
    file: String,
    presumedLine: Int? = nil,
    presumedFile: String? = nil
  ) {
    self.line = line
    self.offset = offset
    self.column = column
    self.file = file
    self.presumedLine = presumedLine ?? line
    self.presumedFile = presumedFile ?? file
  }
}

private struct SortedArray<Element>: RandomAccessCollection {
  typealias Storage = [Element]
  let storage: Storage

  /// Initialize with the pre-sorted array.
  ///
  /// It is the caller's responsibility to pre-sort the array. Otherwise, the
  /// behavior is undefined.
  init(sortedArray: [Element]) {
    self.storage = sortedArray
  }

  /// Find the first index where the element is ordered after `value`.
  func upperBoundIndex<Value>(_ val: Value, by areIncreasingOrder: (Value, Element) -> Bool) -> Storage.Index {
    var start = storage.startIndex
    var end = storage.endIndex
    while end > start {
      let idx = (end - start) / 2 + start
      if areIncreasingOrder(val, storage[idx]) {
        end = idx
      } else {
        start = idx + 1
      }
    }
    return start
  }

  /// Equivalent to `upperBoundIndex(val, by: <)`.
  func upperBoundIndex(_ val: Element) -> Storage.Index where Element: Comparable {
    self.upperBoundIndex(val, by: <)
  }

  var startIndex: Int { storage.startIndex }
  var endIndex: Int { storage.endIndex }
  subscript(index: Storage.Index) -> Element {
    storage[index]
  }
  func makeIterator() -> Storage.Iterator {
    storage.makeIterator()
  }
  func withContiguousStorageIfAvailable<R>(_ body: (UnsafeBufferPointer<Element>) throws -> R) rethrows -> R? {
    try storage.withUnsafeBufferPointer(body)
  }
}

extension SortedArray: Sendable where Element: Sendable {}

public final class SourceLineTable: Sendable {
  private let lineEnds: SortedArray<AbsolutePosition>
  public let endOfFile: AbsolutePosition
  public var lineCount: Int { lineEnds.count + 1 }

  public init(tree: some SyntaxProtocol) {
    let bytes = tree.root.syntaxTextBytes
    var ends: [AbsolutePosition] = []
    for (index, byte) in bytes.enumerated() {
      if byte == 10 || (byte == 13 && bytes.dropFirst(index + 1).first != 10) {
        ends.append(AbsolutePosition(utf8Offset: index + 1))
      }
    }
    lineEnds = SortedArray(sortedArray: ends)
    endOfFile = AbsolutePosition(utf8Offset: bytes.count)
  }
  public func isValid(position: AbsolutePosition) -> Bool {
    return .startOfFile <= position && position <= endOfFile
  }

  /// The line number at the given position.
  ///
  /// `position` must be `0 ... endOfFile`
  public func physicalLine(for position: AbsolutePosition) -> Int {
    precondition(isValid(position: position))
    let lineIdx = lineEnds.upperBoundIndex(position)
    return lineIdx + 1
  }

  /// The physical line number and column number at the given position.
  ///
  /// `position` must be `0 ... endOfFile`
  public func physicalLineAndColumn(for position: AbsolutePosition) -> (line: Int, column: Int) {
    precondition(isValid(position: position))
    let lineIdx = lineEnds.upperBoundIndex(position)
    let columnOffset: Int
    if lineIdx == 0 {
      columnOffset = position.utf8Offset
    } else {
      columnOffset = position.utf8Offset - lineEnds[lineIdx - 1].utf8Offset
    }
    return (lineIdx + 1, columnOffset + 1)
  }
  public func range(forLine line: Int) -> (start: AbsolutePosition, end: AbsolutePosition) {
    precondition(1 <= line && line <= self.lineCount)
    let start = line != 1 ? lineEnds[line - 2] : .startOfFile
    let end = line != self.lineCount ? lineEnds[line - 1] : self.endOfFile
    return (start, end)
  }
}

public final class SourceLocationConverter: Sendable {
  public let fileName: String
  private let lineTable: SourceLineTable
  private var endOfFile: AbsolutePosition { lineTable.endOfFile }

  public init(fileName: String, tree: some SyntaxProtocol) {
    self.fileName = fileName
    lineTable = SourceLineTable(tree: tree)
  }
  /// Convert a ``AbsolutePosition`` to a ``SourceLocation``.
  ///
  /// If the position is exceeding the file length then the ``SourceLocation``
  /// for the end of file is returned. If position is negative the location for
  /// start of file is returned.
  public func location(for position: AbsolutePosition) -> SourceLocation {
    // Clamp the given position to the source range if needed.
    let pos = max(.startOfFile, min(position, self.endOfFile))
    let lineCol = lineTable.physicalLineAndColumn(for: pos)

    return SourceLocation(
      line: lineCol.line,
      column: lineCol.column,
      offset: pos.utf8Offset,
      file: self.fileName
    )
  }

  /// Convert a physical line/column to a ``AbsolutePosition``. If the
  /// line/column exceeds the boundaries of the file or the line, the position
  /// returned is one adjusted to the closest boundary (beginning/end of file or line).
  ///
  /// - Parameters:
  ///   - line: A 1-based line number.
  ///   - column: A 1-based, UTF8 offset from the start of line.
  public func position(ofLine line: Int, column: Int) -> AbsolutePosition {
    guard line >= 1 else {
      return .startOfFile
    }
    guard line <= lineTable.lineCount else {
      return self.endOfFile
    }
    let lineRange = lineTable.range(forLine: line)
    let lineLength = lineRange.end.utf8Offset - lineRange.start.utf8Offset

    // The last line is not terminated with a newline, clamp to the end of the line.
    // Otherwise the last column is the position of the newline character.
    let maxColumn = line == lineTable.lineCount ? lineLength + 1 : lineLength
    let column = max(1, min(column, maxColumn))

    return lineRange.start.advanced(by: column - 1)
  }

  /// Returns false if the `position` is out-of-bounds for the file.
  public func isValid(position pos: AbsolutePosition) -> Bool {
    return lineTable.isValid(position: pos)
  }

  /// Returns false if the `line`/`column` pair is out-of-bounds for the file or
  /// that specific line.
  public func isValid(line: Int, column: Int) -> Bool {
    guard 1 <= line, line <= lineTable.lineCount, 1 <= column else {
      return false
    }

    let lineRange = lineTable.range(forLine: line)
    let lineLength = lineRange.end.utf8Offset - lineRange.start.utf8Offset

    // The last line is not terminated with a newline, so the end position is valid.
    // Otherwise the end position is the start position of the next line.
    let maxColumn = line == lineTable.lineCount ? lineLength + 1 : lineLength
    return column <= maxColumn
  }
}
