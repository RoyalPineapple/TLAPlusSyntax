//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
// Adapted for TLAPlusSyntax from pcal trans.java, ParseAlgorithm.java and
// PcalParams.java at tlaplus 5e4bb0c (MIT License, LICENSES/TLAPlus.txt).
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

  /// Find and parse the algorithm in a complete module, honoring its
  /// `PlusCal options` declaration. Returns nil if there is no marker.
  /// The resulting tree starts at ``algorithmOffset(in:)``, so its positions
  /// are relative to the algorithm. Use ``algorithmPlacementError(in:)``
  /// separately to check the surrounding comment and translation markers.
  public static func parseAlgorithm(in module: String) -> AlgorithmSyntax? {
    guard let offset = algorithmOffset(in: module) else { return nil }
    let source = String(decoding: module.utf8.dropFirst(offset), as: UTF8.self)
    return parseAlgorithm(source: source, version15: plusCalOptions(in: module).version15)
  }

  /// trans.java searches the whole file for the first PlusCal options
  /// statement, including text outside the module and after the algorithm.
  /// Keep only options affecting parsing and label diagnostics.
  package static func plusCalOptions(in module: String) -> (version15: Bool, addsLabels: Bool) {
    var result = (version15: false, addsLabels: false)
    var input = module.unicodeScalars[...]
    func isSpace(_ scalar: Unicode.Scalar) -> Bool {
      scalar == " " || scalar == "\t" || scalar == "\r" || scalar == "\n"
    }
    func skipSpaces() {
      input = input.drop(while: isSpace)
    }

    // ParseAlgorithm.FindToken, NextNonIdChar and ProcessOptions.
    while !input.isEmpty {
      skipSpaces()
      let word = input.prefix { !isSpace($0) }
      input = input[word.endIndex...]
      guard word.elementsEqual("PlusCal".unicodeScalars) else { continue }
      skipSpaces()
      guard input.starts(with: "options".unicodeScalars) else { continue }
      input = input.dropFirst(7)
      if let next = input.first, next.properties.isAlphabetic || next.properties.numericType != nil || next == "_" {
        continue
      }
      skipSpaces()
      guard input.first == "(", let end = input.firstIndex(of: ")") else { return result }
      let args = input.dropFirst()[..<end].split { isSpace($0) || $0 == "," }
      var arguments = args.makeIterator()
      while let argument = arguments.next() {
        switch String(argument) {
        case "version", "-version":
          guard let value = arguments.next(), let version = plusCalVersion(value) else { return result }
          result.version15 = version == 1500
        case "label", "-label":
          result.addsLabels = true
        case "labelRoot", "-labelRoot", "spec", "-spec", "myspec", "-myspec", "-lineWidth":
          _ = arguments.next()
        case "wf", "-wf", "sf", "-sf", "wfNext", "-wfNext", "nof", "-nof", "termination", "-termination",
          "noDoneDisjunct", "-noDoneDisjunct", "-noold", "-nocfg":
          continue
        default:
          return result
        }
      }
      break
    }
    return result
  }

  /// PcalParams.VersionToNumber and ProcessVersion at 5e4bb0c compare
  /// thousandths, so 1.5, 1.50 and 1.500 select the same grammar.
  private static func plusCalVersion(_ value: some Collection<Unicode.Scalar>) -> Int? {
    var version = 0
    var fractional = false
    var places = 0
    for scalar in value {
      if scalar == "." {
        fractional = true
      } else {
        guard ("0"..."9").contains(scalar) else { return nil }
        version = version * 10 + Int(scalar.value - 48)
        if fractional { places += 1 }
        guard places <= 3, version <= 1903 else { return nil }
      }
    }
    for _ in places..<3 { version *= 10 }
    return version <= 1903 ? version : nil
  }

  /// Parse a PlusCal algorithm that starts at the beginning of `source` with
  /// `--algorithm` or `--fair`.
  ///
  /// Like pcal, the parser stops at the algorithm's `end algorithm` or closing
  /// `}`: the returned node covers the algorithm and the trailing trivia of its
  /// last token, and the text after it (usually the rest of the comment that
  /// holds the algorithm) is not part of the tree.
  public static func parseAlgorithm(source: String) -> AlgorithmSyntax {
    parseAlgorithm(source: source, version15: false)
  }

  private static func parseAlgorithm(source: String, version15: Bool) -> AlgorithmSyntax {
    var parser = Parser(source)
    let raw = RawSyntax(parser.parseAlgorithm(version15: version15))
    return withExtendedLifetime(parser) {
      Syntax(raw: raw, rawNodeArena: raw.arena).cast(AlgorithmSyntax.self)
    }
  }
}
