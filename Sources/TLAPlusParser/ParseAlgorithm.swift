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
  /// The UTF-8 offset of the PlusCal algorithm in a `.tla` file, or `nil`
  /// if absent. After excluding an existing translation, pcal's `trans`
  /// uses the first line with either marker, preferring `--algorithm`
  /// over `--fair` on that line.
  public static func algorithmOffset(in source: String) -> Int? {
    algorithmPlacement(in: source).offset
  }

  /// pcal's `trans` checks on where the algorithm sits in a `.tla` file,
  /// made before it parses the algorithm. Returns pcal's message, or `nil`
  /// when the file passes them:
  ///
  /// - a `BEGIN TRANSLATION` line is followed by an `END TRANSLATION` line;
  /// - the file has `--algorithm` or `--fair` (see ``algorithmOffset(in:)``);
  /// - without a `BEGIN TRANSLATION` line, the comment that holds the
  ///   algorithm ends with only whitespace or a line comment after it.
  public static func algorithmPlacementError(in source: String) -> String? {
    algorithmPlacement(in: source).error
  }

  private static func algorithmPlacement(in source: String) -> (offset: Int?, error: String?) {
    // Files.readAllLines recognizes CR, LF and CRLF. Empty lines cannot
    // contain markers or delimiters. The slices keep original byte offsets
    // even when we remove the previous translation as trans.java does.
    var lines = Array(source.utf8).split { $0 == UInt8(ascii: "\r") || $0 == UInt8(ascii: "\n") }
    let begin = findTokenPair(lines, from: 0, "BEGIN", "TRANSLATION")
    var error: String?
    if let begin {
      if let end = findTokenPair(lines, from: begin + 1, "END", "TRANSLATION") {
        lines.removeSubrange((begin + 1)..<end)
      } else {
        error = "No line containing `END TRANSLATION"
      }
    }

    for (number, line) in lines.enumerated() {
      for marker in ["--algorithm", "--fair"] {
        guard let offset = index(of: marker, in: line) else { continue }
        if begin == nil {
          error = checkCommentEnd(lines[number...], after: offset + marker.utf8.count)
        }
        return (offset, error)
      }
    }
    return (nil, error ?? "Beginning of algorithm string --algorithm not found.")
  }

  /// Without a previous translation, pcal inserts one after the algorithm comment.
  private static func checkCommentEnd(_ lines: ArraySlice<ArraySlice<UInt8>>, after markerEnd: Int) -> String? {
    var depth = 1
    for number in lines.indices {
      let line = lines[number]
      var column = number == lines.startIndex ? markerEnd : line.startIndex
      while column < line.endIndex - 1 {
        if line[column] == UInt8(ascii: "(") && line[column + 1] == UInt8(ascii: "*") {
          depth += 1
          column += 2
        } else if line[column] == UInt8(ascii: "*") && line[column + 1] == UInt8(ascii: ")") {
          depth -= 1
          column += 2
          if depth == 0 {
            let rest = line[column...].drop(while: { $0 <= UInt8(ascii: " ") })
            if !rest.isEmpty && !rest.starts(with: "\\*".utf8) {
              return "Text on same line following `*)' that ends the \n   comment containing the algorithm."
            }
            return nil
          }
        } else {
          column += 1
        }
      }
    }
    return "Algorithm not in properly terminated comment"
  }

  private static func index(of word: String, in line: ArraySlice<UInt8>) -> Int? {
    let target = word.utf8
    guard let first = target.first else { return nil }
    var start = line.startIndex
    while let candidate = line[start...].firstIndex(of: first) {
      if line[candidate...].starts(with: target) {
        return candidate
      }
      start = candidate + 1
    }
    return nil
  }

  /// pcal's `findTokenPair` compares the first occurrence of each word.
  /// Its input has passed through `removeTabs`, so a tab counts as spaces.
  private static func findTokenPair(
    _ lines: [ArraySlice<UInt8>],
    from: Int,
    _ first: String,
    _ second: String
  ) -> Int? {
    for number in from..<lines.count {
      let line = lines[number]
      guard let column = index(of: first, in: line) else { continue }
      var next = column + first.utf8.count
      while next < line.endIndex && (line[next] == UInt8(ascii: " ") || line[next] == UInt8(ascii: "\t")) {
        next += 1
      }
      if next < line.endIndex && index(of: second, in: line) == next {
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
