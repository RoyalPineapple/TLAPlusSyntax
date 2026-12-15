//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
// Ported from SANY's tla2sany/parser/Operators.java and Operator.java
// (github.com/tlaplus/tlaplus 5e4bb0c, MIT License).
// Copyright (c) 2003 Compaq Corporation. All rights reserved.
//
//===----------------------------------------------------------------------===//

#if compiler(>=6)
@_spi(RawSyntax) internal import TLAPlusSyntax
#else
@_spi(RawSyntax) import TLAPlusSyntax
#endif

/// The precedence, associativity and fixity of a TLA+ operator symbol, as
/// SANY's `Operator` records them.
struct Operator: Equatable, Sendable {
  enum Associativity: Sendable {
    case none, left, right
  }

  enum Fixity: Sendable {
    case prefix, postfix, infix
    /// `\X`: an infix operator that SANY flattens into one N_Times node.
    case nfix
  }

  /// The canonical spelling, as SANY's `Operator.getIdentifier()`.
  let identifier: String
  let low: Int
  let high: Int
  let associativity: Associativity
  let fixity: Fixity

  var isPrefix: Bool { fixity == .prefix }
  var isInfix: Bool { fixity == .infix || fixity == .nfix }
  var isPostfix: Bool { fixity == .postfix }
  var isNfix: Bool { fixity == .nfix }
  var assocLeft: Bool { associativity == .left }
  var assocRight: Bool { associativity == .right }

  /// `left` binds tighter than `right`: reduce.
  static func succ(_ left: Operator, _ right: Operator) -> Bool {
    left.low > right.high
  }

  /// `right` binds tighter than `left`: shift.
  static func prec(_ left: Operator, _ right: Operator) -> Bool {
    left.high < right.low
  }

  /// The operator SANY pushes at the end of an expression to reduce the stack.
  static let void = Operator(identifier: "$$_void", low: 0, high: 0, associativity: .none, fixity: .infix)
}

/// SANY's operator definition table.
enum Operators {
  /// Looks up the operator a spelling denotes, synonyms included.
  static func `operator`(_ spelling: SyntaxText) -> Operator? {
    definitionTable[String(syntaxText: spelling)]
  }

  /// The prefix reading of an infix operator, as `Operators.getMixfix`: the
  /// operator itself if it is prefix, else the operator spelled with a
  /// trailing `.` (only `-` has one).
  static func mixfix(_ op: Operator) -> Operator? {
    if op.isPrefix {
      return op
    }
    return definitionTable[op.identifier + "."]
  }

  /// The postfix function application operator `[`.
  static let functionApplication = definitionTable["["]!

