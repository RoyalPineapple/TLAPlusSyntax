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
// Adapted for TLAPlusSyntax: the nodes follow the productions of SANY's
// tla+.jj and the node kinds of tla2sany/st/SyntaxTreeConstants.java at
// tlaplus 5e4bb0c (MIT License, LICENSES/TLAPlus.txt).
//
//===----------------------------------------------------------------------===//

public let DECL_NODES: [Node] = [
  Node(
    kind: .moduleDecl,
    base: .decl,
    nameForDiagnostics: "module",
    documentation: "SANY: N_Module.",
    children: [
      Child(
        name: "header",
        kind: .node(kind: .moduleHeader)
      ),
      Child(
        name: "extendsClause",
        kind: .node(kind: .extendsClause),
        isOptional: true
      ),
      Child(
        name: "units",
        kind: .collection(kind: .unitList, collectionElementName: "Unit", defaultsToEmpty: true)
      ),
      Child(
        name: "moduleEnd",
        kind: .token(choices: [.token(.moduleEnd)])
      ),
    ]
  ),

  Node(
    kind: .moduleHeader,
    base: .syntax,
    nameForDiagnostics: "module header",
    documentation: "SANY: N_BeginModule. SANY lexes `---- MODULE` as one token; this node keeps the dashes and keyword apart.",
    children: [
      Child(
        name: "openingDashes",
        kind: .token(choices: [.token(.separator)])
      ),
      Child(
        name: "moduleKeyword",
        kind: .token(choices: [.keyword(.MODULE)])
      ),
      Child(
        name: "name",
        kind: .token(choices: [.token(.identifier)])
      ),
      Child(
        name: "closingDashes",
        kind: .token(choices: [.token(.separator)])
      ),
    ]
  ),

  Node(
    kind: .extendsClause,
    base: .syntax,
    nameForDiagnostics: "EXTENDS clause",
    documentation: "SANY: N_Extends.",
    children: [
      Child(
        name: "extendsKeyword",
        kind: .token(choices: [.keyword(.EXTENDS)])
      ),
      Child(
        name: "modules",
        kind: .collection(kind: .moduleNameList, collectionElementName: "Module")
      ),
    ]
  ),

  Node(
    kind: .moduleName,
    base: .syntax,
    nameForDiagnostics: nil,
    documentation: "A module named in an EXTENDS clause.",
    traits: ["WithTrailingComma"],
    children: [
      Child(
        name: "name",
        kind: .token(choices: [.token(.identifier)])
      ),
      Child(
        name: "trailingComma",
        kind: .token(choices: [.token(.comma)]),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .moduleNameList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "The modules of an EXTENDS clause.",
    elementChoices: [.moduleName]
  ),

  Node(
    kind: .unitList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "The units of a module body. SANY: N_Body.",
    elementChoices: [.decl]
  ),

  Node(
    kind: .separatorDecl,
    base: .decl,
    nameForDiagnostics: "separator",
    documentation: "A `----` line inside a module body.",
    children: [
      Child(
        name: "separator",
        kind: .token(choices: [.token(.separator)])
      ),
    ]
  ),

  Node(
    kind: .variableDecl,
    base: .decl,
    nameForDiagnostics: "variable declaration",
    documentation: "SANY: N_VariableDeclaration.",
    children: [
      Child(
        name: "variableSpecifier",
        kind: .token(choices: [.keyword(.VARIABLE), .keyword(.VARIABLES)])
      ),
      Child(
        name: "names",
        kind: .collection(kind: .nameList, collectionElementName: "Name")
      ),
    ]
  ),

  Node(
    kind: .constantDecl,
    base: .decl,
    nameForDiagnostics: "constant declaration",
    documentation: "SANY: N_ParamDeclaration, whose keyword is N_ConsDecl.",
    children: [
      Child(
        name: "constantSpecifier",
        kind: .token(choices: [.keyword(.CONSTANT), .keyword(.CONSTANTS)])
      ),
      Child(
        name: "items",
        kind: .collection(kind: .constantItemList, collectionElementName: "Item")
      ),
    ]
  ),

  Node(
    kind: .constantItem,
    base: .syntax,
    nameForDiagnostics: nil,
    documentation: "A declared constant or recursive operator.",
    traits: ["WithTrailingComma"],
    children: [
      Child(
        name: "declarator",
        kind: .nodeChoices(choices: [
          Child(
            name: "identifier",
            kind: .node(kind: .identifierDeclarator)
          ),
          Child(
            name: "prefixOperator",
            kind: .node(kind: .prefixOperatorDeclarator)
          ),
          Child(
            name: "infixOperator",
            kind: .node(kind: .infixOperatorDeclarator)
          ),
          Child(
            name: "postfixOperator",
            kind: .node(kind: .postfixOperatorDeclarator)
          ),
        ])
      ),
      Child(
        name: "trailingComma",
        kind: .token(choices: [.token(.comma)]),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .constantItemList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "A comma-separated list of declarators.",
    elementChoices: [.constantItem]
  ),

  Node(
    kind: .identifierDeclarator,
    base: .syntax,
    nameForDiagnostics: "declarator",
    documentation: "SANY: N_IdentDecl.",
    children: [
      Child(
        name: "name",
        kind: .token(choices: [.token(.identifier)])
      ),
      Child(
        name: "arity",
        kind: .node(kind: .arityClause),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .arityClause,
    base: .syntax,
    nameForDiagnostics: nil,
    documentation: "The `(_, _)` after a declared operator name.",
    traits: ["Parenthesized"],
    children: [
      Child(
        name: "leftParen",
        kind: .token(choices: [.token(.leftParen)])
      ),
      Child(
        name: "placeholders",
        kind: .collection(kind: .placeholderList, collectionElementName: "Placeholder")
      ),
      Child(
        name: "rightParen",
        kind: .token(choices: [.token(.rightParen)])
      ),
    ]
  ),

  Node(
    kind: .placeholder,
    base: .syntax,
    nameForDiagnostics: nil,
    documentation: "An `_` in an arity clause.",
    traits: ["WithTrailingComma"],
    children: [
      Child(
        name: "underscore",
        kind: .token(choices: [.token(.underscore)])
      ),
      Child(
        name: "trailingComma",
        kind: .token(choices: [.token(.comma)]),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .placeholderList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "A comma-separated list of `_`.",
    elementChoices: [.placeholder]
  ),

  Node(
    kind: .prefixOperatorDeclarator,
    base: .syntax,
    nameForDiagnostics: "declarator",
    documentation: "SANY: N_PrefixDecl.",
    children: [
      Child(
        name: "operator",
        kind: .token(choices: [.token(.prefixOperator)])
      ),
      Child(
        name: "underscore",
        kind: .token(choices: [.token(.underscore)])
      ),
    ]
  ),

  Node(
    kind: .infixOperatorDeclarator,
    base: .syntax,
    nameForDiagnostics: "declarator",
    documentation: "SANY: N_InfixDecl.",
    children: [
      Child(
        name: "leftUnderscore",
        kind: .token(choices: [.token(.underscore)])
      ),
      Child(
        name: "operator",
        kind: .token(choices: [.token(.infixOperator)])
      ),
      Child(
        name: "rightUnderscore",
        kind: .token(choices: [.token(.underscore)])
      ),
    ]
  ),

  Node(
    kind: .postfixOperatorDeclarator,
    base: .syntax,
    nameForDiagnostics: "declarator",
    documentation: "SANY: N_PostfixDecl.",
    children: [
      Child(
        name: "underscore",
        kind: .token(choices: [.token(.underscore)])
      ),
      Child(
        name: "operator",
        kind: .token(choices: [.token(.postfixOperator)])
      ),
    ]
  ),

  Node(
    kind: .recursiveDecl,
    base: .decl,
    nameForDiagnostics: "RECURSIVE declaration",
    documentation: "SANY: N_Recursive.",
    children: [
      Child(
        name: "recursiveKeyword",
        kind: .token(choices: [.keyword(.RECURSIVE)])
      ),
      Child(
        name: "items",
        kind: .collection(kind: .constantItemList, collectionElementName: "Item")
      ),
    ]
  ),

  Node(
    kind: .operatorDecl,
    base: .decl,
    nameForDiagnostics: "operator definition",
    documentation: "SANY: N_OperatorDefinition.",
    children: [
      Child(
        name: "localKeyword",
        kind: .token(choices: [.keyword(.LOCAL)]),
        isOptional: true
      ),
      Child(
        name: "signature",
        kind: .nodeChoices(choices: [
          Child(
            name: "identifier",
            kind: .node(kind: .identifierLHS)
          ),
          Child(
            name: "prefixOperator",
            kind: .node(kind: .prefixOperatorLHS)
          ),
          Child(
            name: "infixOperator",
            kind: .node(kind: .infixOperatorLHS)
          ),
          Child(
            name: "postfixOperator",
            kind: .node(kind: .postfixOperatorLHS)
          ),
        ])
      ),
      Child(
        name: "defineEquals",
        kind: .token(choices: [.token(.defineEquals)])
      ),
      Child(
        name: "body",
        kind: .node(kind: .expr)
      ),
    ]
  ),

  Node(
    kind: .identifierLHS,
    base: .syntax,
    nameForDiagnostics: nil,
    documentation: "SANY: N_IdentLHS.",
    children: [
      Child(
        name: "name",
        kind: .token(choices: [.token(.identifier)])
      ),
      Child(
        name: "parameterClause",
        kind: .node(kind: .parameterClause),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .parameterClause,
    base: .syntax,
    nameForDiagnostics: nil,
    documentation: "The parameters of an operator definition.",
    traits: ["Parenthesized"],
    children: [
      Child(
        name: "leftParen",
        kind: .token(choices: [.token(.leftParen)])
      ),
      Child(
        name: "parameters",
        kind: .collection(kind: .parameterList, collectionElementName: "Parameter")
      ),
      Child(
        name: "rightParen",
        kind: .token(choices: [.token(.rightParen)])
      ),
    ]
  ),

  Node(
    kind: .parameter,
    base: .syntax,
    nameForDiagnostics: "parameter",
    documentation: "An operator parameter.",
    parserFunction: "parseParameter",
    traits: ["WithTrailingComma"],
    children: [
      Child(
        name: "declarator",
        kind: .nodeChoices(choices: [
          Child(
            name: "identifier",
            kind: .node(kind: .identifierDeclarator)
          ),
          Child(
            name: "prefixOperator",
            kind: .node(kind: .prefixOperatorDeclarator)
          ),
          Child(
            name: "infixOperator",
            kind: .node(kind: .infixOperatorDeclarator)
          ),
          Child(
            name: "postfixOperator",
            kind: .node(kind: .postfixOperatorDeclarator)
          ),
        ])
      ),
      Child(
        name: "trailingComma",
        kind: .token(choices: [.token(.comma)]),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .parameterList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "A comma-separated list of parameters.",
    elementChoices: [.parameter]
  ),

  Node(
    kind: .prefixOperatorLHS,
    base: .syntax,
    nameForDiagnostics: nil,
    documentation: "SANY: N_PrefixLHS.",
    children: [
      Child(
        name: "operator",
        kind: .token(choices: [.token(.prefixOperator)])
      ),
      Child(
        name: "operand",
        kind: .token(choices: [.token(.identifier)])
      ),
    ]
  ),

  Node(
    kind: .infixOperatorLHS,
    base: .syntax,
    nameForDiagnostics: nil,
    documentation: "SANY: N_InfixLHS.",
    children: [
      Child(
        name: "leftOperand",
        kind: .token(choices: [.token(.identifier)])
      ),
      Child(
        name: "operator",
        kind: .token(choices: [.token(.infixOperator)])
      ),
      Child(
        name: "rightOperand",
        kind: .token(choices: [.token(.identifier)])
      ),
    ]
  ),

  Node(
    kind: .postfixOperatorLHS,
    base: .syntax,
    nameForDiagnostics: nil,
    documentation: "SANY: N_PostfixLHS.",
    children: [
      Child(
        name: "operand",
        kind: .token(choices: [.token(.identifier)])
      ),
      Child(
        name: "operator",
        kind: .token(choices: [.token(.postfixOperator)])
      ),
    ]
  ),

  Node(
    kind: .functionDecl,
    base: .decl,
    nameForDiagnostics: "function definition",
    documentation: "SANY: N_FunctionDefinition.",
    traits: ["NamedDecl"],
    children: [
      Child(
        name: "localKeyword",
        kind: .token(choices: [.keyword(.LOCAL)]),
        isOptional: true
      ),
      Child(
        name: "name",
        kind: .token(choices: [.token(.identifier)])
      ),
      Child(
        name: "leftSquare",
        kind: .token(choices: [.token(.leftSquare)])
      ),
      Child(
        name: "bounds",
        kind: .collection(kind: .quantifierBoundList, collectionElementName: "Bound")
      ),
      Child(
        name: "rightSquare",
        kind: .token(choices: [.token(.rightSquare)])
      ),
      Child(
        name: "defineEquals",
        kind: .token(choices: [.token(.defineEquals)])
      ),
      Child(
        name: "body",
        kind: .node(kind: .expr)
      ),
    ]
  ),

  Node(
    kind: .moduleDefinitionDecl,
    base: .decl,
    nameForDiagnostics: "module definition",
    documentation: "SANY: N_ModuleDefinition.",
    children: [
      Child(
        name: "localKeyword",
        kind: .token(choices: [.keyword(.LOCAL)]),
        isOptional: true
      ),
      Child(
        name: "signature",
        kind: .node(kind: .identifierLHS)
      ),
      Child(
        name: "defineEquals",
        kind: .token(choices: [.token(.defineEquals)])
      ),
      Child(
        name: "instantiation",
        kind: .node(kind: .instantiation)
      ),
    ]
  ),

  Node(
    kind: .instanceDecl,
    base: .decl,
    nameForDiagnostics: "INSTANCE",
    documentation: "SANY: N_Instance.",
    children: [
      Child(
        name: "localKeyword",
        kind: .token(choices: [.keyword(.LOCAL)]),
        isOptional: true
      ),
      Child(
        name: "instantiation",
        kind: .node(kind: .instantiation)
      ),
    ]
  ),

  Node(
    kind: .instantiation,
    base: .syntax,
    nameForDiagnostics: "instantiation",
    documentation: "SANY: N_NonLocalInstance.",
    children: [
      Child(
        name: "instanceKeyword",
        kind: .token(choices: [.keyword(.INSTANCE)])
      ),
      Child(
        name: "moduleName",
        kind: .token(choices: [.token(.identifier)])
      ),
      Child(
        name: "withClause",
        kind: .node(kind: .withClause),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .withClause,
    base: .syntax,
    nameForDiagnostics: "WITH clause",
    documentation: "The substitutions of an instantiation.",
    children: [
      Child(
        name: "withKeyword",
        kind: .token(choices: [.keyword(.WITH)])
      ),
      Child(
        name: "substitutions",
        kind: .collection(kind: .substitutionList, collectionElementName: "Substitution")
      ),
    ]
  ),

  Node(
    kind: .substitution,
    base: .syntax,
    nameForDiagnostics: "substitution",
    documentation: "SANY: N_Substitution.",
    traits: ["WithTrailingComma"],
    children: [
      Child(
        name: "target",
        kind: .token(choices: [.token(.identifier), .token(.prefixOperator), .token(.infixOperator), .token(.postfixOperator)])
      ),
      Child(
        name: "substitute",
        kind: .token(choices: [.token(.substitute)])
      ),
      Child(
        name: "replacement",
        kind: .nodeChoices(choices: [
          Child(
            name: "expression",
            kind: .node(kind: .expr)
          ),
          Child(
            name: "operator",
            kind: .node(kind: .operatorReferenceExpr)
          ),
          Child(
            name: "lambda",
            kind: .node(kind: .lambdaExpr)
          ),
        ])
      ),
      Child(
        name: "trailingComma",
        kind: .token(choices: [.token(.comma)]),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .substitutionList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "A comma-separated list of substitutions.",
    elementChoices: [.substitution]
  ),

  Node(
    kind: .assumptionDecl,
    base: .decl,
    nameForDiagnostics: "assumption",
    documentation: "SANY: N_Assumption.",
    children: [
      Child(
        name: "assumeSpecifier",
        kind: .token(choices: [.keyword(.ASSUME), .keyword(.ASSUMPTION), .keyword(.AXIOM)])
      ),
      Child(
        name: "nameClause",
        kind: .node(kind: .nameClause),
        isOptional: true
      ),
      Child(
        name: "body",
        kind: .node(kind: .expr)
      ),
    ]
  ),

  Node(
    kind: .theoremDecl,
    base: .decl,
    nameForDiagnostics: "theorem",
    documentation: "SANY: N_Theorem.",
    children: [
      Child(
        name: "theoremSpecifier",
        kind: .token(choices: [.keyword(.THEOREM), .keyword(.PROPOSITION), .keyword(.LEMMA), .keyword(.COROLLARY)])
      ),
      Child(
        name: "nameClause",
        kind: .node(kind: .nameClause),
        isOptional: true
      ),
      Child(
        name: "body",
        kind: .nodeChoices(choices: [
          Child(
            name: "expression",
            kind: .node(kind: .expr)
          ),
          Child(
            name: "assumeProve",
            kind: .node(kind: .assumeProve)
          ),
          Child(
            name: "labeledAssumeProve",
            kind: .node(kind: .labeledAssumeProve)
          ),
        ])
      ),
      Child(
        name: "proof",
        kind: .node(kind: .proof),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .useOrHideDecl,
    base: .decl,
    nameForDiagnostics: "USE or HIDE",
    documentation: "SANY: N_UseOrHide.",
    children: [
      Child(
        name: "specifier",
        kind: .token(choices: [.keyword(.USE), .keyword(.HIDE)])
      ),
      Child(
        name: "onlyKeyword",
        kind: .token(choices: [.keyword(.ONLY)]),
        isOptional: true
      ),
      Child(
        name: "facts",
        kind: .collection(kind: .proofFactList, collectionElementName: "Fact", defaultsToEmpty: true)
      ),
      Child(
        name: "definitions",
        kind: .node(kind: .definitionsClause),
        isOptional: true
      ),
    ]
  ),
]
