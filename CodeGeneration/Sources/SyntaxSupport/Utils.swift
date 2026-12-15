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


/// Lowercases the first word in the provided camelCase or PascalCase string.
/// EOF -> eof
/// IfKeyword -> ifKeyword
/// EOFToken -> eofToken
public func lowercaseFirstWord(name: String) -> String {
  var wordIndex = 0
  let thresholdIndex = 1

  for c in name {
    if c.isLowercase {
      if wordIndex > thresholdIndex {
        wordIndex -= 1
      }
      break

    }
    wordIndex += 1
  }

  if wordIndex == 0 {
    return name
  }

  return name.prefix(wordIndex).lowercased() + name[name.index(name.startIndex, offsetBy: wordIndex)..<name.endIndex]
}

/// A documentation comment, as the lines of text the generator prints with
/// `///` in front. Stands in for swift-syntax's doc-comment `Trivia`, so the
/// generator does not depend on swift-syntax.
public struct DocComment: Equatable, ExpressibleByArrayLiteral {
  public var lines: [String]

  public init(lines: [String]) {
    self.lines = lines
  }

  public init(arrayLiteral elements: String...) {
    self.lines = elements
  }

  public var isEmpty: Bool { lines.isEmpty }

  /// The comment as source text, one `/// line` per line, each ending in a newline.
  public var text: String {
    lines.map { "\($0)\n" }.joined()
  }

  /// Make a new comment from a (possibly multi-line) string, prepending `///`
  /// to each line.
  public static func docCommentTrivia(from string: String?) -> Self {
    guard let string else { return [] }
    return DocComment(lines: string.split(separator: "\n", omittingEmptySubsequences: false).map { "/// \($0)" })
  }

  /// Make a new comment by joining together the comments in `joining`,
  /// separated by a `///` line.
  public init(joining items: [DocComment], separator: DocComment = ["///"]) {
    var lines: [String] = []
    for (index, item) in items.filter({ !$0.isEmpty }).enumerated() {
      if index > 0 { lines += separator.lines }
      lines += item.lines
    }
    self.lines = lines
  }
}

/// A Swift string literal that spells `value`.
public func swiftStringLiteral(_ value: String) -> String {
  var result = "\""
  for scalar in value.unicodeScalars {
    switch scalar {
    case "\\": result += "\\\\"
    case "\"": result += "\\\""
    case "\n": result += "\\n"
    case "\r": result += "\\r"
    case "\t": result += "\\t"
    case _ where scalar.value < 0x20 || scalar.value == 0x7F:
      result += "\\u{\(String(scalar.value, radix: 16, uppercase: true))}"
    default: result.unicodeScalars.append(scalar)
    }
  }
  return result + "\""
}

extension Collection {
  /// If the collection contains a single element, return it, otherwise `nil`.
  public var only: Element? {
    if !isEmpty && index(after: startIndex) == endIndex {
      return self.first!
    } else {
      return nil
    }
  }
}

// Upstream derives this set from its schema's Swift keywords, the ones the
// lexer classifies plus `Type` and `Protocol`. TLAPlusSyntax's keyword schema
// holds TLA+ reserved words, but the generated code is Swift, so the Swift
// words are listed here.
private let backticksNeeded: Set<String> = [
  "Any", "Protocol", "Self", "Type", "as", "associatedtype", "break", "case", "catch", "class", "continue",
  "default", "defer", "deinit", "do", "else", "enum", "extension", "fallthrough", "false", "fileprivate", "for",
  "func", "guard", "if", "import", "in", "init", "inout", "internal", "is", "let", "nil", "operator",
  "precedencegroup", "private", "protocol", "public", "repeat", "rethrows", "return", "self", "static", "struct",
  "subscript", "super", "switch", "throw", "throws", "true", "try", "typealias", "var", "where", "while",
]

extension String {
  public var declNameOrVarCallName: Self {
    if backticksNeeded.contains(self) {
      return "`\(self)`"
    } else {
      return self
    }
  }

  public var nonVarCallNameOrLabelDeclName: Self {
    self == "init" ? "`init`" : self
  }
}
