//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
// Ported from tlaplus's test/tla2sany/parser/TlaPlusParserOutputTranslator.java
// at tlaplus 5e4bb0c (MIT License, LICENSES/TLAPlus.txt). The Java translator
// walks SANY's syntax tree; this one walks ours, whose nodes are SANY's node
// kinds. Each case names the SANY kind it ports and builds the same corpus
// tree from it.
//
//===----------------------------------------------------------------------===//

@testable import TLAPlusParser
@_spi(RawSyntax) import TLAPlusSyntax

enum TLAPlusParserOutputTranslator {
  /// `toAst`: the corpus tree for a parsed file.
  static func toAst(_ root: SourceFileSyntax) throws -> AstNode {
    AstNode("source_file").addChild(try translate(root.module))
  }

  // MARK: Helpers

  /// `Operators.resolveSynonym`.
  private static func resolveSynonym(_ op: String) -> String {
    var op = op
    return op.withSyntaxText { Operators.operator($0)?.identifier } ?? op
  }

  /// `id`: an IDENTIFIER token.
  private static func id(_ token: TokenSyntax) -> AstNode {
    switch token.text {
    case "TRUE", "FALSE": return AstNode("boolean")
    case "BOOLEAN": return AstNode("boolean_set")
    case "STRING": return AstNode("string_set")
    case "Nat", "ℕ": return AstNode("nat_number_set")
    case "Int", "ℤ": return AstNode("int_number_set")
    case "Real", "ℝ": return AstNode("real_number_set")
    case "@": return AstNode("prev_func_val")
    default: return AstNode("identifier_ref")
    }
  }

  private static func prefixOpFromString(_ op: String) throws -> AstNode {
    switch resolveSynonym(op) {
    case "\\lnot": return AstNode("lnot")
    case "UNION": return AstNode("union")
    case "SUBSET": return AstNode("powerset")
    case "DOMAIN": return AstNode("domain")
    case "-.", "-": return AstNode("negative")
    case "ENABLED": return AstNode("enabled")
    case "UNCHANGED": return AstNode("unchanged")
    case "[]": return AstNode("always")
    case "<>": return AstNode("eventually")
    default: throw CorpusParseError("Operator translation not defined: \(op)")
    }
  }

  private static let infixOps: [String: String] = [
    "&": "amp", "&&": "ampamp", "\\approx": "approx", ":=": "assign", "\\asymp": "asymp",
    "\\bigcirc": "bigcirc", "::=": "bnf_rule", "\\bullet": "bullet", "\\intersect": "cap", "\\cdot": "cdot",
    "\\o": "circ", "@@": "compose", "\\cong": "cong", "\\union": "cup", "\\div": "div", "$": "dol",
    "$$": "doldol", "\\doteq": "doteq", "..": "dots_2", "...": "dots_3", "=": "eq", "\\equiv": "equiv",
    "!!": "excl", "\\geq": "geq", "\\gg": "gg", ">": "gt", "##": "hashhash", "=>": "implies", "\\in": "in",
    "\\land": "land", "=|": "ld_ttile", "~>": "leads_to", "\\leq": "leq", "\\ll": "ll", "\\lor": "lor",
    "-|": "ls_ttile", "<": "lt", "<:": "map_from", ":>": "map_to", "-": "minus", "--": "minusminus",
    "%": "mod", "%%": "modmod", "*": "mul", "**": "mulmul", "/=": "neq", "#": "neq", "\\notin": "notin",
    "\\odot": "odot", "\\ominus": "ominus", "\\oplus": "oplus", "\\oslash": "oslash", "\\otimes": "otimes",
    "+": "plus", "-+->": "plus_arrow", "++": "plusplus", "^": "pow", "^^": "powpow", "\\prec": "prec",
    "\\preceq": "preceq", "\\propto": "propto", "??": "qq", "|=": "rd_ttile", "|-": "rs_ttile",
    "\\": "setminus", "\\sim": "sim", "\\simeq": "simeq", "/": "slash", "//": "slashslash",
    "\\sqcap": "sqcap", "\\sqcup": "sqcup", "\\sqsubset": "sqsubset", "\\sqsubseteq": "sqsubseteq",
    "\\sqsupset": "sqsupset", "\\sqsupseteq": "sqsupseteq", "\\star": "star", "\\subset": "subset",
    "\\subseteq": "subseteq", "\\succ": "succ", "\\succeq": "succeq", "\\supset": "supset",
    "\\supseteq": "supseteq", "\\times": "times", "\\uplus": "uplus", "|": "vert", "||": "vertvert",
    "\\wr": "wr",
  ]

