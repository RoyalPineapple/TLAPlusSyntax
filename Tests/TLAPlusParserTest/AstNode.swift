//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
// Ported from tlaplus's test/util/AstNode.java at tlaplus 5e4bb0c (MIT
// License, LICENSES/TLAPlus.txt): the parse tree that the TLA+ syntax corpus
// spells after each test. Kinds are the corpus's node names.
//
//===----------------------------------------------------------------------===//

import XCTest

/// An abstract syntax tree (AST) node defining a parse tree.
final class AstNode: CustomStringConvertible {
  /// Every node kind in the AST DSL, as AstNode.Kind lists them.
  static let kinds: [String] = [
    "address",
    "all_map_to",
    "always",
    "approx",
    "assign",
    "assume_prove",
    "assumption",
    "asymp",
    "bigcirc",
    "binary_number",
    "bnf_rule",
    "boolean",
    "bound_infix_op",
    "bound_nonfix_op",
    "bound_op",
    "bound_postfix_op",
    "bound_prefix_op",
    "bounded_quantification",
    "bullet",
    "bullet_conj",
    "bullet_disj",
    "cap",
    "case",
    "case_arm",
    "case_arrow",
    "case_box",
    "case_proof_step",
    "cdot",
    "child_id",
    "choose",
    "circ",
    "colon",
    "cong",
    "conj_item",
    "conj_list",
    "constant_declaration",
    "cup",
    "def_eq",
    "definition_proof_step",
    "disj_item",
    "disj_list",
    "div",
    "domain",
    "doteq",
    "dots_2",
    "dots_3",
    "double_line",
    "enabled",
    "eq",
    "equiv",
    "eventually",
    "except",
    "except_update",
    "except_update_fn_appl",
    "except_update_record_field",
    "except_update_specifier",
    "excl",
    "exists",
    "extends",
    "fair",
    "fairness",
    "finite_set_literal",
    "forall",
    "function_definition",
    "function_evaluation",
    "function_literal",
    "geq",
    "gets",
    "gg",
    "have_proof_step",
    "header_line",
    "hex_number",
    "if_then_else",
    "iff",
    "implies",
    "in",
    "infix_op_symbol",
    "inner_assume_prove",
    "instance",
    "int_number_set",
    "label",
    "label_as",
    "lambda",
    "land",
    "langle_bracket",
    "ld_ttile",
    "leads_to",
    "leq",
    "let_in",
    "ll",
    "lnot",
    "local_definition",
    "lor",
    "ls_ttile",
    "lt",
    "maps_to",
    "minus",
    "module",
    "module_definition",
    "module_ref",
    "nat_number",
    "nat_number_set",
    "negative",
    "neq",
    "new",
    "non_terminal_proof",
    "notin",
    "octal_number",
    "odot",
    "ominus",
    "operator_args",
    "operator_declaration",
    "operator_definition",
    "oplus",
    "oslash",
    "other_arm",
    "otimes",
    "parentheses",
    "pcal_algorithm",
    "pcal_algorithm_body",
    "pcal_algorithm_start",
    "pcal_assert",
    "pcal_assign",
    "pcal_await",
    "pcal_definitions",
    "pcal_either",
    "pcal_goto",
    "pcal_if",
    "pcal_lhs",
    "pcal_macro",
    "pcal_macro_call",
    "pcal_macro_decl",
    "pcal_print",
    "pcal_proc_call",
    "pcal_proc_decl",
    "pcal_proc_var_decl",
    "pcal_proc_var_decls",
    "pcal_procedure",
    "pcal_process",
    "pcal_return",
    "pcal_skip",
    "pcal_var_decl",
    "pcal_var_decls",
    "pcal_while",
    "pcal_with",
    "pcal_end_either",
    "pcal_end_if",
    "pcal_end_while",
    "pcal_end_with",
    "pick_proof_step",
    "plus",
    "plus_arrow",
    "postfix_op_symbol",
    "powerset",
    "prec",
    "preceq",
    "prefix_op_symbol",
    "prefixed_op",
    "prev_func_val",
    "proof_step",
    "proof_step_id",
    "proof_step_ref",
    "propto",
    "qed_step",
    "qq",
    "quantifier_bound",
    "rangle_bracket",
    "rangle_bracket_sub",
    "rd_ttile",
    "real_number_set",
    "record_literal",
    "record_value",
    "recursive_declaration",
    "rs_ttile",
    "set_filter",
    "set_in",
    "set_map",
    "set_of_functions",
    "set_of_records",
    "sim",
    "simeq",
    "single_line",
    "source_file",
    "sqcap",
    "sqcup",
    "sqsubset",
    "sqsubseteq",
    "sqsupset",
    "sqsupseteq",
    "star",
    "statement_level",
    "step_expr_no_stutter",
    "step_expr_or_stutter",
    "string",
    "subexpr_component",
    "subexpr_prefix",
    "subexpr_tree_nav",
    "subexpression",
    "subset",
    "subseteq",
    "substitution",
    "succ",
    "succeq",
    "suffices_proof_step",
    "sup_plus",
    "supset",
    "supseteq",
    "take_proof_step",
    "temporal_exists",
    "temporal_forall",
    "terminal_proof",
    "theorem",
    "times",
    "tuple_literal",
    "tuple_of_identifiers",
    "unbounded_quantification",
    "unchanged",
    "union",
    "uplus",
    "use_body",
    "use_body_def",
    "use_body_expr",
    "use_or_hide",
    "variable_declaration",
    "vertvert",
    "witness_proof_step",
    "wr",
    "amp",
    "ampamp",
    "asterisk",
    "boolean_set",
    "compose",
    "dol",
    "doldol",
    "escape_char",
    "format",
    "gt",
    "hashhash",
    "identifier",
    "identifier_ref",
    "level",
    "map_from",
    "map_to",
    "minusminus",
    "mod",
    "modmod",
    "mul",
    "mulmul",
    "name",
    "placeholder",
    "plusplus",
    "pow",
    "powpow",
    "prime",
    "real_number",
    "setminus",
    "slash",
    "slashslash",
    "string_set",
    "sup_hash",
    "value",
    "vert",
  ]

