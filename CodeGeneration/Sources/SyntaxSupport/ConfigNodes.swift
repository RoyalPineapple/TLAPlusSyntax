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
// Adapted for TLAPlusSyntax: the nodes follow TLC's ModelConfig.java at
// tlaplus 5e4bb0c (MIT License, LICENSES/TLAPlus.txt).
//
//===----------------------------------------------------------------------===//

/// TLC model configuration files (`.cfg`): a sequence of directives, read by
/// TLC's `ModelConfig.parse` with SANY's lexer. `TLC:` in the documentation
/// names the ModelConfig method or keyword that reads the construct.
public let CONFIG_NODES: [Node] = [
  Node(
    kind: .configFile,
    base: .syntax,
    nameForDiagnostics: "configuration file",
    documentation: "A TLC model configuration file. TLC: ModelConfig.parse.",
    parserFunction: "parseConfigFile",
    children: [
      Child(
        name: "directives",
        kind: .collection(kind: .configDirectiveList, collectionElementName: "Directive")
      ),
      Child(
        name: "endOfFile",
        kind: .token(choices: [.token(.endOfFile)])
      ),
    ]
  ),

  Node(
    kind: .configDirectiveList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "The directives of a configuration file, in order.",
    elementChoices: [
      .configNameDirective, .configNamesDirective, .configCheckDeadlockDirective, .configConstantsDirective,
    ]
  ),

  Node(
    kind: .configNameDirective,
    base: .syntax,
    nameForDiagnostics: "directive",
    documentation:
      "A directive that names one definition: `INIT`, `NEXT`, `SPECIFICATION`, `VIEW`, `SYMMETRY`, `ALIAS`, `_PERIODIC` or `_RL_REWARD`. TLC reads the next token, whatever it is, as the name.",
    children: [
      Child(
        name: "directiveSpecifier",
        kind: .token(choices: [
          .keyword(.INIT), .keyword(.NEXT), .keyword(.SPECIFICATION), .keyword(.VIEW), .keyword(.SYMMETRY),
          .keyword(.ALIAS), .keyword(._PERIODIC), .keyword(._RL_REWARD),
        ])
      ),
      Child(
        name: "name",
        kind: .token(choices: [.token(.identifier), .token(.integerLiteral), .token(.stringLiteral), .token(.prefixOperator), .token(.infixOperator), .token(.postfixOperator)])
      ),
    ]
  ),

  Node(
    kind: .configNamesDirective,
    base: .syntax,
    nameForDiagnostics: "directive",
    documentation:
      "A directive that names definitions until the next keyword: `INVARIANT`, `PROPERTY`, `CONSTRAINT`, `ACTION_CONSTRAINT`, `POSTCONDITION` (each also plural) or `_POSSIBLE`.",
    children: [
      Child(
        name: "directiveSpecifier",
        kind: .token(choices: [
          .keyword(.INVARIANT), .keyword(.INVARIANTS), .keyword(.PROPERTY), .keyword(.PROPERTIES),
          .keyword(.CONSTRAINT), .keyword(.CONSTRAINTS), .keyword(.ACTION_CONSTRAINT),
          .keyword(.ACTION_CONSTRAINTS), .keyword(.POSTCONDITION), .keyword(.POSTCONDITIONS),
          .keyword(._POSSIBLE),
        ])
      ),
      Child(
        name: "names",
        kind: .collection(kind: .configNameList, collectionElementName: "Name")
      ),
    ]
  ),

  Node(
    kind: .configNameList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "The names of a directive.",
    elementChoices: [.configName]
  ),

  Node(
    kind: .configName,
    base: .syntax,
    nameForDiagnostics: "name",
    documentation: "One name in a directive.",
    children: [
      Child(
        name: "name",
        kind: .token(choices: [.token(.identifier), .token(.integerLiteral), .token(.stringLiteral), .token(.prefixOperator), .token(.infixOperator), .token(.postfixOperator)])
      )
    ]
  ),

  Node(
    kind: .configCheckDeadlockDirective,
    base: .syntax,
    nameForDiagnostics: "directive",
    documentation: "`CHECK_DEADLOCK TRUE` or `CHECK_DEADLOCK FALSE`.",
    children: [
      Child(
        name: "keyword",
        kind: .token(choices: [.keyword(.CHECK_DEADLOCK)])
      ),
      Child(
        name: "value",
        kind: .token(choices: [.token(.identifier)]),
        documentation: "`TRUE` or `FALSE`."
      ),
    ]
  ),

  Node(
    kind: .configConstantsDirective,
    base: .syntax,
    nameForDiagnostics: "directive",
    documentation: "`CONSTANT` or `CONSTANTS` and the bindings that follow, until the next keyword.",
    children: [
      Child(
        name: "constantsSpecifier",
        kind: .token(choices: [.keyword(.CONSTANT), .keyword(.CONSTANTS)])
      ),
      Child(
        name: "bindings",
        kind: .collection(kind: .configConstantBindingList, collectionElementName: "Binding")
      ),
    ]
  ),

  Node(
    kind: .configConstantBindingList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "The bindings of a `CONSTANT` directive.",
    elementChoices: [.configConstantBinding]
  ),

  Node(
    kind: .configConstantBinding,
    base: .syntax,
    nameForDiagnostics: "constant binding",
    documentation:
      "An assignment `c = v`, `f(a, b) = v` or `c = [M] v`, or a replacement `c <- d` or `c <- [M] d`. The name may be qualified as `A!B!c`.",
    children: [
      Child(
        name: "nameComponents",
        kind: .collection(kind: .configNameComponentList, collectionElementName: "Component")
      ),
      Child(
        name: "arguments",
        kind: .node(kind: .configArgumentClause),
        documentation: "The arguments of an operator whose value is given for them.",
        isOptional: true
      ),
      Child(
        name: "binder",
        kind: .token(choices: [.token(.infixOperator), .token(.substitute)]),
        documentation: "`=` for an assignment, `<-` for a replacement."
      ),
      Child(
        name: "moduleScope",
        kind: .node(kind: .configModuleScope),
        documentation: "`[M]`: the binding applies to module `M`.",
        isOptional: true
      ),
      Child(
        name: "value",
        kind: .nodeChoices(choices: [
          Child(
            name: "literal",
            kind: .node(kind: .configLiteralValue)
          ),
          Child(
            name: "set",
            kind: .node(kind: .configSetValue)
          ),
        ]),
        documentation: "The value, or for a replacement the definition that replaces the constant."
      ),
    ]
  ),

  Node(
    kind: .configNameComponentList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "The parts of a name such as `A!B!c`.",
    elementChoices: [.configNameComponent]
  ),

  Node(
    kind: .configNameComponent,
    base: .syntax,
    nameForDiagnostics: "name",
    documentation: "One part of a name, with the `!` before it.",
    children: [
      Child(
        name: "bang",
        kind: .token(choices: [.token(.bang)]),
        isOptional: true
      ),
      Child(
        name: "name",
        kind: .token(choices: [.token(.identifier), .token(.integerLiteral), .token(.stringLiteral), .token(.prefixOperator), .token(.infixOperator), .token(.postfixOperator)])
      ),
    ]
  ),

  Node(
    kind: .configArgumentClause,
    base: .syntax,
    nameForDiagnostics: "arguments",
    documentation: "`(a, b)` in `f(a, b) = v`.",
    traits: ["Parenthesized"],
    children: [
      Child(
        name: "leftParen",
        kind: .token(choices: [.token(.leftParen)])
      ),
      Child(
        name: "arguments",
        kind: .collection(kind: .configValueList, collectionElementName: "Argument")
      ),
      Child(
        name: "rightParen",
        kind: .token(choices: [.token(.rightParen)])
      ),
    ]
  ),

  Node(
    kind: .configModuleScope,
    base: .syntax,
    nameForDiagnostics: "module scope",
    documentation: "`[M]` in a binding.",
    children: [
      Child(
        name: "leftSquare",
        kind: .token(choices: [.token(.leftSquare)])
      ),
      Child(
        name: "module",
        kind: .token(choices: [.token(.identifier)])
      ),
      Child(
        name: "rightSquare",
        kind: .token(choices: [.token(.rightSquare)])
      ),
    ]
  ),

  Node(
    kind: .configValueList,
    base: .syntaxCollection,
    nameForDiagnostics: nil,
    documentation: "Values separated by commas.",
    elementChoices: [.configValueElement]
  ),

  Node(
    kind: .configValueElement,
    base: .syntax,
    nameForDiagnostics: "value",
    documentation: "A value and the comma after it.",
    traits: ["WithTrailingComma"],
    children: [
      Child(
        name: "value",
        kind: .nodeChoices(choices: [
          Child(
            name: "literal",
            kind: .node(kind: .configLiteralValue)
          ),
          Child(
            name: "set",
            kind: .node(kind: .configSetValue)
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
    kind: .configLiteralValue,
    base: .syntax,
    nameForDiagnostics: "value",
    documentation:
      "A number, a string, `TRUE`, `FALSE`, or any other token, which TLC reads as a model value. TLC: parseValue.",
    children: [
      Child(
        name: "literal",
        kind: .token(choices: [.token(.identifier), .token(.integerLiteral), .token(.stringLiteral), .token(.prefixOperator), .token(.infixOperator), .token(.postfixOperator)])
      )
    ]
  ),

  Node(
    kind: .configSetValue,
    base: .syntax,
    nameForDiagnostics: "set",
    documentation: "`{a, b}`: a set of values. TLC: parseValue.",
    traits: ["Braced"],
    children: [
      Child(
        name: "leftBrace",
        kind: .token(choices: [.token(.leftBrace)])
      ),
      Child(
        name: "elements",
        kind: .collection(kind: .configValueList, collectionElementName: "Element")
      ),
      Child(
        name: "rightBrace",
        kind: .token(choices: [.token(.rightBrace)])
      ),
    ]
  ),
]