  private static func infixOpFromString(_ op: String) throws -> AstNode {
    // The AST DSL differentiates between \equiv/≡ and <=>/⇔, but SANY
    // resolves all of them to \equiv.
    if op == "<=>" || op == "⇔" {
      return AstNode("iff")
    }
    guard let kind = infixOps[resolveSynonym(op)] else {
      throw CorpusParseError("Operator translation not defined: \(op)")
    }
    return AstNode(kind)
  }

  private static func postfixOpFromString(_ op: String) throws -> AstNode {
    switch resolveSynonym(op) {
    case "^+": return AstNode("sup_plus")
    case "^*": return AstNode("asterisk")
    case "^#": return AstNode("sup_hash")
    case "'": return AstNode("prime")
    default: throw CorpusParseError("Operator translation not defined: \(op)")
    }
  }

  /// N_NonExpPrefixOp, N_InfixOp, N_PostfixOp: an operator symbol as a
  /// declaration, nonfix application or reference.
  private static func opSymbol(_ token: TokenSyntax) throws -> AstNode {
    switch token.rawTokenKind {
    case .prefixOperator:
      return AstNode("prefix_op_symbol").addChild(try prefixOpFromString(token.text))
    case .infixOperator:
      return AstNode("infix_op_symbol").addChild(try infixOpFromString(token.text))
    case .postfixOperator:
      return AstNode("postfix_op_symbol").addChild(try postfixOpFromString(token.text))
    default:
      throw CorpusParseError("Not an operator symbol: \(token.text)")
    }
  }

  /// ProofStepLexeme, ProofImplicitStepLexeme, ProofStepDotLexeme, BareLevelLexeme.
  private static func proofStepRef() -> AstNode {
    AstNode("proof_step_ref").addChild(AstNode("level")).addChild(AstNode("name"))
  }

  /// The name of a general identifier: IDENTIFIER, an operator symbol, or a
  /// proof step.
  private static func translateName(_ token: TokenSyntax) throws -> AstNode {
    switch token.rawTokenKind {
    case .identifier: return id(token)
    case .proofStepLabel: return proofStepRef()
    default: return try opSymbol(token)
    }
  }

  /// N_StructOp: `<<`, `>>`, `:`, `@` or a number.
  private static func structOp(_ token: TokenSyntax) throws -> AstNode? {
    switch token.rawTokenKind {
    case .integerLiteral: return AstNode("child_id")
    case .leftAngle: return AstNode("langle_bracket")
    case .rightAngle: return AstNode("rangle_bracket")
    case .colon: return AstNode("colon")
    case .identifier where token.text == "@": return AstNode("address")
    default: return nil
    }
  }

  private static func wrapLocal(_ local: TokenSyntax?, _ node: AstNode) -> AstNode {
    guard local != nil else {
      return node
    }
    return AstNode("local_definition").addChild(node)
  }

  /// `parseTupleOfIdentifiers`, N_IdentifierTuple.
  private static func tupleOfIdentifiers(_ tuple: IdentifierTupleSyntax) -> AstNode {
    let node = AstNode("tuple_of_identifiers").addChild(AstNode("langle_bracket"))
    for _ in tuple.names {
      node.addChild(AstNode("identifier"))
    }
    return node.addChild(AstNode("rangle_bracket"))
  }

  /// `parseUnstructuredQuantifierBound`: TAKE and PICK bounds carry no fields
  /// on their names.
  private static func unstructuredQuantifierBound(_ bound: QuantifierBoundSyntax) throws -> AstNode {
    let node = AstNode("quantifier_bound")
    switch bound.binder {
    case .tuple(let tuple): node.addChild(tupleOfIdentifiers(tuple))
    case .names(let names): names.forEach { _ in node.addChild(AstNode("identifier")) }
    }
    node.addChild(AstNode("set_in"))
    return node.addField("set", try translate(bound.domain))
  }

  /// `parseBoundListOrIdentifierList`.
  private static func boundListOrIdentifierList(_ binders: TakeStepSyntax.Binders) throws -> [AstNode] {
    switch binders {
    case .bounds(let bounds): return try bounds.map(unstructuredQuantifierBound)
    case .names(let names): return names.map { _ in AstNode("identifier") }
    }
  }

