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

public let EXPR_NODES: [Node] = [
  Node(
    kind: .generalIdentifierExpr,
    base: .expr,
    nameForDiagnostics: "identifier",
    documentation: "A possibly qualified name. SANY: N_GeneralId, whose prefix is N_IdPrefix.",
    children: [
      Child(
        name: "prefixElements",
        kind: .collection(kind: .idPrefixElementList, collectionElementName: "Element", defaultsToEmpty: true)
      ),
      Child(
        name: "name",
        kind: .token(choices: [.token(.identifier), .token(.proofStepLabel), .token(.prefixOperator), .token(.infixOperator), .token(.postfixOperator), .token(.leftAngle), .token(.rightAngle), .token(.colon), .token(.integerLiteral)]),
        documentation: "Missing when the last selector is positional, as in `A!(1)`.",
        isOptional: true
      ),
    ]
  ),

  Node(
    kind: .idPrefixElement,
    base: .syntax,
    nameForDiagnostics: nil,
    documentation: "One `Name(args)!` selector of a qualified name. SANY: N_IdPrefixElement; `<<`, `>>`, `:`, numbers and `@` are N_StructOp.",
    children: [
      Child(
        name: "name",
        kind: .token(choices: [.token(.identifier), .token(.proofStepLabel), .token(.prefixOperator), .token(.infixOperator), .token(.postfixOperator), .token(.leftAngle), .token(.rightAngle), .token(.colon), .token(.integerLiteral)]),
        isOptional: true
      ),
      Child(
        name: "arguments",
        kind: .node(kind: .argumentClause),
        isOptional: true
      ),
      Child(
        name: "bang",
        kind: .token(choices: [.token(.bang)])
      ),
    ]
  ),

  Node(
    kind: .idPrefixElementList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "SANY: N_IdPrefix.",
    elementChoices: [.idPrefixElement]
  ),

  Node(
    kind: .operatorApplicationExpr,
    base: .expr,
    nameForDiagnostics: "operator application",
    documentation: "SANY: N_OpApplication.",
    children: [
      Child(
        name: "callee",
        kind: .node(kind: .generalIdentifierExpr)
      ),
      Child(
        name: "arguments",
        kind: .node(kind: .argumentClause)
      ),
    ]
  ),

  Node(
    kind: .argumentClause,
    base: .syntax,
    nameForDiagnostics: "arguments",
    documentation: "SANY: N_OpArgs.",
    traits: ["Parenthesized"],
    children: [
      Child(
        name: "leftParen",
        kind: .token(choices: [.token(.leftParen)])
      ),
      Child(
        name: "arguments",
        kind: .collection(kind: .argumentList, collectionElementName: "Argument")
      ),
      Child(
        name: "rightParen",
        kind: .token(choices: [.token(.rightParen)])
      ),
    ]
  ),

  Node(
    kind: .argument,
    base: .syntax,
    nameForDiagnostics: "argument",
    documentation: "SANY: OpOrExpr.",
    traits: ["WithTrailingComma"],
    children: [
      Child(
        name: "value",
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
    kind: .argumentList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "A comma-separated list of arguments.",
    elementChoices: [.argument]
  ),

  Node(
    kind: .operatorReferenceExpr,
    base: .expr,
    nameForDiagnostics: "operator",
    documentation: "An operator passed as an argument. SANY: N_GenNonExpPrefixOp, N_GenInfixOp or N_GenPostfixOp.",
    children: [
      Child(
        name: "operator",
        kind: .token(choices: [.token(.prefixOperator), .token(.infixOperator), .token(.postfixOperator)])
      ),
    ]
  ),

  Node(
    kind: .prefixOperatorExpr,
    base: .expr,
    nameForDiagnostics: "prefix operator expression",
    documentation: "SANY: N_PrefixExpr.",
    children: [
      Child(
        name: "operator",
        kind: .token(choices: [.token(.prefixOperator)])
      ),
      Child(
        name: "operand",
        kind: .node(kind: .expr)
      ),
    ]
  ),

  Node(
    kind: .infixOperatorExpr,
    base: .expr,
    nameForDiagnostics: "infix operator expression",
    documentation: "SANY: N_InfixExpr, as OperatorStack reduces it.",
    children: [
      Child(
        name: "leftOperand",
        kind: .node(kind: .expr)
      ),
      Child(
        name: "operator",
        kind: .token(choices: [.token(.infixOperator)])
      ),
      Child(
        name: "rightOperand",
        kind: .node(kind: .expr)
      ),
    ]
  ),

  Node(
    kind: .postfixOperatorExpr,
    base: .expr,
    nameForDiagnostics: "postfix operator expression",
    documentation: "SANY: N_PostfixExpr.",
    children: [
      Child(
        name: "operand",
        kind: .node(kind: .expr)
      ),
      Child(
        name: "operator",
        kind: .token(choices: [.token(.postfixOperator)])
      ),
    ]
  ),

  Node(
    kind: .recordFieldAccessExpr,
    base: .expr,
    nameForDiagnostics: "field access",
    documentation: "SANY: N_RecordComponent.",
    children: [
      Child(
        name: "base",
        kind: .node(kind: .expr)
      ),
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
    kind: .labelExpr,
    base: .expr,
    nameForDiagnostics: "labeled expression",
    documentation: "SANY: N_Label.",
    children: [
      Child(
        name: "label",
        kind: .nodeChoices(choices: [
          Child(
            name: "name",
            kind: .node(kind: .generalIdentifierExpr)
          ),
          Child(
            name: "application",
            kind: .node(kind: .operatorApplicationExpr)
          ),
        ])
      ),
      Child(
        name: "colonColon",
        kind: .token(choices: [.token(.colonColon)])
      ),
      Child(
        name: "body",
        kind: .node(kind: .expr)
      ),
    ]
  ),

  Node(
    kind: .stringLiteralExpr,
    base: .expr,
    nameForDiagnostics: "string literal",
    documentation: "SANY: N_String.",
    children: [
      Child(
        name: "literal",
        kind: .token(choices: [.token(.stringLiteral)])
      ),
    ]
  ),

  Node(
    kind: .numberLiteralExpr,
    base: .expr,
    nameForDiagnostics: "number literal",
    documentation: "SANY: N_Number, including the `\\b`, `\\o` and `\\h` forms.",
    children: [
      Child(
        name: "literal",
        kind: .token(choices: [.token(.integerLiteral)])
      ),
    ]
  ),

  Node(
    kind: .realLiteralExpr,
    base: .expr,
    nameForDiagnostics: "decimal literal",
    documentation: "SANY: N_Real.",
    children: [
      Child(
        name: "integerPart",
        kind: .token(choices: [.token(.integerLiteral)])
      ),
      Child(
        name: "period",
        kind: .token(choices: [.token(.period)])
      ),
      Child(
        name: "fractionPart",
        kind: .token(choices: [.token(.integerLiteral)])
      ),
    ]
  ),

  Node(
    kind: .parenExpr,
    base: .expr,
    nameForDiagnostics: "parenthesized expression",
    documentation: "SANY: N_ParenExpr.",
    traits: ["Parenthesized"],
    children: [
      Child(
        name: "leftParen",
        kind: .token(choices: [.token(.leftParen)])
      ),
      Child(
        name: "expression",
        kind: .node(kind: .expr)
      ),
      Child(
        name: "rightParen",
        kind: .token(choices: [.token(.rightParen)])
      ),
    ]
  ),

  Node(
    kind: .setEnumerationExpr,
    base: .expr,
    nameForDiagnostics: "set",
    documentation: "SANY: N_SetEnumerate.",
    traits: ["Braced"],
    children: [
      Child(
        name: "leftBrace",
        kind: .token(choices: [.token(.leftBrace)])
      ),
      Child(
        name: "elements",
        kind: .collection(kind: .exprList, collectionElementName: "Element", defaultsToEmpty: true)
      ),
      Child(
        name: "rightBrace",
        kind: .token(choices: [.token(.rightBrace)])
      ),
    ]
  ),

  Node(
    kind: .subsetOfExpr,
    base: .expr,
    nameForDiagnostics: "set filter",
    documentation: "SANY: N_SubsetOf.",
    traits: ["Braced"],
    children: [
      Child(
        name: "leftBrace",
        kind: .token(choices: [.token(.leftBrace)])
      ),
      Child(
        name: "binder",
        kind: .nodeChoices(choices: [
          Child(
            name: "name",
            kind: .token(choices: [.token(.identifier)])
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
        name: "colon",
        kind: .token(choices: [.token(.colon)])
      ),
      Child(
        name: "predicate",
        kind: .node(kind: .expr)
      ),
      Child(
        name: "rightBrace",
        kind: .token(choices: [.token(.rightBrace)])
      ),
    ]
  ),

  Node(
    kind: .setOfAllExpr,
    base: .expr,
    nameForDiagnostics: "set map",
    documentation: "SANY: N_SetOfAll.",
    traits: ["Braced"],
    children: [
      Child(
        name: "leftBrace",
        kind: .token(choices: [.token(.leftBrace)])
      ),
      Child(
        name: "element",
        kind: .node(kind: .expr)
      ),
      Child(
        name: "colon",
        kind: .token(choices: [.token(.colon)])
      ),
      Child(
        name: "bounds",
        kind: .collection(kind: .quantifierBoundList, collectionElementName: "Bound")
      ),
      Child(
        name: "rightBrace",
        kind: .token(choices: [.token(.rightBrace)])
      ),
    ]
  ),

  Node(
    kind: .functionConstructorExpr,
    base: .expr,
    nameForDiagnostics: "function",
    documentation: "SANY: N_FcnConst.",
    children: [
      Child(
        name: "leftSquare",
        kind: .token(choices: [.token(.leftSquare)])
      ),
      Child(
        name: "bounds",
        kind: .collection(kind: .quantifierBoundList, collectionElementName: "Bound")
      ),
      Child(
        name: "mapsTo",
        kind: .token(choices: [.token(.mapsTo)])
      ),
      Child(
        name: "body",
        kind: .node(kind: .expr)
      ),
      Child(
        name: "rightSquare",
        kind: .token(choices: [.token(.rightSquare)])
      ),
    ]
  ),

  Node(
    kind: .functionSetExpr,
    base: .expr,
    nameForDiagnostics: "function set",
    documentation: "SANY: N_SetOfFcns.",
    children: [
      Child(
        name: "leftSquare",
        kind: .token(choices: [.token(.leftSquare)])
      ),
      Child(
        name: "domain",
        kind: .node(kind: .expr)
      ),
      Child(
        name: "arrow",
        kind: .token(choices: [.token(.arrow)])
      ),
      Child(
        name: "codomain",
        kind: .node(kind: .expr)
      ),
      Child(
        name: "rightSquare",
        kind: .token(choices: [.token(.rightSquare)])
      ),
    ]
  ),

  Node(
    kind: .recordConstructorExpr,
    base: .expr,
    nameForDiagnostics: "record",
    documentation: "SANY: N_RcdConstructor.",
    children: [
      Child(
        name: "leftSquare",
        kind: .token(choices: [.token(.leftSquare)])
      ),
      Child(
        name: "fields",
        kind: .collection(kind: .recordFieldList, collectionElementName: "Field")
      ),
      Child(
        name: "rightSquare",
        kind: .token(choices: [.token(.rightSquare)])
      ),
    ]
  ),

  Node(
    kind: .recordField,
    base: .syntax,
    nameForDiagnostics: "field",
    documentation: "SANY: N_FieldVal.",
    traits: ["WithTrailingComma"],
    children: [
      Child(
        name: "name",
        kind: .token(choices: [.token(.identifier)])
      ),
      Child(
        name: "mapsTo",
        kind: .token(choices: [.token(.mapsTo)])
      ),
      Child(
        name: "value",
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
    kind: .recordFieldList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "The fields of a record.",
    elementChoices: [.recordField]
  ),

  Node(
    kind: .recordSetExpr,
    base: .expr,
    nameForDiagnostics: "record set",
    documentation: "SANY: N_SetOfRcds.",
    children: [
      Child(
        name: "leftSquare",
        kind: .token(choices: [.token(.leftSquare)])
      ),
      Child(
        name: "fields",
        kind: .collection(kind: .recordFieldSetList, collectionElementName: "Field")
      ),
      Child(
        name: "rightSquare",
        kind: .token(choices: [.token(.rightSquare)])
      ),
    ]
  ),

  Node(
    kind: .recordFieldSet,
    base: .syntax,
    nameForDiagnostics: "field",
    documentation: "SANY: N_FieldSet.",
    traits: ["WithTrailingComma"],
    children: [
      Child(
        name: "name",
        kind: .token(choices: [.token(.identifier)])
      ),
      Child(
        name: "colon",
        kind: .token(choices: [.token(.colon)])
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
    kind: .recordFieldSetList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "The fields of a record set.",
    elementChoices: [.recordFieldSet]
  ),

  Node(
    kind: .functionApplicationExpr,
    base: .expr,
    nameForDiagnostics: "function application",
    documentation: "SANY: N_FcnAppl.",
    children: [
      Child(
        name: "function",
        kind: .node(kind: .expr)
      ),
      Child(
        name: "leftSquare",
        kind: .token(choices: [.token(.leftSquare)])
      ),
      Child(
        name: "arguments",
        kind: .collection(kind: .exprList, collectionElementName: "Argument")
      ),
      Child(
        name: "rightSquare",
        kind: .token(choices: [.token(.rightSquare)])
      ),
    ]
  ),

  Node(
    kind: .exceptExpr,
    base: .expr,
    nameForDiagnostics: "EXCEPT",
    documentation: "SANY: N_Except.",
    children: [
      Child(
        name: "leftSquare",
        kind: .token(choices: [.token(.leftSquare)])
      ),
      Child(
        name: "base",
        kind: .node(kind: .expr)
      ),
      Child(
        name: "exceptKeyword",
        kind: .token(choices: [.keyword(.EXCEPT)])
      ),
      Child(
        name: "updates",
        kind: .collection(kind: .exceptSpecList, collectionElementName: "Update")
      ),
      Child(
        name: "rightSquare",
        kind: .token(choices: [.token(.rightSquare)])
      ),
    ]
  ),

  Node(
    kind: .exceptSpec,
    base: .syntax,
    nameForDiagnostics: "EXCEPT update",
    documentation: "SANY: N_ExceptSpec.",
    traits: ["WithTrailingComma"],
    children: [
      Child(
        name: "bang",
        kind: .token(choices: [.token(.bang)])
      ),
      Child(
        name: "components",
        kind: .collection(kind: .exceptComponentList, collectionElementName: "Component")
      ),
      Child(
        name: "equal",
        kind: .token(choices: [.token(.infixOperator)]),
        documentation: "The `=` operator."
      ),
      Child(
        name: "value",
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
    kind: .exceptSpecList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "The updates of an EXCEPT.",
    elementChoices: [.exceptSpec]
  ),

  Node(
    kind: .exceptFieldComponent,
    base: .syntax,
    nameForDiagnostics: nil,
    documentation: "SANY: N_ExceptComponent with `.field`.",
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
    kind: .exceptIndexComponent,
    base: .syntax,
    nameForDiagnostics: nil,
    documentation: "SANY: N_ExceptComponent with `[index]`.",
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
    kind: .exceptComponentList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "SANY: the N_ExceptComponent path of an update.",
    elementChoices: [.exceptFieldComponent, .exceptIndexComponent]
  ),

  Node(
    kind: .actionExpr,
    base: .expr,
    nameForDiagnostics: "action",
    documentation: "SANY: N_ActionExpr: `[A]_v` or `<<A>>_v`.",
    children: [
      Child(
        name: "leftDelimiter",
        kind: .token(choices: [.token(.leftSquare), .token(.leftAngle)])
      ),
      Child(
        name: "actions",
        kind: .collection(kind: .exprList, collectionElementName: "Action"),
        documentation: "Exactly one in the `[A]_v` form. SANY's grammar accepts a list in the `<<A>>_v` form."
      ),
      Child(
        name: "rightDelimiter",
        kind: .token(choices: [.token(.rightSquareUnderscore), .token(.rightAngleUnderscore)])
      ),
      Child(
        name: "subscript",
        kind: .node(kind: .expr)
      ),
    ]
  ),

  Node(
    kind: .tupleExpr,
    base: .expr,
    nameForDiagnostics: "tuple",
    documentation: "SANY: N_Tuple.",
    children: [
      Child(
        name: "leftAngle",
        kind: .token(choices: [.token(.leftAngle)])
      ),
      Child(
        name: "elements",
        kind: .collection(kind: .exprList, collectionElementName: "Element", defaultsToEmpty: true)
      ),
      Child(
        name: "rightAngle",
        kind: .token(choices: [.token(.rightAngle)])
      ),
    ]
  ),

  Node(
    kind: .fairnessExpr,
    base: .expr,
    nameForDiagnostics: "fairness",
    documentation: "SANY: N_FairnessExpr.",
    traits: ["Parenthesized"],
    children: [
      Child(
        name: "fairnessSpecifier",
        kind: .token(choices: [.keyword(.WF_), .keyword(.SF_)])
      ),
      Child(
        name: "subscript",
        kind: .node(kind: .expr)
      ),
      Child(
        name: "leftParen",
        kind: .token(choices: [.token(.leftParen)])
      ),
      Child(
        name: "action",
        kind: .node(kind: .expr)
      ),
      Child(
        name: "rightParen",
        kind: .token(choices: [.token(.rightParen)])
      ),
    ]
  ),

  Node(
    kind: .ifExpr,
    base: .expr,
    nameForDiagnostics: "IF",
    documentation: "SANY: N_IfThenElse.",
    children: [
      Child(
        name: "ifKeyword",
        kind: .token(choices: [.keyword(.IF)])
      ),
      Child(
        name: "condition",
        kind: .node(kind: .expr)
      ),
      Child(
        name: "thenKeyword",
        kind: .token(choices: [.keyword(.THEN)])
      ),
      Child(
        name: "thenBody",
        kind: .node(kind: .expr)
      ),
      Child(
        name: "elseKeyword",
        kind: .token(choices: [.keyword(.ELSE)])
      ),
      Child(
        name: "elseBody",
        kind: .node(kind: .expr)
      ),
    ]
  ),

  Node(
    kind: .caseExpr,
    base: .expr,
    nameForDiagnostics: "CASE",
    documentation: "SANY: N_Case.",
    children: [
      Child(
        name: "caseKeyword",
        kind: .token(choices: [.keyword(.CASE)])
      ),
      Child(
        name: "arms",
        kind: .collection(kind: .caseArmList, collectionElementName: "Arm")
      ),
    ]
  ),

  Node(
    kind: .caseArm,
    base: .syntax,
    nameForDiagnostics: "CASE arm",
    documentation: "SANY: N_CaseArm.",
    children: [
      Child(
        name: "caseSeparator",
        kind: .token(choices: [.token(.caseSeparator)]),
        documentation: "The `[]` before every arm but the first.",
        isOptional: true
      ),
      Child(
        name: "condition",
        kind: .node(kind: .expr)
      ),
      Child(
        name: "arrow",
        kind: .token(choices: [.token(.arrow)])
      ),
      Child(
        name: "value",
        kind: .node(kind: .expr)
      ),
    ]
  ),

  Node(
    kind: .otherArm,
    base: .syntax,
    nameForDiagnostics: "OTHER arm",
    documentation: "SANY: N_OtherArm.",
    children: [
      Child(
        name: "caseSeparator",
        kind: .token(choices: [.token(.caseSeparator)])
      ),
      Child(
        name: "otherKeyword",
        kind: .token(choices: [.keyword(.OTHER)])
      ),
      Child(
        name: "arrow",
        kind: .token(choices: [.token(.arrow)])
      ),
      Child(
        name: "value",
        kind: .node(kind: .expr)
      ),
    ]
  ),

  Node(
    kind: .caseArmList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "The arms of a CASE.",
    elementChoices: [.caseArm, .otherArm]
  ),

  Node(
    kind: .letExpr,
    base: .expr,
    nameForDiagnostics: "LET",
    documentation: "SANY: N_LetIn.",
    children: [
      Child(
        name: "letKeyword",
        kind: .token(choices: [.keyword(.LET)])
      ),
      Child(
        name: "definitions",
        kind: .collection(kind: .letDefinitionList, collectionElementName: "Definition")
      ),
      Child(
        name: "inKeyword",
        kind: .token(choices: [.keyword(.IN)])
      ),
      Child(
        name: "body",
        kind: .node(kind: .expr)
      ),
    ]
  ),

  Node(
    kind: .letDefinitionList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "SANY: N_LetDefinitions.",
    elementChoices: [.operatorDecl, .functionDecl, .moduleDefinitionDecl, .recursiveDecl]
  ),

  Node(
    kind: .conjunctionExpr,
    base: .expr,
    nameForDiagnostics: "conjunction list",
    documentation: "SANY: N_ConjList, aligned by JunctionListContext.",
    children: [
      Child(
        name: "items",
        kind: .collection(kind: .conjunctionItemList, collectionElementName: "Item")
      ),
    ]
  ),

  Node(
    kind: .conjunctionItem,
    base: .syntax,
    nameForDiagnostics: nil,
    documentation: "SANY: N_ConjItem.",
    children: [
      Child(
        name: "conjunctionBullet",
        kind: .token(choices: [.token(.conjunctionBullet)])
      ),
      Child(
        name: "expression",
        kind: .node(kind: .expr)
      ),
    ]
  ),

  Node(
    kind: .conjunctionItemList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "The items of a conjunction list.",
    elementChoices: [.conjunctionItem]
  ),

  Node(
    kind: .disjunctionExpr,
    base: .expr,
    nameForDiagnostics: "disjunction list",
    documentation: "SANY: N_DisjList, aligned by JunctionListContext.",
    children: [
      Child(
        name: "items",
        kind: .collection(kind: .disjunctionItemList, collectionElementName: "Item")
      ),
    ]
  ),

  Node(
    kind: .disjunctionItem,
    base: .syntax,
    nameForDiagnostics: nil,
    documentation: "SANY: N_DisjItem.",
    children: [
      Child(
        name: "disjunctionBullet",
        kind: .token(choices: [.token(.disjunctionBullet)])
      ),
      Child(
        name: "expression",
        kind: .node(kind: .expr)
      ),
    ]
  ),

  Node(
    kind: .disjunctionItemList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "The items of a disjunction list.",
    elementChoices: [.disjunctionItem]
  ),

  Node(
    kind: .chooseExpr,
    base: .expr,
    nameForDiagnostics: "CHOOSE",
    documentation: "SANY: N_UnboundOrBoundChoose.",
    children: [
      Child(
        name: "chooseKeyword",
        kind: .token(choices: [.keyword(.CHOOSE)])
      ),
      Child(
        name: "binder",
        kind: .nodeChoices(choices: [
          Child(
            name: "name",
            kind: .token(choices: [.token(.identifier)])
          ),
          Child(
            name: "tuple",
            kind: .node(kind: .identifierTuple)
          ),
        ])
      ),
      Child(
        name: "bound",
        kind: .node(kind: .boundClause),
        isOptional: true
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
    kind: .boundQuantifierExpr,
    base: .expr,
    nameForDiagnostics: "quantifier",
    documentation: "SANY: N_BoundQuant.",
    children: [
      Child(
        name: "quantifier",
        kind: .token(choices: [.token(.universalQuantifier), .token(.existentialQuantifier)])
      ),
      Child(
        name: "bounds",
        kind: .collection(kind: .quantifierBoundList, collectionElementName: "Bound")
      ),
      Child(
        name: "colon",
        kind: .token(choices: [.token(.colon)])
      ),
      Child(
        name: "body",
        kind: .node(kind: .expr)
      ),
    ]
  ),

  Node(
    kind: .unboundQuantifierExpr,
    base: .expr,
    nameForDiagnostics: "quantifier",
    documentation: "SANY: N_UnboundQuant.",
    children: [
      Child(
        name: "quantifier",
        kind: .token(choices: [.token(.universalQuantifier), .token(.existentialQuantifier), .token(.temporalUniversalQuantifier), .token(.temporalExistentialQuantifier)])
      ),
      Child(
        name: "names",
        kind: .collection(kind: .nameList, collectionElementName: "Name")
      ),
      Child(
        name: "colon",
        kind: .token(choices: [.token(.colon)])
      ),
      Child(
        name: "body",
        kind: .node(kind: .expr)
      ),
    ]
  ),

  Node(
    kind: .lambdaExpr,
    base: .expr,
    nameForDiagnostics: "LAMBDA",
    documentation: "SANY: N_Lambda.",
    children: [
      Child(
        name: "lambdaKeyword",
        kind: .token(choices: [.keyword(.LAMBDA)])
      ),
      Child(
        name: "parameters",
        kind: .collection(kind: .nameList, collectionElementName: "Parameter")
      ),
      Child(
        name: "colon",
        kind: .token(choices: [.token(.colon)])
      ),
      Child(
        name: "body",
        kind: .node(kind: .expr)
      ),
    ]
  ),
]
