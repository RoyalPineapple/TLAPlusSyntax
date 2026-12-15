//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
// The search for the algorithm is pcal's trans.java at tlaplus 5e4bb0c (MIT
// License, LICENSES/TLAPlus.txt).
//
//===----------------------------------------------------------------------===//

#if compiler(>=6)
@_spi(RawSyntax) public import TLAPlusSyntax
#else
@_spi(RawSyntax) import TLAPlusSyntax
#endif

extension Parser {
  /// The UTF-8 offset of the PlusCal algorithm in a `.tla` file, found the way
  /// pcal's `trans` finds it: the first line that contains `--algorithm`, or
  /// else `--fair`, and on that line the first such string. `nil` if there is
  /// none.
  public static func algorithmOffset(in source: String) -> Int? {
    var lineStart = source.utf8.startIndex
    while lineStart < source.utf8.endIndex {
      let lineEnd = source.utf8[lineStart...].firstIndex(where: { $0 == UInt8(ascii: "\n") }) ?? source.utf8.endIndex
      let line = source.utf8[lineStart..<lineEnd]
      for marker in ["--algorithm", "--fair"] {
        let needle = Array(marker.utf8)
        var start = line.startIndex
        while let candidate = line[start...].firstIndex(of: needle[0]) {
          if line[candidate...].starts(with: needle) {
            return source.utf8.distance(from: source.utf8.startIndex, to: candidate)
          }
          start = line.index(after: candidate)
        }
      }
      lineStart = lineEnd < source.utf8.endIndex ? source.utf8.index(after: lineEnd) : lineEnd
    }
    return nil
  }

  /// pcal's `trans` checks on where the algorithm sits in a `.tla` file,
  /// made before it parses the algorithm. Returns pcal's message, or `nil`
  /// when the file passes them:
  ///
  /// - the file has `--algorithm` or `--fair` (see ``algorithmOffset(in:)``);
  /// - a `BEGIN TRANSLATION` line is followed by an `END TRANSLATION` line;
  /// - without a `BEGIN TRANSLATION` line, the comment that holds the
  ///   algorithm ends (pcal inserts the translation after it).
  public static func algorithmPlacementError(in source: String) -> String? {
    let lines = source.split(separator: "\n", omittingEmptySubsequences: false).map { Array($0.unicodeScalars) }
    guard let offset = algorithmOffset(in: source) else {
      return "Beginning of algorithm string --algorithm not found."
    }
    if let begin = findTokenPair(lines, from: 0, "BEGIN", "TRANSLATION") {
      if findTokenPair(lines, from: begin + 1, "END", "TRANSLATION") == nil {
        return "No line containing `END TRANSLATION"
      }
      return nil
    }
    // The line and column just after `--algorithm` or `--fair`.
    let prefix = Array(source.utf8.prefix(offset))
    var line = prefix.filter { $0 == UInt8(ascii: "\n") }.count
    let lineStart = prefix.lastIndex(of: UInt8(ascii: "\n")).map { $0 + 1 } ?? 0
    var column = String(decoding: prefix[lineStart...], as: UTF8.self).unicodeScalars.count
    column += lines[line][column...].starts(with: "--algorithm".unicodeScalars) ? 11 : 6
    var depth = 1
    while line < lines.count {
      let text = lines[line]
      while column < text.count - 1 {
        if text[column] == "(" && text[column + 1] == "*" {
          depth += 1
          column += 2
        } else if text[column] == "*" && text[column + 1] == ")" {
          depth -= 1
          column += 2
          if depth == 0 {
            return nil
          }
        } else {
          column += 1
        }
      }
      line += 1
      column = 0
    }
    return "Algorithm not in properly terminated comment"
  }

  /// pcal's `findTokenPair`: the first line at or after `from` with `first`,
  /// one or more spaces, and `second` (at its first occurrence in the line).
  private static func findTokenPair(
    _ lines: [[Unicode.Scalar]],
    from: Int,
    _ first: String,
    _ second: String
  ) -> Int? {
    func index(of word: String, in line: [Unicode.Scalar]) -> Int? {
      let target = Array(word.unicodeScalars)
      guard line.count >= target.count else { return nil }
      return (0...(line.count - target.count)).first { Array(line[$0..<$0 + target.count]) == target }
    }
    for number in from..<max(from, lines.count) {
      let line = lines[number]
      guard let column = index(of: first, in: line) else { continue }
      var next = column + first.unicodeScalars.count
      while next < line.count && line[next] == " " {
        next += 1
      }
      if next < line.count && index(of: second, in: line) == next {
        return number
      }
    }
    return nil
  }

  /// Parse a PlusCal algorithm that starts at the beginning of `source` with
  /// `--algorithm` or `--fair`.
  ///
  /// Like pcal, the parser stops at the algorithm's `end algorithm` or closing
  /// `}`: the returned node covers the algorithm and the trailing trivia of its
  /// last token, and the text after it (usually the rest of the comment that
  /// holds the algorithm) is not part of the tree.
  public static func parseAlgorithm(source: String) -> AlgorithmSyntax {
    var parser = Parser(source)
    let raw = RawSyntax(parser.parseAlgorithm())
    return withExtendedLifetime(parser) {
      Syntax(raw: raw, rawNodeArena: raw.arena).cast(AlgorithmSyntax.self)
    }
  }
}