  /// `parseUseBodyDefs`.
  private static func useBodyDefs(_ facts: ProofFactListSyntax, into parent: AstNode) throws {
    for fact in facts {
      switch fact.fact {
      case .module:
        parent.addChild(AstNode("module_ref").addChild(AstNode("identifier_ref")))
      case .expression(let expression):
        parent.addChild(try translate(expression))
      }
    }
  }

  /// `parseUseBody`.
  private static func useBody(_ facts: ProofFactListSyntax, _ definitions: DefinitionsClauseSyntax?) throws -> AstNode {
    let body = AstNode("use_body")
    if !facts.isEmpty {
      let expressions = AstNode("use_body_expr")
      try useBodyDefs(facts, into: expressions)
      body.addChild(expressions)
    }
    if let definitions {
      let defs = AstNode("use_body_def")
      try useBodyDefs(definitions.definitions, into: defs)
      body.addChild(defs)
    }
    return body
  }

  /// N_IdentDecl, N_PrefixDecl, N_InfixDecl, N_PostfixDecl.
  private static func declarator(_ declarator: Syntax) throws -> AstNode {
    if let ident = declarator.as(IdentifierDeclaratorSyntax.self) {
      guard let arity = ident.arity else {
        return AstNode("identifier")
      }
      let op = AstNode("operator_declaration").addField("name", AstNode("identifier"))
      for _ in arity.placeholders {
        op.addField("parameter", AstNode("placeholder"))
      }
      return op
    }
    if let prefix = declarator.as(PrefixOperatorDeclaratorSyntax.self) {
      return AstNode("operator_declaration")
        .addField("name", try opSymbol(prefix.operator))
        .addChild(AstNode("placeholder"))
    }
    if let infix = declarator.as(InfixOperatorDeclaratorSyntax.self) {
      return AstNode("operator_declaration")
        .addChild(AstNode("placeholder"))
        .addField("name", try opSymbol(infix.operator))
        .addChild(AstNode("placeholder"))
    }
    if let postfix = declarator.as(PostfixOperatorDeclaratorSyntax.self) {
      return AstNode("operator_declaration")
        .addChild(AstNode("placeholder"))
        .addField("name", try opSymbol(postfix.operator))
    }
    throw CorpusParseError("Not a declarator: \(declarator.kind)")
  }

  /// N_IdentLHS, N_PrefixLHS, N_InfixLHS, N_PostfixLHS (flat).
  private static func flatLHS(_ signature: Syntax, into parent: AstNode) throws {
    if let ident = signature.as(IdentifierLHSSyntax.self) {
      parent.addField("name", id(ident.name).alias("identifier_ref", "identifier"))
      for parameter in ident.parameterClause?.parameters ?? [] {
        parent.addField("parameter", try declarator(Syntax(parameter.declarator)))
      }
    } else if let prefix = signature.as(PrefixOperatorLHSSyntax.self) {
      parent.addField("name", try opSymbol(prefix.operator))
      parent.addField("parameter", AstNode("identifier"))
    } else if let infix = signature.as(InfixOperatorLHSSyntax.self) {
      parent.addField("parameter", AstNode("identifier"))
      parent.addField("name", try opSymbol(infix.operator))
      parent.addField("parameter", AstNode("identifier"))
    } else if let postfix = signature.as(PostfixOperatorLHSSyntax.self) {
      parent.addField("parameter", AstNode("identifier"))
      parent.addField("name", try opSymbol(postfix.operator))
    } else {
      throw CorpusParseError("Not a left-hand side: \(signature.kind)")
    }
  }

  /// N_OpArgs (flat).
  private static func flatArguments(_ arguments: ArgumentClauseSyntax, into parent: AstNode) throws {
    for argument in arguments.arguments {
      parent.addField("parameter", try translate(argument.value))
    }
  }

  /// N_IdPrefix.
  private static func idPrefix(_ elements: IdPrefixElementListSyntax) throws -> AstNode {
    let prefix = AstNode("subexpr_prefix")
    for element in elements {
      prefix.addChild(try idPrefixElement(element))
    }
    return prefix
  }

