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

public let COMMON_NODES: [Node] = [
  Node(
    kind: .sourceFile,
    base: .syntax,
    nameForDiagnostics: "source file",
    documentation: "A file holding one TLA+ module. Text around the module is `moduleProse` trivia. SANY: CompilationUnit.",
    parserFunction: "parseSourceFile",
    children: [
      Child(
        name: "module",
        kind: .node(kind: .moduleDecl)
      ),
      Child(
        name: "endOfFile",
        kind: .token(choices: [.token(.endOfFile)])
      ),
    ]
  ),

  Node(
    kind: .decl,
    base: .syntax,
    nameForDiagnostics: "declaration",
    documentation: "A unit of a module body. SANY: the heirs of N_Body.",
    parserFunction: "parseDeclaration"
  ),

  Node(
    kind: .expr,
    base: .syntax,
    nameForDiagnostics: "expression",
    documentation: "An expression. SANY: Expression.",
    parserFunction: "parseExpression"
  ),

  Node(
    kind: .proof,
    base: .syntax,
    nameForDiagnostics: "proof",
    documentation: "A proof. SANY: Proof.",
    parserFunction: "parseProof"
  ),

  Node(
    kind: .missingDecl,
    base: .decl,
    nameForDiagnostics: "declaration",
    documentation: "In case the source code is missing a declaration, this node stands in place of the missing declaration.",
    traits: [
      "MissingNode"
    ],
    children: [
      Child(
        name: "placeholder",
        kind: .token(choices: [.token(.identifier)]),
        documentation: "A placeholder, i.e. `<#decl#>`, that can be inserted into the source code to represent the missing declaration."
      ),
    ]
  ),

  Node(
    kind: .missingExpr,
    base: .expr,
    nameForDiagnostics: "expression",
    documentation: "In case the source code is missing an expression, this node stands in place of the missing expression.",
    traits: [
      "MissingNode"
    ],
    children: [
      Child(
        name: "placeholder",
        kind: .token(choices: [.token(.identifier)]),
        documentation: "A placeholder, i.e. `<#expression#>`, that can be inserted into the source code to represent the missing expression."
      ),
    ]
  ),

  Node(
    kind: .missingProof,
    base: .proof,
    nameForDiagnostics: "proof",
    documentation: "In case the source code is missing a proof, this node stands in place of the missing proof.",
    traits: [
      "MissingNode"
    ],
    children: [
      Child(
        name: "placeholder",
        kind: .token(choices: [.token(.identifier)]),
        documentation: "A placeholder that can be inserted into the source code to represent the missing proof."
      ),
    ]
  ),

  Node(
    kind: .missing,
    base: .syntax,
    nameForDiagnostics: nil,
    documentation: "In case the source code is missing a syntax node, this node stands in place of the missing node.",
    traits: [
      "MissingNode"
    ],
    children: [
      Child(
        name: "placeholder",
        kind: .token(choices: [.token(.identifier)]),
        documentation: "A placeholder that can be inserted into the source code to represent the missing node."
      ),
    ]
  ),

  Node(
    kind: .unexpectedNodes,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "A collection of syntax nodes that occurred in the source code but could not be used to form a valid syntax tree.",
    elementChoices: [.syntax]
  ),

  Node(
    kind: .nameElement,
    base: .syntax,
    nameForDiagnostics: nil,
    documentation: "An identifier in a comma-separated list.",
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
    kind: .nameList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "A comma-separated list of identifiers.",
    elementChoices: [.nameElement]
  ),

  Node(
    kind: .expressionElement,
    base: .syntax,
    nameForDiagnostics: nil,
    documentation: "An expression in a comma-separated list.",
    traits: ["WithTrailingComma"],
    children: [
      Child(
        name: "expression",
        kind: .node(kind: .expr)
      ),
      Child(
        name: "trailingComma",
        kind: .token(choices: [.token(.comma)]),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .exprList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "A comma-separated list of expressions.",
    elementChoices: [.expressionElement]
  ),

  Node(
    kind: .identifierTuple,
    base: .syntax,
    nameForDiagnostics: "identifier tuple",
    documentation: "SANY: N_IdentifierTuple.",
    children: [
      Child(
        name: "leftAngle",
        kind: .token(choices: [.token(.leftAngle)])
      ),
      Child(
        name: "names",
        kind: .collection(kind: .nameList, collectionElementName: "Name", defaultsToEmpty: true)
      ),
      Child(
        name: "rightAngle",
        kind: .token(choices: [.token(.rightAngle)])
      ),
    ]
  ),

  Node(
    kind: .quantifierBound,
    base: .syntax,
    nameForDiagnostics: "bound",
    documentation: "SANY: N_QuantBound.",
    traits: ["WithTrailingComma"],
    children: [
      Child(
        name: "binder",
        kind: .nodeChoices(choices: [
          Child(
            name: "names",
            kind: .node(kind: .nameList)
          ),
          Child(
            name: "tuple",
            kind: .node(kind: .identifierTuple)
          ),
        ])
      ),
      Child(
        name: "inOperator",
        kind: .token(choices: [.token(.infixOperator)]),
        documentation: "The `\\in` operator."
      ),
      Child(
        name: "domain",
        kind: .node(kind: .expr)
      ),
      Child(
        name: "trailingComma",
        kind: .token(choices: [.token(.comma)]),
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .quantifierBoundList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "A comma-separated list of bounds.",
    elementChoices: [.quantifierBound]
  ),

  Node(
    kind: .boundClause,
    base: .syntax,
    nameForDiagnostics: nil,
    documentation: "SANY: N_MaybeBound.",
    children: [
      Child(
        name: "inOperator",
        kind: .token(choices: [.token(.infixOperator)]),
        documentation: "The `\\in` operator."
      ),
      Child(
        name: "domain",
        kind: .node(kind: .expr)
      ),
    ]
  ),

  Node(
    kind: .nameClause,
    base: .syntax,
    nameForDiagnostics: nil,
    documentation: "The `Name ==` that names an assumption or theorem.",
    children: [
      Child(
        name: "name",
        kind: .token(choices: [.token(.identifier)])
      ),
      Child(
        name: "defineEquals",
        kind: .token(choices: [.token(.defineEquals)])
      ),
    ]
  ),
]