  static let canonicalOperators: [Operator] = [
    Operator(identifier: "[", low: 160, high: 160, associativity: .left, fixity: .postfix),
    Operator(identifier: ".", low: 170, high: 170, associativity: .left, fixity: .infix),
    Operator(identifier: "'", low: 150, high: 150, associativity: .none, fixity: .postfix),
    Operator(identifier: "^", low: 140, high: 140, associativity: .none, fixity: .infix),
    Operator(identifier: "/", low: 130, high: 130, associativity: .none, fixity: .infix),
    Operator(identifier: "*", low: 130, high: 130, associativity: .left, fixity: .infix),
    Operator(identifier: "-", low: 110, high: 110, associativity: .left, fixity: .infix),
    Operator(identifier: "-.", low: 120, high: 120, associativity: .none, fixity: .prefix),
    Operator(identifier: "+", low: 100, high: 100, associativity: .left, fixity: .infix),
    Operator(identifier: "=", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "\\lnot", low: 40, high: 40, associativity: .left, fixity: .prefix),
    Operator(identifier: "\\land", low: 30, high: 30, associativity: .left, fixity: .infix),
    Operator(identifier: "\\lor", low: 30, high: 30, associativity: .left, fixity: .infix),
    Operator(identifier: "~>", low: 20, high: 20, associativity: .none, fixity: .infix),
    Operator(identifier: "=>", low: 10, high: 10, associativity: .none, fixity: .infix),
    Operator(identifier: "[]", low: 40, high: 150, associativity: .none, fixity: .prefix),
    Operator(identifier: "<>", low: 40, high: 150, associativity: .none, fixity: .prefix),
    Operator(identifier: "ENABLED", low: 40, high: 150, associativity: .none, fixity: .prefix),
    Operator(identifier: "UNCHANGED", low: 40, high: 150, associativity: .none, fixity: .prefix),
    Operator(identifier: "SUBSET", low: 80, high: 80, associativity: .none, fixity: .prefix),
    Operator(identifier: "UNION", low: 80, high: 80, associativity: .none, fixity: .prefix),
    Operator(identifier: "DOMAIN", low: 90, high: 90, associativity: .none, fixity: .prefix),
    Operator(identifier: "^+", low: 150, high: 150, associativity: .none, fixity: .postfix),
    Operator(identifier: "^*", low: 150, high: 150, associativity: .none, fixity: .postfix),
    Operator(identifier: "^#", low: 150, high: 150, associativity: .none, fixity: .postfix),
    Operator(identifier: "\\cdot", low: 50, high: 140, associativity: .left, fixity: .infix),
    Operator(identifier: "\\equiv", low: 20, high: 20, associativity: .none, fixity: .infix),
    Operator(identifier: "-+->", low: 20, high: 20, associativity: .none, fixity: .infix),
    Operator(identifier: "/=", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "\\subseteq", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "\\in", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "\\notin", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "<", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "\\leq", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: ">", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "\\geq", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "\\times", low: 100, high: 130, associativity: .left, fixity: .nfix),
    Operator(identifier: "\\", low: 80, high: 80, associativity: .none, fixity: .infix),
    Operator(identifier: "\\intersect", low: 80, high: 80, associativity: .left, fixity: .infix),
    Operator(identifier: "\\union", low: 80, high: 80, associativity: .left, fixity: .infix),
    Operator(identifier: "...", low: 90, high: 90, associativity: .none, fixity: .infix),
    Operator(identifier: "..", low: 90, high: 90, associativity: .none, fixity: .infix),
    Operator(identifier: "|", low: 100, high: 110, associativity: .left, fixity: .infix),
    Operator(identifier: "||", low: 100, high: 110, associativity: .left, fixity: .infix),
    Operator(identifier: "&&", low: 130, high: 130, associativity: .left, fixity: .infix),
    Operator(identifier: "&", low: 130, high: 130, associativity: .left, fixity: .infix),
    Operator(identifier: "$$", low: 90, high: 130, associativity: .left, fixity: .infix),
    Operator(identifier: "$", low: 90, high: 130, associativity: .left, fixity: .infix),
    Operator(identifier: "??", low: 90, high: 130, associativity: .left, fixity: .infix),
    Operator(identifier: "?", low: 90, high: 130, associativity: .left, fixity: .infix),
    Operator(identifier: "%%", low: 100, high: 110, associativity: .left, fixity: .infix),
    Operator(identifier: "%", low: 100, high: 110, associativity: .none, fixity: .infix),
    Operator(identifier: "##", low: 90, high: 130, associativity: .left, fixity: .infix),
    Operator(identifier: "++", low: 100, high: 100, associativity: .left, fixity: .infix),
    Operator(identifier: "--", low: 110, high: 110, associativity: .left, fixity: .infix),
    Operator(identifier: "**", low: 130, high: 130, associativity: .left, fixity: .infix),
    Operator(identifier: "//", low: 130, high: 130, associativity: .none, fixity: .infix),
    Operator(identifier: "^^", low: 140, high: 140, associativity: .none, fixity: .infix),
    Operator(identifier: "@@", low: 60, high: 60, associativity: .left, fixity: .infix),
    Operator(identifier: "!!", low: 90, high: 130, associativity: .none, fixity: .infix),
    Operator(identifier: "|-", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "|=", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "-|", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "=|", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "<:", low: 70, high: 70, associativity: .none, fixity: .infix),
    Operator(identifier: ":>", low: 70, high: 70, associativity: .none, fixity: .infix),
    Operator(identifier: ":=", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "::=", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "\\oplus", low: 100, high: 100, associativity: .left, fixity: .infix),
    Operator(identifier: "\\ominus", low: 110, high: 110, associativity: .left, fixity: .infix),
    Operator(identifier: "\\odot", low: 130, high: 130, associativity: .left, fixity: .infix),
    Operator(identifier: "\\oslash", low: 130, high: 130, associativity: .none, fixity: .infix),
    Operator(identifier: "\\otimes", low: 130, high: 130, associativity: .left, fixity: .infix),
    Operator(identifier: "\\uplus", low: 90, high: 130, associativity: .left, fixity: .infix),
    Operator(identifier: "\\sqcap", low: 90, high: 130, associativity: .left, fixity: .infix),
    Operator(identifier: "\\sqcup", low: 90, high: 130, associativity: .left, fixity: .infix),
    Operator(identifier: "\\div", low: 130, high: 130, associativity: .none, fixity: .infix),
    Operator(identifier: "\\wr", low: 90, high: 140, associativity: .none, fixity: .infix),
    Operator(identifier: "\\star", low: 130, high: 130, associativity: .left, fixity: .infix),
    Operator(identifier: "\\o", low: 130, high: 130, associativity: .left, fixity: .infix),
    Operator(identifier: "\\bigcirc", low: 130, high: 130, associativity: .left, fixity: .infix),
    Operator(identifier: "\\bullet", low: 130, high: 130, associativity: .left, fixity: .infix),
    Operator(identifier: "\\prec", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "\\succ", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "\\preceq", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "\\succeq", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "\\sim", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "\\simeq", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "\\ll", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "\\gg", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "\\asymp", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "\\subset", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "\\supset", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "\\supseteq", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "\\approx", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "\\cong", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "\\sqsubset", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "\\sqsubseteq", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "\\sqsupset", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "\\sqsupseteq", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "\\doteq", low: 50, high: 50, associativity: .none, fixity: .infix),
    Operator(identifier: "\\propto", low: 50, high: 50, associativity: .none, fixity: .infix),
  ]