  /// N_IdPrefixElement.
  private static func idPrefixElement(_ element: IdPrefixElementSyntax) throws -> AstNode {
    guard let name = element.name else {
      // N_OpArgs: a positional selector `!(a, b)!`.
      guard let arguments = element.arguments else {
        throw CorpusParseError("Empty prefix element")
      }
      let args = AstNode("operator_args")
      for argument in arguments.arguments {
        args.addChild(try translate(argument.value))
      }
      return AstNode("subexpr_tree_nav").addChild(args)
    }
    if let nav = try structOp(name) {
      return AstNode("subexpr_tree_nav").addChild(nav)
    }
    switch name.rawTokenKind {
    case .identifier:
      let component = AstNode("subexpr_component")
      if let arguments = element.arguments {
        let op = AstNode("bound_op").addField("name", AstNode("identifier_ref"))
        try flatArguments(arguments, into: op)
        return component.addChild(op)
      }
      return component.addChild(AstNode("identifier_ref"))
    case .proofStepLabel:
      return proofStepRef()
    default:
      throw CorpusParseError("Unhandled prefix element \(name.text)")
    }
  }

  /// N_FieldVal, N_FieldSet and similar: one name.
  private static func identifierIntro(_ binder: SubsetOfExprSyntax.Binder) -> AstNode {
    switch binder {
    case .name: return AstNode("identifier")
    case .tuple(let tuple): return tupleOfIdentifiers(tuple)
    }
  }

  // MARK: Translation

  static func translate(_ node: some SyntaxProtocol) throws -> AstNode {
    try translate(Syntax(node))
  }

