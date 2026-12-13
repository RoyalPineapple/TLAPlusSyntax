package enum FixedPunctuation {
  /// Fixed spellings from the SANY token vocabulary, in descending byte length
  /// within each leading-byte bucket. Parsing assigns their role and identity.
  package static let spellingsByFirstByte: [UInt8: [[UInt8]]] = {
    let punctuation = #"""
      = == => =< =| # ## ' ^ ^^ ^+ ^* ^# ~ ~> - -- -. -| -|- -+-> ---> -> * ** + ++
      < <= <: <=> <> << <- > >= >> >>_ . .. ... | || |- |= |-> |} & && $ $$ ?? % %% @ @@ ∷
      ! !! : :: :> := ::= ( (+) (-) (.) (/) (\X) ) [ [] []ASSUME []PROVE ] ]_ { {| } , ;
      / // /\ /= \ \/ \X \approx \asymp \bigcirc \bullet \cap \cdot \circ
      \cong \cup \div \doteq \equiv \geq \gg \intersect \land \leq \ll \lnot \lor
      \neg \notin \o \odot \ominus \oplus \oslash \otimes \prec \preceq \propto \sim
      \simeq \sqcap \sqcup \sqsubset \sqsubseteq \sqsupset \sqsupseteq \star
      \subset \subseteq \succ \succeq \supset \supseteq \times \union \uplus \wr ⟨ ⟩ ⟩_
      """#.split(whereSeparator: \.isWhitespace).map { Array($0.utf8) }
    let quantifiers = QuantifiedExprSyntax.Quantifier.allCases.filter { $0.tokenKind == .punctuation }
    let spellings = punctuation + quantifiers.map { Array($0.rawValue.utf8) }
      + MembershipSpelling.allCases.map { Array($0.rawValue.utf8) }
    return Dictionary(grouping: spellings, by: { $0[0] }).mapValues { bucket in
      bucket.sorted { $0.count > $1.count }
    }
  }()

  static let maximumLength = spellingsByFirstByte.values.reduce(0) { max($0, $1.first?.count ?? 0) }
}

/// Punctuation with alternate spellings in specific TLA+ grammar roles.
package enum StructuralPunctuation: String {
  case definingOperator = "=="
  case substitutionArrow = "<-"
  case labelSeparator = "::"

  package func matches(_ kind: TokenKind, _ text: String) -> Bool {
    guard kind == .punctuation else { return false }
    return switch self {
    case .definingOperator: text == rawValue || text == "≜"
    case .substitutionArrow: text == rawValue || text == "←"
    case .labelSeparator: LabeledExprSyntax.Separator(rawValue: text) != nil
    }
  }
}

/// A numeral can consume a compact operator such as the composition
/// symbol in the source spelling `\o1`. The first digit selects the token
/// even if a later digit requires a diagnostic.
package enum BasedNaturalPrefix {
  case binary, octal, hexadecimal

  package init?(letter: UInt8, firstDigit: UInt8) {
    switch letter {
    case UInt8(ascii: "b"), UInt8(ascii: "B"): self = .binary
    case UInt8(ascii: "o"), UInt8(ascii: "O"): self = .octal
    case UInt8(ascii: "h"), UInt8(ascii: "H"): self = .hexadecimal
    default: return nil
    }
    guard (48...57).contains(firstDigit) || accepts(firstDigit) else { return nil }
  }

  package func accepts(_ digit: UInt8) -> Bool {
    switch self {
    case .binary: return (48...49).contains(digit)
    case .octal: return (48...55).contains(digit)
    case .hexadecimal: return (48...57).contains(digit) || (65...70).contains(digit) || (97...102).contains(digit)
    }
  }
}

/// The written membership token used before a binding domain.
public enum MembershipSpelling: String, Sendable, CaseIterable {
  case ascii = "\\in"
  case unicode = "∈"
}

/// A spelling family for angle delimiters in tuples and nonstuttering actions.
public enum TupleDelimiter: String, Sendable {
  /// The raw value is the opening token's spelling.
  case ascii = "<<"
  case unicode = "⟨"

  package var closingSpelling: String { self == .ascii ? ">>" : "⟩" }

  package static func isClosing(_ spelling: String) -> Bool {
    spelling == ">>" || spelling == "⟩"
  }

  var actionClosingSpelling: String { self == .ascii ? ">>_" : "⟩_" }

  package static func isActionClosing(_ spelling: String) -> Bool {
    spelling == Self.ascii.actionClosingSpelling || spelling == Self.unicode.actionClosingSpelling
  }
}