  static let operatorSynonyms: [[String]] = [
    ["\\lnot", "~", "\\neg", "¬"],
    ["[]", "□"],
    ["<>", "◇"],
    ["\\land", "/\\", "∧"],
    ["\\lor", "\\/", "∨"],
    ["\\equiv", "<=>", "≡", "⇔"],
    ["/=", "#", "≠"],
    ["\\leq", "<=", "=<", "≤"],
    ["\\geq", ">=", "≥"],
    ["\\times", "\\X", "×"],
    ["\\intersect", "\\cap", "∩"],
    ["\\union", "\\cup", "∪"],
    ["\\o", "\\circ", "∘"],
    ["\\oplus", "(+)", "⊕"],
    ["\\ominus", "(-)", "⊖"],
    ["\\odot", "(.)", "⊙"],
    ["\\oslash", "(/)", "⊘"],
    ["\\otimes", "(\\X)", "⊗"],
    ["\\approx", "≈"],
    [":=", "≔"],
    ["\\asymp", "≍"],
    ["\\bigcirc", "◯"],
    ["::=", "⩴"],
    ["\\bullet", "●"],
    ["\\cdot", "⋅"],
    ["\\cong", "≅"],
    ["\\div", "÷"],
    ["\\doteq", "≐"],
    ["..", "‥"],
    ["...", "…"],
    ["!!", "‼"],
    ["\\gg", "≫"],
    ["=>", "⇒"],
    ["\\in", "∈"],
    ["=|", "⫤"],
    ["~>", "↝"],
    ["\\ll", "≪"],
    ["-|", "⊣"],
    ["\\notin", "∉"],
    ["-+->", "⇸"],
    ["\\prec", "≺"],
    ["\\preceq", "⪯"],
    ["\\propto", "∝"],
    ["??", "⁇"],
    ["%", "\\mod"],
    ["|=", "⊨"],
    ["|-", "⊢"],
    ["\\sim", "∼"],
    ["\\simeq", "≃"],
    ["\\sqcap", "⊓"],
    ["\\sqcup", "⊔"],
    ["\\sqsubset", "⊏"],
    ["\\sqsubseteq", "⊑"],
    ["\\sqsupset", "⊐"],
    ["\\sqsupseteq", "⊒"],
    ["\\star", "⋆"],
    ["\\subset", "⊂"],
    ["\\subseteq", "⊆"],
    ["\\succ", "≻"],
    ["\\succeq", "⪰"],
    ["\\supset", "⊃"],
    ["\\supseteq", "⊇"],
    ["\\uplus", "⊎"],
    ["||", "‖"],
    ["\\wr", "≀"],
    ["^+", "⁺"],
  ]

  private static let definitionTable: [String: Operator] = {
    var table: [String: Operator] = [:]
    for op in canonicalOperators {
      table[op.identifier] = op
    }
    for synonyms in operatorSynonyms {
      let canonical = table[synonyms[0]]!
      for synonym in synonyms.dropFirst() {
        table[synonym] = canonical
      }
    }
    return table
  }()
}