  static func translate(_ node: Syntax) throws -> AstNode {
    switch node.as(SyntaxEnum.self) {
    case .moduleDecl(let module):  // N_Module
      let result = AstNode("module")
      result.addChild(AstNode("header_line"))
      result.addField("name", AstNode("identifier"))
      result.addChild(AstNode("header_line"))
      if let extends = module.extendsClause {
        let extensions = AstNode("extends")
        for module in extends.modules {
          extensions.addChild(id(module.name))
        }
        result.addChild(extensions)
      }
      for unit in module.units {
        result.addChild(try translate(unit))
      }
      return result.addChild(AstNode("double_line"))

    case .separatorDecl:  // SEPARATOR
      return AstNode("single_line")

    case .constantDecl(let decl):  // N_ParamDeclaration
      let constants = AstNode("constant_declaration")
      for item in decl.items {
        constants.addChild(try declarator(Syntax(item.declarator)))
      }
      return constants

    case .variableDecl(let decl):  // N_VariableDeclaration
      let variables = AstNode("variable_declaration")
      decl.names.forEach { _ in variables.addChild(AstNode("identifier")) }
      return variables

    case .instanceDecl(let decl):  // N_Instance
      return wrapLocal(decl.localKeyword, try translate(decl.instantiation))

    case .instantiation(let instance):  // N_NonLocalInstance
      let result = AstNode("instance").addChild(id(instance.moduleName))
      for substitution in instance.withClause?.substitutions ?? [] {
        result.addChild(try translate(substitution))
      }
      return result

    case .moduleDefinitionDecl(let decl):  // N_ModuleDefinition
      let definition = AstNode("module_definition")
      try flatLHS(Syntax(decl.signature), into: definition)
      definition.addChild(AstNode("def_eq"))
      definition.addField("definition", try translate(decl.instantiation))
      return wrapLocal(decl.localKeyword, definition)

    case .substitution(let substitution):  // N_Substitution
      let result = AstNode("substitution")
      result.addChild(
        substitution.target.rawTokenKind == .identifier ? id(substitution.target) : try opSymbol(substitution.target)
      )
      result.addChild(AstNode("gets"))
      return result.addChild(try translate(substitution.replacement))

    case .operatorDecl(let decl):  // N_OperatorDefinition
      let definition = AstNode("operator_definition")
      try flatLHS(Syntax(decl.signature), into: definition)
      definition.addChild(AstNode("def_eq"))
      definition.addField("definition", try translate(decl.body))
      return wrapLocal(decl.localKeyword, definition)

    case .functionDecl(let decl):  // N_FunctionDefinition
      let function = AstNode("function_definition").addField("name", AstNode("identifier"))
      for bound in decl.bounds {
        function.addChild(try translate(bound))
      }
      function.addChild(AstNode("def_eq"))
      function.addField("definition", try translate(decl.body))
      return wrapLocal(decl.localKeyword, function)

    case .recursiveDecl(let decl):  // N_Recursive
      let recursive = AstNode("recursive_declaration")
      for item in decl.items {
        recursive.addChild(try declarator(Syntax(item.declarator)))
      }
      return recursive

    case .conjunctionExpr(let list):  // N_ConjList
      let result = AstNode("conj_list")
      for item in list.items {
        result.addChild(AstNode("conj_item").addChild(AstNode("bullet_conj")).addChild(try translate(item.expression)))
      }
      return result

    case .disjunctionExpr(let list):  // N_DisjList
      let result = AstNode("disj_list")
      for item in list.items {
        result.addChild(AstNode("disj_item").addChild(AstNode("bullet_disj")).addChild(try translate(item.expression)))
      }
      return result

    case .generalIdentifierExpr(let identifier):  // N_GeneralId
      guard let name = identifier.name else {
        // The last selector is positional.
        guard let last = identifier.prefixElements.last else {
          throw CorpusParseError("Empty identifier")
        }
        let prefix = AstNode("subexpr_prefix")
        for element in identifier.prefixElements.dropLast() {
          prefix.addChild(try idPrefixElement(element))
        }
        return AstNode("subexpression").addChild(prefix).addChild(try idPrefixElement(last))
      }
      if !identifier.prefixElements.isEmpty, let nav = try structOp(name) {
        return AstNode("subexpression")
          .addChild(try idPrefix(identifier.prefixElements))
          .addChild(AstNode("subexpr_tree_nav").addChild(nav))
      }
      let op = try translateName(name)
      if identifier.prefixElements.isEmpty {
        return op
      }
      return AstNode("prefixed_op")
        .addField("prefix", try idPrefix(identifier.prefixElements))
        .addField("op", op)

    case .operatorApplicationExpr(let application):  // N_OpApplication
      guard let name = application.callee.name else {
        throw CorpusParseError("Application without a name")
      }
      let nameOrSymbol = try translateName(name)
      let op: AstNode
      switch nameOrSymbol.kind {
      case "identifier_ref":
        op = AstNode("bound_op").addField("name", nameOrSymbol)
      case "prefix_op_symbol", "infix_op_symbol", "postfix_op_symbol":
        op = AstNode("bound_nonfix_op").addField("symbol", nameOrSymbol)
      default:
        throw CorpusParseError("Unhandled op case \(nameOrSymbol.kind)")
      }
      try flatArguments(application.arguments, into: op)
      if application.callee.prefixElements.isEmpty {
        return op
      }
      return AstNode("prefixed_op")
        .addField("prefix", try idPrefix(application.callee.prefixElements))
        .addField("op", op)

    case .operatorReferenceExpr(let reference):  // N_GenNonExpPrefixOp, N_GenInfixOp, N_GenPostfixOp
      return try opSymbol(reference.operator)

    case .prefixOperatorExpr(let expr):  // N_PrefixExpr
      return AstNode("bound_prefix_op")
        .addField("symbol", try prefixOpFromString(expr.operator.text))
        .addField("rhs", try translate(expr.operand))

    case .infixOperatorExpr(let expr):  // N_InfixExpr, N_Times
      return AstNode("bound_infix_op")
        .addField("lhs", try translate(expr.leftOperand))
        .addField("symbol", try infixOpFromString(expr.operator.text))
        .addField("rhs", try translate(expr.rightOperand))

    case .postfixOperatorExpr(let expr):  // N_PostfixExpr
      return AstNode("bound_postfix_op")
        .addField("lhs", try translate(expr.operand))
        .addField("symbol", try postfixOpFromString(expr.operator.text))

    case .numberLiteralExpr(let number):  // N_Number
      let image = number.literal.text
      if image.allSatisfy(\.isASCIIDigit) {
        return AstNode("nat_number")
      }
      let kinds: [Character: String] = ["b": "binary_number", "o": "octal_number", "h": "hex_number"]
      guard image.first == "\\", let format = image.dropFirst().first?.lowercased().first, let kind = kinds[format] else {
        throw CorpusParseError("Invalid number literal format \(image)")
      }
      return AstNode(kind).addChild(AstNode("format")).addChild(AstNode("value"))

    case .realLiteralExpr:  // N_Real
      return AstNode("real_number")

    case .stringLiteralExpr(let string):  // N_String
      // SANY's image holds the string's characters; the AST DSL records
      // escaped characters.
      let result = AstNode("string")
      var escaped = false
      for character in string.literal.text.dropFirst().dropLast() {
        if escaped {
          escaped = false
          result.addChild(AstNode("escape_char"))
        } else if character == "\\" {
          escaped = true
        } else if "'\n\r\t\u{0C}".contains(character) {
          result.addChild(AstNode("escape_char"))
        }
      }
      return result

    case .tupleExpr(let tuple):  // N_Tuple
      let result = AstNode("tuple_literal").addChild(AstNode("langle_bracket"))
      for element in tuple.elements {
        result.addChild(try translate(element.expression))
      }
      return result.addChild(AstNode("rangle_bracket"))

    case .setEnumerationExpr(let set):  // N_SetEnumerate
      let result = AstNode("finite_set_literal")
      for element in set.elements {
        result.addChild(try translate(element.expression))
      }
      return result

    case .subsetOfExpr(let filter):  // N_SubsetOf
      let bound = AstNode("quantifier_bound")
        .addField("intro", identifierIntro(filter.binder))
        .addChild(AstNode("set_in"))
        .addField("set", try translate(filter.domain))
      return AstNode("set_filter")
        .addField("generator", bound)
        .addField("filter", try translate(filter.predicate))

    case .setOfAllExpr(let map):  // N_SetOfAll
      let result = AstNode("set_map").addField("map", try translate(map.element))
      for bound in map.bounds {
        result.addField("generator", try translate(bound))
      }
      return result

    case .boundQuantifierExpr(let quantifier):  // N_BoundQuant
      let result = AstNode("bounded_quantification")
        .addField("quantifier", try quantifierSymbol(quantifier.quantifier))
      for bound in quantifier.bounds {
        result.addField("bound", try translate(bound))
      }
      return result.addField("expression", try translate(quantifier.body))

    case .unboundQuantifierExpr(let quantifier):  // N_UnboundQuant
      let result = AstNode("unbounded_quantification")
        .addField("quantifier", try quantifierSymbol(quantifier.quantifier))
      quantifier.names.forEach { _ in result.addField("intro", AstNode("identifier")) }
      return result.addField("expression", try translate(quantifier.body))

    case .chooseExpr(let choose):  // N_UnboundOrBoundChoose
      let result = AstNode("choose")
      switch choose.binder {
      case .name: result.addField("intro", AstNode("identifier"))
      case .tuple(let tuple): result.addField("intro", tupleOfIdentifiers(tuple))
      }
      if let bound = choose.bound {  // N_MaybeBound
        result.addChild(AstNode("set_in"))
        result.addField("set", try translate(bound.domain))
      }
      return result.addField("expression", try translate(choose.predicate))

    case .quantifierBound(let bound):  // N_QuantBound
      let result = AstNode("quantifier_bound")
      switch bound.binder {
      case .names(let names): names.forEach { _ in result.addField("intro", AstNode("identifier")) }
      case .tuple(let tuple): result.addField("intro", tupleOfIdentifiers(tuple))
      }
      result.addChild(AstNode("set_in"))
      return result.addField("set", try translate(bound.domain))

    case .identifierTuple(let tuple):  // N_IdentifierTuple
      return tupleOfIdentifiers(tuple)

    case .functionConstructorExpr(let function):  // N_FcnConst
      let result = AstNode("function_literal")
      for bound in function.bounds {
        result.addChild(try translate(bound))
      }
      return result.addChild(AstNode("all_map_to")).addChild(try translate(function.body))

    case .functionSetExpr(let set):  // N_SetOfFcns
      return AstNode("set_of_functions")
        .addChild(try translate(set.domain))
        .addChild(AstNode("maps_to"))
        .addChild(try translate(set.codomain))

    case .exceptExpr(let except):  // N_Except
      let result = AstNode("except").addField("expr_to_update", try translate(except.base))
      for update in except.updates {  // N_ExceptSpec
        let specifier = AstNode("except_update_specifier")
        for component in update.components {  // N_ExceptComponent
          if let index = component.as(ExceptIndexComponentSyntax.self) {
            let appl = AstNode("except_update_fn_appl")
            for argument in index.indices {
              appl.addChild(try translate(argument.expression))
            }
            specifier.addChild(appl)
          } else if let field = component.as(ExceptFieldComponentSyntax.self) {
            specifier.addChild(AstNode("except_update_record_field").addChild(id(field.field)))
          }
        }
        result.addChild(
          AstNode("except_update")
            .addField("update_specifier", specifier)
            .addField("new_val", try translate(update.value))
        )
      }
      return result

    case .recordConstructorExpr(let record):  // N_RcdConstructor
      let result = AstNode("record_literal")
      for field in record.fields {  // N_FieldVal
        result.addChild(AstNode("identifier")).addChild(AstNode("all_map_to")).addChild(try translate(field.value))
      }
      return result

    case .recordSetExpr(let record):  // N_SetOfRcds
      let result = AstNode("set_of_records")
      for field in record.fields {  // N_FieldSet
        result.addChild(AstNode("identifier")).addChild(try translate(field.domain))
      }
      return result

    case .recordFieldAccessExpr(let access):  // N_RecordComponent
      return AstNode("record_value").addChild(try translate(access.base)).addChild(id(access.field))

    case .ifExpr(let ite):  // N_IfThenElse
      return AstNode("if_then_else")
        .addField("if", try translate(ite.condition))
        .addField("then", try translate(ite.thenBody))
        .addField("else", try translate(ite.elseBody))

    case .caseExpr(let caseExpr):  // N_Case
      let result = AstNode("case")
      for (index, arm) in caseExpr.arms.enumerated() {
        if index > 0 {
          result.addChild(AstNode("case_box"))
        }
        result.addChild(try translate(arm))
      }
      return result

    case .caseArm(let arm):  // N_CaseArm
      return AstNode("case_arm")
        .addChild(try translate(arm.condition))
        .addChild(AstNode("case_arrow"))
        .addChild(try translate(arm.value))

    case .otherArm(let arm):  // N_OtherArm
      return AstNode("other_arm").addChild(AstNode("case_arrow")).addChild(try translate(arm.value))

    case .actionExpr(let action):  // N_ActionExpr
      if action.leftDelimiter.rawTokenKind == .leftSquare {
        let result = AstNode("step_expr_or_stutter")
        for element in action.actions {
          result.addChild(try translate(element.expression))
        }
        return result.addChild(try translate(action.subscript))
      }
      let result = AstNode("step_expr_no_stutter").addChild(AstNode("langle_bracket"))
      for element in action.actions {
        result.addChild(try translate(element.expression))
      }
      return result.addChild(AstNode("rangle_bracket_sub")).addChild(try translate(action.subscript))

    case .fairnessExpr(let fairness):  // N_FairnessExpr
      return AstNode("fairness").addChild(try translate(fairness.subscript)).addChild(try translate(fairness.action))

    case .letExpr(let letExpr):  // N_LetIn
      let result = AstNode("let_in")
      for definition in letExpr.definitions {  // N_LetDefinitions
        result.addField("definitions", try translate(definition))
      }
      return result.addField("expression", try translate(letExpr.body))

    case .parenExpr(let paren):  // N_ParenExpr
      return AstNode("parentheses").addChild(try translate(paren.expression))

    case .functionApplicationExpr(let application):  // N_FcnAppl
      let result = AstNode("function_evaluation").addChild(try translate(application.function))
      for argument in application.arguments {
        result.addChild(try translate(argument.expression))
      }
      return result

    case .assumptionDecl(let assumption):  // N_Assumption
      let result = AstNode("assumption")
      if assumption.nameClause != nil {
        result.addField("name", AstNode("identifier")).addChild(AstNode("def_eq"))
      }
      return result.addChild(try translate(assumption.body))

    case .lambdaExpr(let lambda):  // N_Lambda
      let result = AstNode("lambda")
      lambda.parameters.forEach { _ in result.addChild(AstNode("identifier")) }
      return result.addChild(try translate(lambda.body))

    case .theoremDecl(let theorem):  // N_Theorem
      let result = AstNode("theorem")
      if theorem.nameClause != nil {
        result.addField("name", AstNode("identifier")).addChild(AstNode("def_eq"))
      }
      result.addField("statement", try translate(theorem.body))
      if let proof = theorem.proof {
        result.addField("proof", try translate(proof))
      }
      return result

    case .terminalProof:  // N_TerminalProof: OBVIOUS, OMITTED
      return AstNode("terminal_proof")

    case .byProof(let proof):  // N_TerminalProof: BY
      return AstNode("terminal_proof").addChild(try useBody(proof.facts, proof.definitions))

    case .structuredProof(let proof):  // N_Proof
      let result = AstNode("non_terminal_proof")
      for (index, step) in proof.steps.enumerated() {
        if index == proof.steps.count - 1, case .qed = step.body {
          // The QED step, which the translation pulls up to this level.
          let qed = AstNode("qed_step").addChild(proofStepRef().alias("proof_step_ref", "proof_step_id"))
          if let stepProof = step.proof {
            qed.addChild(try translate(stepProof))
          }
          result.addChild(qed)
        } else {
          result.addChild(try translate(step))
        }
      }
      return result

    case .proofStep(let step):  // N_ProofStep
      let statement = try translate(step.body)
      if let proof = step.proof {
        statement.addChild(try translate(proof))
      }
      return AstNode("proof_step")
        .addChild(proofStepRef().alias("proof_step_ref", "proof_step_id"))
        .addChild(statement)

    case .defineStep(let step):  // N_DefStep
      let result = AstNode("definition_proof_step")
      for definition in step.definitions {
        result.addChild(try translate(definition))
      }
      return result

    case .haveStep(let step):  // N_HaveStep
      return AstNode("have_proof_step").addChild(try translate(step.expression))

    case .witnessStep(let step):  // N_WitnessStep
      let result = AstNode("witness_proof_step")
      for expression in step.expressions {
        result.addChild(try translate(expression.expression))
      }
      return result

    case .takeStep(let step):  // N_TakeStep
      return AstNode("take_proof_step").addChildren(try boundListOrIdentifierList(step.binders))

    case .assertStep(let step):  // N_AssertStep
      return AstNode("suffices_proof_step").addChild(try translate(step.assertion))

    case .caseStep(let step):  // N_CaseStep
      return AstNode("case_proof_step").addChild(try translate(step.expression))

    case .pickStep(let step):  // N_PickStep
      let binders: TakeStepSyntax.Binders
      switch step.binders {
      case .bounds(let bounds): binders = .bounds(bounds)
      case .names(let names): binders = .names(names)
      }
      return AstNode("pick_proof_step")
        .addChildren(try boundListOrIdentifierList(binders))
        .addChild(try translate(step.predicate))

    case .useOrHideDecl(let decl):  // N_UseOrHide
      return AstNode("use_or_hide").addChild(try useBody(decl.facts, decl.definitions))

    case .assumeProve(let assumeProve):  // N_AssumeProve
      let result = AstNode("assume_prove")
      for hypothesis in assumeProve.hypotheses {
        switch hypothesis.hypothesis {
        case .labeledAssumeProve(let labeled):
          result.addField(
            "assumption",
            AstNode("inner_assume_prove")
              .addChild(AstNode("identifier"))
              .addChild(AstNode("label_as"))
              .addChild(try translate(labeled.assumeProve))
          )
        case .assumeProve(let inner):
          result.addField("assumption", try translate(inner))
        case .newSymbol(let symbol):
          result.addField("assumption", try translate(symbol))
        case .expression(let expression):
          result.addField("assumption", try translate(expression))
        }
      }
      return result.addField("conclusion", try translate(assumeProve.conclusion))

    case .labeledAssumeProve(let labeled):  // N_Label around N_AssumeProve
      return AstNode("label")
        .addField("name", AstNode("identifier"))
        .addChild(AstNode("label_as"))
        .addField("expression", try translate(labeled.assumeProve))

    case .newSymbol(let symbol):  // N_NewSymb
      let result = AstNode("new")
      if symbol.levelSpecifier != nil {
        result.addChild(AstNode("statement_level"))
      }
      result.addChild(try declarator(Syntax(symbol.declarator)))
      if let bound = symbol.bound {
        result.addChild(AstNode("set_in")).addChild(try translate(bound.domain))
      }
      return result

    case .labelExpr(let label):  // N_Label
      let result = AstNode("label").addField("name", AstNode("identifier"))
      if case .application(let application) = label.label {
        try flatArguments(application.arguments, into: result)
      }
      return result.addChild(AstNode("label_as")).addField("expression", try translate(label.body))

    default:
      throw CorpusParseError("Unhandled conversion from kind \(node.kind)")
    }
  }

  /// EXISTS, FORALL, T_EXISTS, T_FORALL.
  private static func quantifierSymbol(_ token: TokenSyntax) throws -> AstNode {
    switch token.rawTokenKind {
    case .existentialQuantifier: return AstNode("exists")
    case .universalQuantifier: return AstNode("forall")
    case .temporalExistentialQuantifier: return AstNode("temporal_exists")
    case .temporalUniversalQuantifier: return AstNode("temporal_forall")
    default: throw CorpusParseError("Not a quantifier: \(token.text)")
    }
  }
}

private extension Character {
  var isASCIIDigit: Bool { ("0"..."9").contains(self) }
}
