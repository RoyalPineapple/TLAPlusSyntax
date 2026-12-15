//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
// The token spellings follow SANY's lexer rules in tla+.jj
// (github.com/tlaplus/tlaplus, MIT License).
//
//===----------------------------------------------------------------------===//

#if compiler(>=6)
@_spi(RawSyntax) internal import TLAPlusSyntax
#else
@_spi(RawSyntax) import TLAPlusSyntax
#endif

/// The tokens with fixed spellings in SANY's SPEC lexer mode: punctuation,
/// operator symbols and the keywords written with a backslash.
enum FixedTokens {
  /// Every fixed spelling with the token kind it lexes as.
  static let spellings: [(String, RawTokenKind)] = [
    // Quantifiers (EXISTS, FORALL, T_EXISTS, T_FORALL).
    ("\\E", .existentialQuantifier), ("\\exists", .existentialQuantifier), ("∃", .existentialQuantifier),
    ("\\A", .universalQuantifier), ("\\forall", .universalQuantifier), ("∀", .universalQuantifier),
    ("\\EE", .temporalExistentialQuantifier), ("\\AA", .temporalUniversalQuantifier),

    // Punctuation.
    ("[]ASSUME", .boxAssume), ("[]PROVE", .boxProve),
    (",", .comma), (":", .colon), ("::", .colonColon), ("∷", .colonColon), (".", .period),
    ("==", .defineEquals), ("≜", .defineEquals),
    ("(", .leftParen), (")", .rightParen),
    ("[", .leftSquare), ("]_", .rightSquareUnderscore), ("]", .rightSquare),
    ("{", .leftBrace), ("}", .rightBrace),
    ("<<", .leftAngle), ("⟨", .leftAngle),
    (">>_", .rightAngleUnderscore), ("⟩_", .rightAngleUnderscore), (">>", .rightAngle), ("⟩", .rightAngle),
    ("!", .bang), ("->", .arrow), ("→", .arrow), ("<-", .substitute), ("←", .substitute),
    ("|->", .mapsTo), ("↦", .mapsTo),
    // CASESEP doubles as the prefix box operator.
    ("[]", .caseSeparator), ("□", .caseSeparator),
    // DEFBREAK: a token SANY's grammar never accepts.
    ("-|-", .unknown),

    // Postfix operators.
    ("'", .postfixOperator), ("^+", .postfixOperator), ("⁺", .postfixOperator),
    ("^*", .postfixOperator), ("^#", .postfixOperator),

    // Prefix operators. Plain `-` lexes as infix; the parser decides.
    ("-.", .prefixOperator), ("\\lnot", .prefixOperator), ("¬", .prefixOperator), ("\\neg", .prefixOperator),
    ("~", .prefixOperator), ("<>", .prefixOperator), ("◇", .prefixOperator),
  ] + infixOperators.map { ($0, RawTokenKind.infixOperator) }

  /// The infix operators, op_1 to op_119 with their Unicode spellings. The
  /// junctions `/\` and `\/` lex here; the parser makes bullets of them.
  static let infixOperators: [String] = [
    "//", "/\\", "∧", "/=", "/", "\\/", "∨",
    "\\approx", "\\asymp", "\\bigcirc", "\\bullet", "\\cap", "\\cdot", "\\circ", "\\cong", "\\cup", "\\div",
    "\\doteq", "\\equiv", "\\geq", "\\gg", "\\in", "∈", "\\intersect", "\\union", "\\land", "\\leq", "\\ll",
    "\\lor", "\\o", "\\odot", "\\ominus", "\\oplus", "\\oslash", "\\otimes", "\\prec", "\\preceq", "\\propto",
    "\\sim", "\\simeq", "\\sqcap", "\\sqcup", "\\sqsubset", "\\sqsupset", "\\sqsubseteq", "\\sqsupseteq",
    "\\star", "\\subset", "\\subseteq", "\\succ", "\\succeq", "\\supset", "\\supseteq", "\\uplus", "\\wr", "\\",
    "~>", "=>", "=<", "=|", "=", "##", "#", "^^", "^", "--", "-|", "-+->", "-", "**", "*", "++", "+",
    "<=>", "<:", "<=", "<", ">=", ">", "...", "..", "||", "|", "|-", "|=", "&&", "&", "$$", "$", "??",
    "%%", "%", "@@", "!!", ":>", ":=", "::=", "(+)", "(-)", "(.)", "(/)", "(\\X)", "\\notin",
    "≈", "≔", "≍", "◯", "⩴", "●", "∩", "⋅", "∘", "≅", "∪", "÷", "≐", "‥", "…", "≡", "‼", "≥", "≫", "⇔",
    "⇒", "⫤", "↝", "≤", "≪", "⊣", "≠", "∉", "⊙", "⊖", "⊕", "⊘", "⊗", "⇸", "≺", "⪯", "∝", "⁇", "⊨", "⊢",
    "∼", "≃", "⊓", "⊔", "⊏", "⊑", "⊐", "⊒", "⋆", "⊂", "⊆", "≻", "⪰", "⊃", "⊇", "×", "⊎", "‖", "≀",
    "\\times", "\\X",
  ]

  /// The spellings grouped by their first UTF-8 byte, longest first.
  private static let byFirstByte: [UInt8: [([UInt8], RawTokenKind)]] = {
    let encoded = spellings.map { (Array($0.0.utf8), $0.1) }
    return Dictionary(grouping: encoded, by: { $0.0[0] }).mapValues { bucket in
      bucket.sorted { $0.0.count > $1.0.count }
    }
  }()

  /// The ASCII bytes that start a fixed spelling.
  static let startBytes: Set<UInt8> = Set(byFirstByte.keys.filter { $0 < 0x80 })

  /// The non-ASCII scalars that start a fixed spelling.
  static let startScalars: Set<Unicode.Scalar> = Set(
    spellings.compactMap { spelling in
      spelling.0.unicodeScalars.first.flatMap { $0.isASCII ? nil : $0 }
    }
  )

  /// The longest fixed spelling at the start of `input`, with its length in
  /// bytes and its token kind.
  static func longestMatch(in input: UnsafeBufferPointer<UInt8>) -> (Int, RawTokenKind)? {
    guard let first = input.first, let bucket = byFirstByte[first] else {
      return nil
    }
    for (bytes, kind) in bucket where bytes.count <= input.count {
      if input.prefix(bytes.count).elementsEqual(bytes) {
        return (bytes.count, kind)
      }
    }
    return nil
  }
}
