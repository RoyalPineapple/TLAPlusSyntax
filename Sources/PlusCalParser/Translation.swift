/// The official translator encloses its output in standalone line comments.
/// The enclosing ranges come from TLA+ lexing, so marker-shaped lines inside a
/// block comment are ignored. Checksums remain unverified.
func translationRange(
  in source: [UInt8], after algorithmEnd: Int, excluding blockComments: [Range<Int>]
) -> Range<Int>? {
  let begin = Array("BEGIN TRANSLATION".utf8)
  let end = Array("END TRANSLATION".utf8)

  func isNewline(_ byte: UInt8) -> Bool { byte == 10 || byte == 13 }
  func isSpace(_ byte: UInt8) -> Bool { byte == 32 || byte == 9 }
  func hasMarker(_ marker: [UInt8], in line: ArraySlice<UInt8>) -> Bool {
    guard line.starts(with: [92, 42]) else { return false }
    let rest = line.dropFirst(2).drop(while: { $0 == 42 })
    guard let first = rest.first, isSpace(first) else { return false }
    let words = rest.drop(while: isSpace)
    return words.starts(with: marker) && (words.dropFirst(marker.count).first.map(isSpace) ?? true)
  }

  // The text immediately after the physical closer can still be on its line.
  guard var lineStart = source[algorithmEnd...].firstIndex(where: isNewline) else { return nil }
  var nextBlock = blockComments.firstIndex { $0.upperBound > algorithmEnd } ?? blockComments.endIndex
  var translationStart: Int?

  while lineStart < source.count {
    let lineEnd = source[lineStart...].firstIndex(where: isNewline) ?? source.count
    var nextLine = lineEnd
    if nextLine < source.count {
      nextLine += 1
      if source[lineEnd] == 13, nextLine < source.count, source[nextLine] == 10 {
        nextLine += 1
      }
    }

    let line = source[lineStart..<lineEnd].drop(while: isSpace)
    while nextBlock < blockComments.endIndex, blockComments[nextBlock].upperBound <= line.startIndex {
      nextBlock += 1
    }
    if nextBlock == blockComments.endIndex || !blockComments[nextBlock].contains(line.startIndex) {
      if hasMarker(begin, in: line) {
        guard translationStart == nil else { return nil }
        translationStart = lineStart
      } else if hasMarker(end, in: line), let start = translationStart {
        return start..<nextLine
      }
    }
    lineStart = nextLine
  }
  return nil
}