  private static let kindSet = Set(kinds)

  /// Node kinds no corpus test or translation has built yet; useful for
  /// identifying gaps in testing.
  nonisolated(unsafe) private(set) static var unused = Set(kinds)

  /// The kinds used only by PlusCal.
  static let plusCal = Set(kinds.filter { $0.hasPrefix("pcal") || $0 == "fair" })

  static var unusedTLAPlusNodeKinds: Set<String> { unused.subtracting(plusCal) }

  static var unusedPlusCalNodeKinds: Set<String> { unused.intersection(plusCal) }

  private(set) var kind: String
  private(set) var children: [AstNode] = []
  private var fieldNames: [ObjectIdentifier: String] = [:]

  /// `Kind.fromString(name).asNode()`.
  init(_ kind: String) {
    precondition(Self.kindSet.contains(kind), "Unknown AST node kind \(kind)")
    Self.unused.remove(kind)
    self.kind = kind
  }

  static func isKind(_ name: String) -> Bool { kindSet.contains(name) }

  @discardableResult
  func addChild(_ child: AstNode) -> AstNode {
    children.append(child)
    return self
  }

  @discardableResult
  func addChildren(_ children: [AstNode]) -> AstNode {
    self.children += children
    return self
  }

  @discardableResult
  func addField(_ name: String, _ child: AstNode) -> AstNode {
    children.append(child)
    fieldNames[ObjectIdentifier(child)] = name
    return self
  }

  func fieldName(of child: AstNode) -> String? {
    fieldNames[ObjectIdentifier(child)]
  }

  @discardableResult
  func alias(_ from: String, _ to: String) -> AstNode {
    if kind == from {
      kind = to
    }
    for child in children {
      child.alias(from, to)
    }
    return self
  }

  var description: String {
    var text = "(" + kind
    if !children.isEmpty {
      text += " "
    }
    text += children.map { child in
      if let name = fieldName(of: child) {
        return "\(name): \(child)"
      }
      return child.description
    }.joined(separator: " ")
    return text + ")"
  }

  /// `testEquality`: same kinds and children; a field the expected tree
  /// names must carry the same name in the actual tree.
  func testEquality(_ other: AstNode, file: StaticString = #filePath, line: UInt = #line) -> Bool {
    guard kind == other.kind else {
      XCTFail("Expected \(kind), got \(other.kind)", file: file, line: line)
      return false
    }
    guard children.count == other.children.count else {
      XCTFail("\(kind): expected \(children.count) children, got \(other.children.count)", file: file, line: line)
      return false
    }
    for (expected, actual) in zip(children, other.children) {
      if let name = fieldName(of: expected), name != other.fieldName(of: actual) {
        XCTFail(
          "\(kind): expected field \(name), got \(other.fieldName(of: actual) ?? "none")",
          file: file,
          line: line
        )
        return false
      }
      if !expected.testEquality(actual, file: file, line: line) {
        return false
      }
    }
    return true
  }
}
