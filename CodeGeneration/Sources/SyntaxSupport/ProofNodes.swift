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

public let PROOF_NODES: [Node] = [
  Node(
    kind: .structuredProof,
    base: .proof,
    nameForDiagnostics: "proof",
    documentation: "SANY: N_Proof.",
    children: [
      Child(
        name: "proofKeyword",
        kind: .token(choices: [.keyword(.PROOF)]),
        isOptional: true
      ),
      Child(
        name: "steps",
        kind: .collection(kind: .proofStepList, collectionElementName: "Step")
      ),
    ]
  ),

  Node(
    kind: .terminalProof,
    base: .proof,
    nameForDiagnostics: "proof",
    documentation: "SANY: N_TerminalProof with OBVIOUS or OMITTED.",
    children: [
      Child(
        name: "proofKeyword",
        kind: .token(choices: [.keyword(.PROOF)]),
        isOptional: true
      ),
      Child(
        name: "specifier",
        kind: .token(choices: [.keyword(.OBVIOUS), .keyword(.OMITTED)])
      ),
    ]
  ),

  Node(
    kind: .byProof,
    base: .proof,
    nameForDiagnostics: "BY proof",
    documentation: "SANY: N_TerminalProof with BY.",
    children: [
      Child(
        name: "proofKeyword",
        kind: .token(choices: [.keyword(.PROOF)]),
        isOptional: true
      ),
      Child(
        name: "byKeyword",
        kind: .token(choices: [.keyword(.BY)])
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

  Node(
    kind: .proofFact,
    base: .syntax,
    nameForDiagnostics: "fact",
    documentation: "An expression or `MODULE M` cited by BY, USE or HIDE.",
    traits: ["WithTrailingComma"],
    children: [
      Child(
        name: "fact",
        kind: .nodeChoices(choices: [
          Child(
            name: "expression",
            kind: .node(kind: .expr)
          ),
          Child(
            name: "module",
            kind: .node(kind: .moduleFact)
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
    kind: .proofFactList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "A comma-separated list of facts.",
    elementChoices: [.proofFact]
  ),

  Node(
    kind: .moduleFact,
    base: .syntax,
    nameForDiagnostics: nil,
    documentation: "A `MODULE M` fact.",
    children: [
      Child(
        name: "moduleKeyword",
        kind: .token(choices: [.keyword(.MODULE)])
      ),
      Child(
        name: "name",
        kind: .token(choices: [.token(.identifier)])
      ),
    ]
  ),

  Node(
    kind: .definitionsClause,
    base: .syntax,
    nameForDiagnostics: "DEF clause",
    documentation: "The `DEF` part of BY, USE or HIDE.",
    children: [
      Child(
        name: "defSpecifier",
        kind: .token(choices: [.keyword(.DEF), .keyword(.DEFS)])
      ),
      Child(
        name: "definitions",
        kind: .collection(kind: .proofFactList, collectionElementName: "Definition")
      ),
    ]
  ),

  Node(
    kind: .proofStep,
    base: .syntax,
    nameForDiagnostics: "proof step",
    documentation: "SANY: N_ProofStep.",
    children: [
      Child(
        name: "label",
        kind: .token(choices: [.token(.proofStepLabel)])
      ),
      Child(
        name: "body",
        kind: .nodeChoices(choices: [
          Child(
            name: "useOrHide",
            kind: .node(kind: .useOrHideDecl)
          ),
          Child(
            name: "instantiation",
            kind: .node(kind: .instantiation)
          ),
          Child(
            name: "define",
            kind: .node(kind: .defineStep)
          ),
          Child(
            name: "have",
            kind: .node(kind: .haveStep)
          ),
          Child(
            name: "take",
            kind: .node(kind: .takeStep)
          ),
          Child(
            name: "witness",
            kind: .node(kind: .witnessStep)
          ),
          Child(
            name: "pick",
            kind: .node(kind: .pickStep)
          ),
          Child(
            name: "case",
            kind: .node(kind: .caseStep)
          ),
          Child(
            name: "assert",
            kind: .node(kind: .assertStep)
          ),
          Child(
            name: "qed",
            kind: .node(kind: .qedStep)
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
    kind: .proofStepList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "The steps of a structured proof.",
    elementChoices: [.proofStep]
  ),

  Node(
    kind: .qedStep,
    base: .syntax,
    nameForDiagnostics: "QED step",
    documentation: "SANY: N_QEDStep.",
    children: [
      Child(
        name: "qedKeyword",
        kind: .token(choices: [.keyword(.QED)])
      ),
    ]
  ),

  Node(
    kind: .defineStep,
    base: .syntax,
    nameForDiagnostics: "DEFINE step",
    documentation: "SANY: N_DefStep.",
    children: [
      Child(
        name: "defineKeyword",
        kind: .token(choices: [.keyword(.DEFINE)]),
        isOptional: true
      ),
      Child(
        name: "definitions",
        kind: .collection(kind: .definitionList, collectionElementName: "Definition")
      ),
    ]
  ),

  Node(
    kind: .definitionList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "The definitions of a DEFINE step.",
    elementChoices: [.operatorDecl, .functionDecl, .moduleDefinitionDecl]
  ),

  Node(
    kind: .haveStep,
    base: .syntax,
    nameForDiagnostics: "HAVE step",
    documentation: "SANY: N_HaveStep.",
    children: [
      Child(
        name: "haveKeyword",
        kind: .token(choices: [.keyword(.HAVE)])
      ),
      Child(
        name: "expression",
        kind: .node(kind: .expr)
      ),
    ]
  ),

  Node(
    kind: .takeStep,
    base: .syntax,
    nameForDiagnostics: "TAKE step",
    documentation: "SANY: N_TakeStep.",
    children: [
      Child(
        name: "takeKeyword",
        kind: .token(choices: [.keyword(.TAKE)])
      ),
      Child(
        name: "binders",
        kind: .nodeChoices(choices: [
          Child(
            name: "bounds",
            kind: .node(kind: .quantifierBoundList)
          ),
          Child(
            name: "names",
            kind: .node(kind: .nameList)
          ),
        ])
      ),
    ]
  ),

  Node(
    kind: .witnessStep,
    base: .syntax,
    nameForDiagnostics: "WITNESS step",
    documentation: "SANY: N_WitnessStep.",
    children: [
      Child(
        name: "witnessKeyword",
        kind: .token(choices: [.keyword(.WITNESS)])
      ),
      Child(
        name: "expressions",
        kind: .collection(kind: .exprList, collectionElementName: "Expression")
      ),
    ]
  ),

  Node(
    kind: .pickStep,
    base: .syntax,
    nameForDiagnostics: "PICK step",
    documentation: "SANY: N_PickStep.",
    children: [
      Child(
        name: "pickKeyword",
        kind: .token(choices: [.keyword(.PICK)])
      ),
      Child(
        name: "binders",
        kind: .nodeChoices(choices: [
          Child(
            name: "bounds",
            kind: .node(kind: .quantifierBoundList)
          ),
          Child(
            name: "names",
            kind: .node(kind: .nameList)
          ),
        ])
      ),
      Child(
        name: "colon",
        kind: .token(choices: [.token(.colon)])
      ),
      Child(
        name: "predicate",
        kind: .node(kind: .expr)
      ),
    ]
  ),

  Node(
    kind: .caseStep,
    base: .syntax,
    nameForDiagnostics: "CASE step",
    documentation: "SANY: N_CaseStep.",
    children: [
      Child(
        name: "caseKeyword",
        kind: .token(choices: [.keyword(.CASE)])
      ),
      Child(
        name: "expression",
        kind: .node(kind: .expr)
      ),
    ]
  ),

  Node(
    kind: .assertStep,
    base: .syntax,
    nameForDiagnostics: "assertion step",
    documentation: "SANY: N_AssertStep.",
    children: [
      Child(
        name: "sufficesKeyword",
        kind: .token(choices: [.keyword(.SUFFICES)]),
        isOptional: true
      ),
      Child(
        name: "assertion",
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
    ]
  ),

  Node(
    kind: .assumeProve,
    base: .syntax,
    nameForDiagnostics: "ASSUME/PROVE",
    documentation: "SANY: N_AssumeProve.",
    children: [
      Child(
        name: "assumeKeyword",
        kind: .token(choices: [.keyword(.ASSUME), .token(.boxAssume)])
      ),
      Child(
        name: "hypotheses",
        kind: .collection(kind: .hypothesisList, collectionElementName: "Hypothesis")
      ),
      Child(
        name: "proveKeyword",
        kind: .token(choices: [.keyword(.PROVE), .token(.boxProve)])
      ),
      Child(
        name: "conclusion",
        kind: .node(kind: .expr)
      ),
    ]
  ),

  Node(
    kind: .labeledAssumeProve,
    base: .syntax,
    nameForDiagnostics: "ASSUME/PROVE",
    documentation: "SANY: N_Label around an N_AssumeProve.",
    children: [
      Child(
        name: "label",
        kind: .token(choices: [.token(.identifier)])
      ),
      Child(
        name: "colonColon",
        kind: .token(choices: [.token(.colonColon)])
      ),
      Child(
        name: "assumeProve",
        kind: .node(kind: .assumeProve)
      ),
    ]
  ),

  Node(
    kind: .hypothesis,
    base: .syntax,
    nameForDiagnostics: "hypothesis",
    documentation: "An ASSUME item.",
    traits: ["WithTrailingComma"],
    children: [
      Child(
        name: "hypothesis",
        kind: .nodeChoices(choices: [
          Child(
            name: "assumeProve",
            kind: .node(kind: .assumeProve)
          ),
          Child(
            name: "labeledAssumeProve",
            kind: .node(kind: .labeledAssumeProve)
          ),
          Child(
            name: "newSymbol",
            kind: .node(kind: .newSymbol)
          ),
          Child(
            name: "expression",
            kind: .node(kind: .expr)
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
    kind: .hypothesisList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "The hypotheses of an ASSUME/PROVE.",
    elementChoices: [.hypothesis]
  ),

  Node(
    kind: .newSymbol,
    base: .syntax,
    nameForDiagnostics: "NEW declaration",
    documentation: "SANY: N_NewSymb.",
    children: [
      Child(
        name: "newKeyword",
        kind: .token(choices: [.keyword(.NEW)]),
        isOptional: true
      ),
      Child(
        name: "levelSpecifier",
        kind: .token(choices: [
          .keyword(.CONSTANT), .keyword(.CONSTANTS), .keyword(.VARIABLE), .keyword(.VARIABLES), .keyword(.STATE),
          .keyword(.ACTION), .keyword(.ACTIONS), .keyword(.TEMPORAL), .keyword(.TEMPORALS),
        ]),
        isOptional: true
      ),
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
        name: "bound",
        kind: .node(kind: .boundClause),
        isOptional: true
      ),
    ]
  ),
]
