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
        if let found = line.firstRange(of: marker.utf8) {
          return source.utf8.distance(from: source.utf8.startIndex, to: found.lowerBound)
        }
      }
      lineStart = lineEnd < source.utf8.endIndex ? source.utf8.index(after: lineEnd) : lineEnd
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
