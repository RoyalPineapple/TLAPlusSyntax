//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2014 - 2024 Apple Inc. and the Swift project authors
// Licensed under Apache License v2.0 with Runtime Library Exception
//
// See https://swift.org/LICENSE.txt for license information
// See https://swift.org/CONTRIBUTORS.txt for the list of Swift project authors
//
// Adapted for TLAPlusSyntax: the nodes follow the productions of pcal's
// ParseAlgorithm.java and the classes of pcal/AST.java at tlaplus 5e4bb0c
// (MIT License, LICENSES/TLAPlus.txt).
//
//===----------------------------------------------------------------------===//

/// PlusCal: the algorithm language of pcal.trans, written in a comment of a
/// TLA+ module. Node names follow pcal's AST (AST.java) and the PlusCal
/// manual; `pcal:` in the documentation names the ParseAlgorithm method that
/// parses the construct. Both the p-syntax (`begin`/`end`) and the c-syntax
/// (braces) parse into the same nodes, with the tokens of the other syntax
/// absent.
public let PLUSCAL_NODES: [Node] = [
  Node(
    kind: .stmt,
    base: .syntax,
    nameForDiagnostics: "statement",
    documentation: "A PlusCal statement. pcal: GetStmt.",
    parserFunction: "parseStatement",
  ),

  Node(
    kind: .missingStmt,
    base: .stmt,
    nameForDiagnostics: "statement",
    documentation: "In case the source code is missing a statement, this node stands in place of the missing statement.",
    traits: ["MissingNode"],
    children: [
      Child(
        name: "placeholder",
        kind: .token(choices: [.token(.identifier)]),
        documentation: "A placeholder that can be inserted into the source code to represent the missing statement."
      ),
    ]
  ),

  Node(
    kind: .algorithm,
    base: .syntax,
    nameForDiagnostics: "algorithm",
    documentation: "A PlusCal algorithm, from `--algorithm` or `--fair algorithm` to its end. pcal: getAlgorithm; AST.Uniprocess or AST.Multiprocess.",
    parserFunction: "parseAlgorithm",
    children: [
      Child(
        name: "dashes",
        kind: .token(choices: [.token(.infixOperator)]),
        documentation: "The `--` that starts the algorithm."
      ),
      Child(
        name: "fairKeyword",
        kind: .token(choices: [.keyword(.fair)]),
        documentation: "`fair` in `--fair algorithm`.",
        isOptional: true
      ),
      Child(
        name: "algorithmKeyword",
        kind: .token(choices: [.keyword(.algorithm)])
      ),
      Child(
        name: "name",
        kind: .token(choices: [.token(.identifier)])
      ),
      Child(
        name: "leftBrace",
        kind: .token(choices: [.token(.leftBrace)]),
        documentation: "The c-syntax opening brace.",
        isOptional: true
      ),
      Child(
        name: "variables",
        kind: .node(kind: .algorithmVariables),
        isOptional: true
      ),
      Child(
        name: "define",
        kind: .node(kind: .defineBlock),
        isOptional: true
      ),
      Child(
        name: "macros",
        kind: .collection(kind: .macroDeclList, collectionElementName: "Macro", defaultsToEmpty: true)
      ),
      Child(
        name: "procedures",
        kind: .collection(kind: .procedureDeclList, collectionElementName: "Procedure", defaultsToEmpty: true)
      ),
      Child(
        name: "processes",
        kind: .collection(kind: .processDeclList, collectionElementName: "Process", defaultsToEmpty: true),
        documentation: "The processes of a multiprocess algorithm."
      ),
      Child(
        name: "body",
        kind: .node(kind: .algorithmBody),
        documentation: "The body of a uniprocess algorithm.",
        isOptional: true
      ),
      Child(
        name: "endKeyword",
        kind: .token(choices: [.keyword(.end)]),
        documentation: "The `end` of `end algorithm` in the p-syntax.",
        isOptional: true
      ),
      Child(
        name: "endAlgorithmKeyword",
        kind: .token(choices: [.keyword(.algorithm)]),
        isOptional: true
      ),
      Child(
        name: "rightBrace",
        kind: .token(choices: [.token(.rightBrace)]),
        documentation: "The c-syntax closing brace.",
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .algorithmBody,
    base: .syntax,
    nameForDiagnostics: "algorithm body",
    documentation: "The statements of a uniprocess algorithm.",
    traits: ["WithStatements"],
    children: [
      Child(
        name: "fairKeyword",
        kind: .token(choices: [.keyword(.fair)]),
        documentation: "The optional `fair` before a uniprocess body in PlusCal 1.5.",
        isOptional: true
      ),
      Child(
        name: "fairnessPlus",
        kind: .token(choices: [.token(.infixOperator), .token(.prefixOperator)]),
        documentation: "The optional `+` after the PlusCal 1.5 body modifier.",
        isOptional: true
      ),
      Child(
        name: "bodyStart",
        kind: .token(choices: [.keyword(.begin), .token(.leftBrace)])
      ),
      Child(
        name: "statements",
        kind: .collection(kind: .stmtList, collectionElementName: "Statement", defaultsToEmpty: true)
      ),
      Child(
        name: "rightBrace",
        kind: .token(choices: [.token(.rightBrace)]),
        documentation: "The c-syntax closing brace; in the p-syntax the algorithm's `end algorithm` ends the body.",
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .algorithmVariables,
    base: .syntax,
    nameForDiagnostics: "variable declarations",
    documentation: "`variable` or `variables` and the declared variables. pcal: GetVarDecls, GetPVarDecls.",
    children: [
      Child(
        name: "variablesSpecifier",
        kind: .token(choices: [.keyword(.variable), .keyword(.variables)])
      ),
      Child(
        name: "variables",
        kind: .collection(kind: .algorithmVariableList, collectionElementName: "Variable")
      ),
    ]
  ),

  Node(
    kind: .algorithmVariableList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "The variables of a declaration.",
    elementChoices: [.algorithmVariable]
  ),

  Node(
    kind: .algorithmVariable,
    base: .syntax,
    nameForDiagnostics: "variable declaration",
    documentation: "A variable and its optional initial value. pcal: GetVarDecl, GetPVarDecl; AST.VarDecl, AST.PVarDecl.",
    children: [
      Child(
        name: "name",
        kind: .token(choices: [.token(.identifier)])
      ),
      Child(
        name: "binder",
        kind: .token(choices: [.token(.infixOperator)]),
        documentation: "`=` or `\\in`.",
        isOptional: true
      ),
      Child(
        name: "initialValue",
        kind: .node(kind: .expr),
        isOptional: true
      ),
      Child(
        name: "separator",
        kind: .token(choices: [.token(.comma), .token(.semicolon)]),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .defineBlock,
    base: .syntax,
    nameForDiagnostics: "define block",
    documentation: "`define` and TLA+ definitions. pcal: getAlgorithm with GetDefineExpr.",
    children: [
      Child(
        name: "defineKeyword",
        kind: .token(choices: [.keyword(.define)])
      ),
      Child(
        name: "leftBrace",
        kind: .token(choices: [.token(.leftBrace)]),
        isOptional: true
      ),
      Child(
        name: "definitions",
        kind: .collection(kind: .unitList, collectionElementName: "Definition", defaultsToEmpty: true)
      ),
      Child(
        name: "rightBrace",
        kind: .token(choices: [.token(.rightBrace)]),
        isOptional: true
      ),
      Child(
        name: "endKeyword",
        kind: .token(choices: [.keyword(.end)]),
        isOptional: true
      ),
      Child(
        name: "endDefineKeyword",
        kind: .token(choices: [.keyword(.define)]),
        isOptional: true
      ),
      Child(
        name: "semicolon",
        kind: .token(choices: [.token(.semicolon)]),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .macroDeclList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "The macros of an algorithm.",
    elementChoices: [.macroDecl]
  ),

  Node(
    kind: .macroDecl,
    base: .syntax,
    nameForDiagnostics: "macro",
    documentation: "A macro. pcal: GetMacro; AST.Macro.",
    traits: ["NamedDecl", "Parenthesized", "WithStatements"],
    children: [
      Child(
        name: "macroKeyword",
        kind: .token(choices: [.keyword(.macro)])
      ),
      Child(
        name: "name",
        kind: .token(choices: [.token(.identifier)])
      ),
      Child(
        name: "leftParen",
        kind: .token(choices: [.token(.leftParen)])
      ),
      Child(
        name: "parameters",
        kind: .collection(kind: .nameList, collectionElementName: "Parameter", defaultsToEmpty: true)
      ),
      Child(
        name: "rightParen",
        kind: .token(choices: [.token(.rightParen)])
      ),
      Child(
        name: "bodyStart",
        kind: .token(choices: [.keyword(.begin), .token(.leftBrace)]),
        documentation: "`begin` in the p-syntax, `{` in the c-syntax."
      ),
      Child(
        name: "statements",
        kind: .collection(kind: .stmtList, collectionElementName: "Statement", defaultsToEmpty: true)
      ),
      Child(
        name: "bodyEnd",
        kind: .token(choices: [.keyword(.end), .token(.rightBrace)]),
        documentation: "`end` in the p-syntax, `}` in the c-syntax."
      ),
      Child(
        name: "endMacroKeyword",
        kind: .token(choices: [.keyword(.macro)]),
        documentation: "The `macro` of `end macro` in the p-syntax.",
        isOptional: true
      ),
      Child(
        name: "semicolon",
        kind: .token(choices: [.token(.semicolon)]),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .procedureDeclList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "The procedures of an algorithm.",
    elementChoices: [.procedureDecl]
  ),

  Node(
    kind: .procedureDecl,
    base: .syntax,
    nameForDiagnostics: "procedure",
    documentation: "A procedure. pcal: GetProcedure; AST.Procedure.",
    traits: ["NamedDecl", "Parenthesized", "WithStatements"],
    children: [
      Child(
        name: "procedureKeyword",
        kind: .token(choices: [.keyword(.procedure)])
      ),
      Child(
        name: "name",
        kind: .token(choices: [.token(.identifier)])
      ),
      Child(
        name: "leftParen",
        kind: .token(choices: [.token(.leftParen)])
      ),
      Child(
        name: "parameters",
        kind: .collection(kind: .procedureParameterList, collectionElementName: "Parameter", defaultsToEmpty: true)
      ),
      Child(
        name: "rightParen",
        kind: .token(choices: [.token(.rightParen)])
      ),
      Child(
        name: "variables",
        kind: .node(kind: .algorithmVariables),
        isOptional: true
      ),
      Child(
        name: "bodyStart",
        kind: .token(choices: [.keyword(.begin), .token(.leftBrace)]),
        documentation: "`begin` in the p-syntax, `{` in the c-syntax."
      ),
      Child(
        name: "statements",
        kind: .collection(kind: .stmtList, collectionElementName: "Statement", defaultsToEmpty: true)
      ),
      Child(
        name: "bodyEnd",
        kind: .token(choices: [.keyword(.end), .token(.rightBrace)]),
        documentation: "`end` in the p-syntax, `}` in the c-syntax."
      ),
      Child(
        name: "endProcedureKeyword",
        kind: .token(choices: [.keyword(.procedure)]),
        documentation: "The `procedure` of `end procedure` in the p-syntax.",
        isOptional: true
      ),
      Child(
        name: "semicolon",
        kind: .token(choices: [.token(.semicolon)]),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .procedureParameterList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "The parameters of a procedure.",
    elementChoices: [.procedureParameter]
  ),

  Node(
    kind: .procedureParameter,
    base: .syntax,
    nameForDiagnostics: "parameter",
    documentation: "A procedure parameter and its optional initial value. pcal: GetPVarDecl; AST.PVarDecl.",
    parserFunction: "parseProcedureParameter",
    traits: ["WithTrailingComma"],
    children: [
      Child(
        name: "name",
        kind: .token(choices: [.token(.identifier)])
      ),
      Child(
        name: "equal",
        kind: .token(choices: [.token(.infixOperator)]),
        isOptional: true
      ),
      Child(
        name: "initialValue",
        kind: .node(kind: .expr),
        isOptional: true
      ),
      Child(
        name: "trailingComma",
        kind: .token(choices: [.token(.comma)]),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .processDeclList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "The processes of a multiprocess algorithm.",
    elementChoices: [.processDecl]
  ),

  Node(
    kind: .processDecl,
    base: .syntax,
    nameForDiagnostics: "process",
    documentation: "A process or a set of processes. pcal: GetProcess; AST.Process.",
    traits: ["NamedDecl", "WithStatements"],
    children: [
      Child(
        name: "fairKeyword",
        kind: .token(choices: [.keyword(.fair)]),
        isOptional: true
      ),
      Child(
        name: "fairnessPlus",
        kind: .token(choices: [.token(.infixOperator), .token(.prefixOperator)]),
        documentation: "The `+` of `fair+`, strong fairness.",
        isOptional: true
      ),
      Child(
        name: "processKeyword",
        kind: .token(choices: [.keyword(.process)])
      ),
      Child(
        name: "leftParen",
        kind: .token(choices: [.token(.leftParen)]),
        isOptional: true
      ),
      Child(
        name: "name",
        kind: .token(choices: [.token(.identifier)])
      ),
      Child(
        name: "binder",
        kind: .token(choices: [.token(.infixOperator)]),
        documentation: "`=` or `\\in`."
      ),
      Child(
        name: "value",
        kind: .node(kind: .expr),
        documentation: "The process identifier, or the set of identifiers after `\\in`."
      ),
      Child(
        name: "rightParen",
        kind: .token(choices: [.token(.rightParen)]),
        isOptional: true
      ),
      Child(
        name: "variables",
        kind: .node(kind: .algorithmVariables),
        isOptional: true
      ),
      Child(
        name: "bodyStart",
        kind: .token(choices: [.keyword(.begin), .token(.leftBrace)]),
        documentation: "`begin` in the p-syntax, `{` in the c-syntax."
      ),
      Child(
        name: "statements",
        kind: .collection(kind: .stmtList, collectionElementName: "Statement", defaultsToEmpty: true)
      ),
      Child(
        name: "bodyEnd",
        kind: .token(choices: [.keyword(.end), .token(.rightBrace)]),
        documentation: "`end` in the p-syntax, `}` in the c-syntax."
      ),
      Child(
        name: "endProcessKeyword",
        kind: .token(choices: [.keyword(.process)]),
        documentation: "The `process` of `end process` in the p-syntax.",
        isOptional: true
      ),
      Child(
        name: "semicolon",
        kind: .token(choices: [.token(.semicolon)]),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .stmtList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "A sequence of statements. pcal: GetStmtSeq.",
    elementChoices: [.stmt]
  ),

  Node(
    kind: .labeledStmt,
    base: .stmt,
    nameForDiagnostics: "labeled statement",
    documentation: "A statement with a label. pcal: GetLabel.",
    children: [
      Child(
        name: "label",
        kind: .token(choices: [.token(.identifier)])
      ),
      Child(
        name: "colon",
        kind: .token(choices: [.token(.colon)])
      ),
      Child(
        name: "fairness",
        kind: .token(choices: [.token(.infixOperator), .token(.prefixOperator)]),
        documentation: "`+` or `-`: the label's action is strongly fair, or not fair.",
        isOptional: true
      ),
      Child(
        name: "statement",
        kind: .node(kind: .stmt)
      ),
    ]
  ),

  Node(
    kind: .blockStmt,
    base: .stmt,
    nameForDiagnostics: "statement sequence",
    documentation: "A braced sequence of statements in the c-syntax. pcal: GetCStmtSeq.",
    parserFunction: "parseStandaloneBlockStatement",
    traits: ["Braced", "WithStatements"],
    children: [
      Child(
        name: "leftBrace",
        kind: .token(choices: [.token(.leftBrace)])
      ),
      Child(
        name: "statements",
        kind: .collection(kind: .stmtList, collectionElementName: "Statement", defaultsToEmpty: true)
      ),
      Child(
        name: "rightBrace",
        kind: .token(choices: [.token(.rightBrace)])
      ),
      Child(
        name: "semicolon",
        kind: .token(choices: [.token(.semicolon)]),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .assignmentStmt,
    base: .stmt,
    nameForDiagnostics: "assignment",
    documentation: "One or more simultaneous assignments. pcal: GetAssign; AST.Assign.",
    children: [
      Child(
        name: "assignments",
        kind: .collection(kind: .singleAssignmentList, collectionElementName: "Assignment")
      ),
      Child(
        name: "semicolon",
        kind: .token(choices: [.token(.semicolon)]),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .singleAssignmentList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "The assignments of an assignment statement, separated by `||`.",
    elementChoices: [.singleAssignment]
  ),

  Node(
    kind: .singleAssignment,
    base: .syntax,
    nameForDiagnostics: "assignment",
    documentation: "An assignment to a variable or a part of it. pcal: GetSingleAssign, GetLhs; AST.SingleAssign, AST.Lhs.",
    children: [
      Child(
        name: "variable",
        kind: .token(choices: [.token(.identifier)])
      ),
      Child(
        name: "selectors",
        kind: .collection(kind: .assignmentSelectorList, collectionElementName: "Selector", defaultsToEmpty: true)
      ),
      Child(
        name: "colonEquals",
        kind: .token(choices: [.token(.colonEquals)])
      ),
      Child(
        name: "value",
        kind: .node(kind: .expr)
      ),
      Child(
        name: "trailingBar",
        kind: .token(choices: [.token(.doubleBar)]),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .assignmentSelectorList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "The subscripts and fields after an assigned variable.",
    elementChoices: [.indexSelector, .fieldSelector]
  ),

  Node(
    kind: .indexSelector,
    base: .syntax,
    nameForDiagnostics: "subscript",
    documentation: "`[e, ...]` after an assigned variable.",
    children: [
      Child(
        name: "leftSquare",
        kind: .token(choices: [.token(.leftSquare)])
      ),
      Child(
        name: "indices",
        kind: .collection(kind: .exprList, collectionElementName: "Index")
      ),
      Child(
        name: "rightSquare",
        kind: .token(choices: [.token(.rightSquare)])
      ),
    ]
  ),

  Node(
    kind: .fieldSelector,
    base: .syntax,
    nameForDiagnostics: "field",
    documentation: "`.field` after an assigned variable.",
    children: [
      Child(
        name: "period",
        kind: .token(choices: [.token(.period)])
      ),
      Child(
        name: "field",
        kind: .token(choices: [.token(.identifier)])
      ),
    ]
  ),

  Node(
    kind: .ifStmt,
    base: .stmt,
    nameForDiagnostics: "if statement",
    documentation: "`if` or `elsif`. pcal: GetIf; AST.LabelIf.",
    traits: ["WithStatements"],
    children: [
      Child(
        name: "ifSpecifier",
        kind: .token(choices: [.keyword(.if), .keyword(.elsif)])
      ),
      Child(
        name: "leftParen",
        kind: .token(choices: [.token(.leftParen)]),
        isOptional: true
      ),
      Child(
        name: "condition",
        kind: .node(kind: .expr)
      ),
      Child(
        name: "rightParen",
        kind: .token(choices: [.token(.rightParen)]),
        isOptional: true
      ),
      Child(
        name: "thenKeyword",
        kind: .token(choices: [.keyword(.then)]),
        isOptional: true
      ),
      Child(
        name: "statements",
        kind: .collection(kind: .stmtList, collectionElementName: "Statement")
      ),
      Child(
        name: "elseBody",
        kind: .nodeChoices(choices: [
          Child(
            name: "else",
            kind: .node(kind: .elseClause)
          ),
          Child(
            name: "elsif",
            kind: .node(kind: .ifStmt)
          ),
        ]),
        isOptional: true
      ),
      Child(
        name: "endKeyword",
        kind: .token(choices: [.keyword(.end)]),
        isOptional: true
      ),
      Child(
        name: "endIfKeyword",
        kind: .token(choices: [.keyword(.if)]),
        isOptional: true
      ),
      Child(
        name: "semicolon",
        kind: .token(choices: [.token(.semicolon)]),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .elseClause,
    base: .syntax,
    nameForDiagnostics: "else clause",
    documentation: "`else` and its statements.",
    traits: ["WithStatements"],
    children: [
      Child(
        name: "elseKeyword",
        kind: .token(choices: [.keyword(.else)])
      ),
      Child(
        name: "statements",
        kind: .collection(kind: .stmtList, collectionElementName: "Statement")
      ),
    ]
  ),

  Node(
    kind: .eitherStmt,
    base: .stmt,
    nameForDiagnostics: "either statement",
    documentation: "`either` with its `or` clauses. pcal: GetEither; AST.LabelEither.",
    traits: ["WithStatements"],
    children: [
      Child(
        name: "eitherKeyword",
        kind: .token(choices: [.keyword(.either)])
      ),
      Child(
        name: "statements",
        kind: .collection(kind: .stmtList, collectionElementName: "Statement")
      ),
      Child(
        name: "orClauses",
        kind: .collection(kind: .orClauseList, collectionElementName: "Clause")
      ),
      Child(
        name: "endKeyword",
        kind: .token(choices: [.keyword(.end)]),
        isOptional: true
      ),
      Child(
        name: "endEitherKeyword",
        kind: .token(choices: [.keyword(.either)]),
        isOptional: true
      ),
      Child(
        name: "semicolon",
        kind: .token(choices: [.token(.semicolon)]),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .orClauseList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "The `or` clauses of an `either` statement.",
    elementChoices: [.orClause]
  ),

  Node(
    kind: .orClause,
    base: .syntax,
    nameForDiagnostics: "or clause",
    documentation: "`or` and its statements. pcal: AST.Clause.",
    traits: ["WithStatements"],
    children: [
      Child(
        name: "orKeyword",
        kind: .token(choices: [.keyword(.or)])
      ),
      Child(
        name: "statements",
        kind: .collection(kind: .stmtList, collectionElementName: "Statement")
      ),
    ]
  ),

  Node(
    kind: .withStmt,
    base: .stmt,
    nameForDiagnostics: "with statement",
    documentation: "`with`. pcal: GetWith; AST.With.",
    traits: ["WithStatements"],
    children: [
      Child(
        name: "withKeyword",
        kind: .token(choices: [.keyword(.with)])
      ),
      Child(
        name: "leftParen",
        kind: .token(choices: [.token(.leftParen)]),
        isOptional: true
      ),
      Child(
        name: "bindings",
        kind: .collection(kind: .withBindingList, collectionElementName: "Binding")
      ),
      Child(
        name: "rightParen",
        kind: .token(choices: [.token(.rightParen)]),
        isOptional: true
      ),
      Child(
        name: "doKeyword",
        kind: .token(choices: [.keyword(.do)]),
        isOptional: true
      ),
      Child(
        name: "statements",
        kind: .collection(kind: .stmtList, collectionElementName: "Statement")
      ),
      Child(
        name: "endKeyword",
        kind: .token(choices: [.keyword(.end)]),
        isOptional: true
      ),
      Child(
        name: "endWithKeyword",
        kind: .token(choices: [.keyword(.with)]),
        isOptional: true
      ),
      Child(
        name: "semicolon",
        kind: .token(choices: [.token(.semicolon)]),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .withBindingList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "The bindings of a `with` statement.",
    elementChoices: [.withBinding]
  ),

  Node(
    kind: .withBinding,
    base: .syntax,
    nameForDiagnostics: "binding",
    documentation: "`x = e` or `x \\in S` in a `with` statement.",
    children: [
      Child(
        name: "name",
        kind: .token(choices: [.token(.identifier)])
      ),
      Child(
        name: "binder",
        kind: .token(choices: [.token(.infixOperator)]),
        documentation: "`=` or `\\in`."
      ),
      Child(
        name: "value",
        kind: .node(kind: .expr)
      ),
      Child(
        name: "separator",
        kind: .token(choices: [.token(.comma), .token(.semicolon)]),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .whileStmt,
    base: .stmt,
    nameForDiagnostics: "while statement",
    documentation: "`while`. pcal: GetWhile; AST.While.",
    traits: ["WithStatements"],
    children: [
      Child(
        name: "whileKeyword",
        kind: .token(choices: [.keyword(.while)])
      ),
      Child(
        name: "leftParen",
        kind: .token(choices: [.token(.leftParen)]),
        isOptional: true
      ),
      Child(
        name: "condition",
        kind: .node(kind: .expr)
      ),
      Child(
        name: "rightParen",
        kind: .token(choices: [.token(.rightParen)]),
        isOptional: true
      ),
      Child(
        name: "doKeyword",
        kind: .token(choices: [.keyword(.do)]),
        isOptional: true
      ),
      Child(
        name: "statements",
        kind: .collection(kind: .stmtList, collectionElementName: "Statement")
      ),
      Child(
        name: "endKeyword",
        kind: .token(choices: [.keyword(.end)]),
        isOptional: true
      ),
      Child(
        name: "endWhileKeyword",
        kind: .token(choices: [.keyword(.while)]),
        isOptional: true
      ),
      Child(
        name: "semicolon",
        kind: .token(choices: [.token(.semicolon)]),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .awaitStmt,
    base: .stmt,
    nameForDiagnostics: "await statement",
    documentation: "`await` or `when`. pcal: GetWhen; AST.When.",
    children: [
      Child(
        name: "awaitSpecifier",
        kind: .token(choices: [.keyword(.await), .keyword(.when)])
      ),
      Child(
        name: "condition",
        kind: .node(kind: .expr)
      ),
      Child(
        name: "semicolon",
        kind: .token(choices: [.token(.semicolon)]),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .printStmt,
    base: .stmt,
    nameForDiagnostics: "print statement",
    documentation: "`print`. pcal: GetPrintS; AST.PrintS.",
    children: [
      Child(
        name: "printKeyword",
        kind: .token(choices: [.keyword(.print)])
      ),
      Child(
        name: "value",
        kind: .node(kind: .expr)
      ),
      Child(
        name: "semicolon",
        kind: .token(choices: [.token(.semicolon)]),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .assertStmt,
    base: .stmt,
    nameForDiagnostics: "assert statement",
    documentation: "`assert`. pcal: GetAssert; AST.Assert.",
    children: [
      Child(
        name: "assertKeyword",
        kind: .token(choices: [.keyword(.assert)])
      ),
      Child(
        name: "condition",
        kind: .node(kind: .expr)
      ),
      Child(
        name: "semicolon",
        kind: .token(choices: [.token(.semicolon)]),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .skipStmt,
    base: .stmt,
    nameForDiagnostics: "skip statement",
    documentation: "`skip`. pcal: GetSkip; AST.Skip.",
    children: [
      Child(
        name: "skipKeyword",
        kind: .token(choices: [.keyword(.skip)])
      ),
      Child(
        name: "semicolon",
        kind: .token(choices: [.token(.semicolon)]),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .callStmt,
    base: .stmt,
    nameForDiagnostics: "call statement",
    documentation: "`call`. A `return` or `goto` right after it makes pcal's AST.CallReturn or AST.CallGoto. pcal: GetCall.",
    traits: ["Parenthesized"],
    children: [
      Child(
        name: "callKeyword",
        kind: .token(choices: [.keyword(.call)])
      ),
      Child(
        name: "procedure",
        kind: .token(choices: [.token(.identifier)])
      ),
      Child(
        name: "leftParen",
        kind: .token(choices: [.token(.leftParen)])
      ),
      Child(
        name: "arguments",
        kind: .collection(kind: .exprList, collectionElementName: "Argument", defaultsToEmpty: true)
      ),
      Child(
        name: "rightParen",
        kind: .token(choices: [.token(.rightParen)])
      ),
      Child(
        name: "semicolon",
        kind: .token(choices: [.token(.semicolon)]),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .returnStmt,
    base: .stmt,
    nameForDiagnostics: "return statement",
    documentation: "`return`. pcal: GetReturn; AST.Return.",
    children: [
      Child(
        name: "returnKeyword",
        kind: .token(choices: [.keyword(.return)])
      ),
      Child(
        name: "semicolon",
        kind: .token(choices: [.token(.semicolon)]),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .gotoStmt,
    base: .stmt,
    nameForDiagnostics: "goto statement",
    documentation: "`goto`. pcal: GetGoto; AST.Goto.",
    children: [
      Child(
        name: "gotoKeyword",
        kind: .token(choices: [.keyword(.goto)])
      ),
      Child(
        name: "label",
        kind: .token(choices: [.token(.identifier)])
      ),
      Child(
        name: "semicolon",
        kind: .token(choices: [.token(.semicolon)]),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .macroCallStmt,
    base: .stmt,
    nameForDiagnostics: "macro call",
    documentation: "A call of a macro. pcal: GetMacroCall; AST.MacroCall.",
    traits: ["Parenthesized"],
    children: [
      Child(
        name: "macro",
        kind: .token(choices: [.token(.identifier)])
      ),
      Child(
        name: "leftParen",
        kind: .token(choices: [.token(.leftParen)])
      ),
      Child(
        name: "arguments",
        kind: .collection(kind: .exprList, collectionElementName: "Argument", defaultsToEmpty: true)
      ),
      Child(
        name: "rightParen",
        kind: .token(choices: [.token(.rightParen)])
      ),
      Child(
        name: "semicolon",
        kind: .token(choices: [.token(.semicolon)]),
        isOptional: true
      ),
    ]
  ),
]
