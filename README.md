# TLAPlusSyntax

Parse, inspect, generate and transform TLA+ in Swift. That covers TLA+
modules, PlusCal algorithms and TLC model configuration (`.cfg`) files.

TLAPlusSyntax is [swift-syntax](https://github.com/swiftlang/swift-syntax)
for TLA+. It is a port of swift-syntax 604.0.0 with the same modules, types
and API. If you have written a swift-syntax visitor or macro, you already
know how to use it. The grammar is not new: it is ported from the reference
tools themselves, SANY, pcal.trans and TLC's `ModelConfig`. It is tested
with their own test suites.

- **Source accurate.** Printing a tree gives back the exact input: comments,
  whitespace, line endings and malformed text included.
- **Faithful.** The parser accepts what SANY accepts and groups expressions
  the way SANY does. This is checked in CI against the reference jar on
  every module in [tlaplus/Examples](https://github.com/tlaplus/Examples).
- **Tolerant.** Invalid input still produces a tree. Diagnostics identify
  syntax errors and missing tokens. Wording and source ranges can differ
  from the reference tools.
- **No dependencies.** Pure Swift, macOS 10.15+, iOS 13+ and Linux. No Java
  at run time, and no dependency on swift-syntax.

TLAPlusSyntax reads and writes syntax only. It does no name resolution,
level checking, PlusCal translation, proof checking or model checking.

## Installation

Add the package to `Package.swift`, then add the products you use to your
target:

```swift
dependencies: [
  .package(url: "https://github.com/RoyalPineapple/TLAPlusSyntax.git", from: "0.2.0"),
],
targets: [
  .target(name: "MyTool", dependencies: [
    .product(name: "TLAPlusParser", package: "TLAPlusSyntax"),
    .product(name: "TLAPlusSyntax", package: "TLAPlusSyntax"),
  ]),
]
```

| Product | swift-syntax counterpart | What it gives you |
|---|---|---|
| `TLAPlusSyntax` | SwiftSyntax | The syntax tree, every node type, `SyntaxVisitor` and `SyntaxRewriter` |
| `TLAPlusParser` | SwiftParser | `Parser.parse(source:)` for modules, plus PlusCal and `.cfg` entry points |
| `TLAPlusParserDiagnostics` | SwiftParserDiagnostics | Syntax diagnostics for modules, algorithms and configurations |
| `TLAPlusDiagnostics` | SwiftDiagnostics | Diagnostic types and `DiagnosticsFormatter` |
| `TLAPlusSyntaxBuilder` | SwiftSyntaxBuilder | Build trees from string interpolation and result builders |
| `TLAPlusBasicFormat` | SwiftBasicFormat | `formatted()`: spacing, newlines and aligned junction bullets |
| `TLAPlusIDEUtils` | SwiftIDEUtils | Syntax classification and `FixItApplier` (SPI) |

## Guide

Every snippet below compiles and prints what is shown. Each one assumes this
module:

```swift
import TLAPlusParser
import TLAPlusSyntax

let source = """
  ---- MODULE Counter ----
  EXTENDS Naturals
  VARIABLE count
  Init == count = 0
  Next == /\\ count < 3
          /\\ count' = count + 1
  ====

  """
let file = Parser.parse(source: source)
assert(file.description == source)  // every byte is kept
```

### Read a module

Nodes have typed children, as in swift-syntax.

```swift
for unit in file.module.units {
  if let definition = unit.as(OperatorDeclSyntax.self),
     case .identifier(let signature) = definition.signature {
    print(signature.name.text)  // Init, Next
  }
}
```

### Report errors

```swift
import TLAPlusDiagnostics
import TLAPlusParserDiagnostics

let broken = Parser.parse(source: """
  ---- MODULE Broken ----
  Bad == SUBSET S \\cup T
  ====

  """)
let diagnostics = ParseDiagnosticsGenerator.diagnostics(for: broken)
print(DiagnosticsFormatter.annotatedSource(tree: broken, diags: diagnostics))
```

```
1 | ---- MODULE Broken ----
2 | Bad == SUBSET S \cup T
  |        `- error: precedence conflict at 'SUBSET'; add parentheses to group the expression
3 | ====
```

### Find things with a visitor

```swift
final class PrimedVariables: SyntaxVisitor {
  var names: [String] = []
  override func visit(_ node: PostfixOperatorExprSyntax) -> SyntaxVisitorContinueKind {
    if node.operator.text == "'" { names.append(node.operand.trimmedDescription) }
    return .visitChildren
  }
}
let primed = PrimedVariables(viewMode: .sourceAccurate)
primed.walk(file)
print(primed.names)  // ["count"]
```

### Change things with a rewriter

Change the existing token's kind to keep its surrounding whitespace and
comments. A fresh token would replace that trivia too.

```swift
final class RaiseBound: SyntaxRewriter {
  override func visit(_ node: NumberLiteralExprSyntax) -> ExprSyntax {
    guard node.literal.text == "3" else { return ExprSyntax(node) }
    let updated = node.literal.with(\.tokenKind, .integerLiteral("10"))
    return ExprSyntax(node.with(\.literal, updated))
  }
}
print(RaiseBound(viewMode: .sourceAccurate).rewrite(file))
// ...
// Next == /\ count < 10
//         /\ count' = count + 1
```

### Generate TLA+

Write TLA+ with string interpolation, or assemble nodes with result
builders, then let `formatted()` lay them out.

```swift
import TLAPlusBasicFormat
import TLAPlusSyntaxBuilder

let bound = NumberLiteralExprSyntax(5)
let small: SourceFileSyntax = """
  ---- MODULE Small ----
  EXTENDS Naturals
  Bounded(x) == x < \(bound)
  ====

  """

let next = ConjunctionExprSyntax {
  ConjunctionItemSyntax(conjunctionBullet: .conjunctionBullet("/\\"), expression: ExprSyntax("count < 3"))
  ConjunctionItemSyntax(conjunctionBullet: .conjunctionBullet("/\\"), expression: ExprSyntax("count' = count + 1"))
}
print(next.formatted())
// /\ count < 3
// /\ count' = count + 1
```

### PlusCal

A module keeps embedded PlusCal in comment trivia. Parse the algorithm
separately to visit or rewrite its statements. Pass the whole module to
read its PlusCal version and label options. Use `parseAlgorithm(source:)`
for a standalone algorithm that starts with its marker.

```swift
let module = """
  ---- MODULE Loop ----
  (* --algorithm Loop {
    variables x = 0;
    { L: while (x < 3) { x := x + 1; } }
  } *)
  ====
  """
if Parser.algorithmPlacementError(in: module) == nil,
   let algorithm = Parser.parseAlgorithm(in: module) {
  let errors = ParseDiagnosticsGenerator.diagnostics(
    for: algorithm, plusCalOptions: PlusCalOptions(in: module))
  assert(errors.isEmpty)
  print(algorithm.name.text)  // Loop
}
```

Algorithm positions start at zero. Add `Parser.algorithmOffset(in:)` to
each diagnostic's UTF-8 offset before looking up its location in the
module. To save an edit, replace the original algorithm's byte range,
including its trailing trivia. [PlusCalCounter](Examples/PlusCalCounter)
shows how to rename a label while preserving the surrounding comment
and translation. Regenerate the translation separately with pcal.

### TLC configuration files

```swift
let config = Parser.parseConfigFile(source: "INIT Init\nNEXT Next\nCONSTANT N = 3\n")
for directive in config.directives {
  print(directive.trimmedDescription)  // INIT Init, NEXT Next, CONSTANT N = 3
}
```

### Classify source for highlighting

`classifications` groups adjacent ranges of the same kind. The ranges use
absolute UTF-8 positions, including when you query a subtree. A module
classifies its embedded PlusCal as a comment. Query the parsed algorithm
separately for the tokens inside it.

```swift
import TLAPlusIDEUtils

let numbers = file.classifications.filter { $0.kind == .integerLiteral }
assert(numbers.count == 3)
```

### Apply a suggested fix

Like SwiftIDEUtils, TLAPlusIDEUtils exposes `FixItApplier` through SPI.
Opt in explicitly and use the same tree that produced the diagnostics.

```swift
@_spi(FixItApplier) import TLAPlusIDEUtils

let incomplete = Parser.parseConfigFile(source: "CONSTANT S = {1, 2\nINIT Init\n")
let problems = ParseDiagnosticsGenerator.diagnostics(for: incomplete)
let fixed = FixItApplier.applyFixes(from: problems, filterByMessages: nil, to: incomplete)
assert(fixed == "CONSTANT S = {1, 2}\nINIT Init\n")
```

### Reparse after an edit

Keep the previous result, including its lookahead ranges. Supply the entire
updated source and describe the edits using UTF-8 positions in the previous
tree. Here the editor applies a single edit using the SPI imported above.

```swift
let original = Parser.parseIncrementally(source: source, parseTransition: nil)
if let token = original.tree.tokens(viewMode: .sourceAccurate).first(where: { $0.text == "3" }) {
  let edit = SourceEdit(range: token.trimmedRange, replacement: "10")
  let updated = FixItApplier.apply(edits: [edit], to: original.tree)
  let transition = IncrementalParseTransition(
    previousIncrementalParseResult: original, edits: ConcurrentEdits(edit))
  let result = Parser.parseIncrementally(source: updated, parseTransition: transition)
  assert(result.tree.description == updated)
}
```

See the [client compatibility checks](Tools/Compatibility) for the imports
used by each product.

There are three more complete clients in [Examples](Examples):

- [Counter](Examples/Counter) builds a specification and its refinement.
- [Reader](Examples/Reader) parses and edits a specification.
- [PlusCalCounter](Examples/PlusCalCounter) builds a PlusCal algorithm.

## How we know it matches the TLA+ tools

The reference is tlaplus master 5e4bb0c. On every pull request, CI runs the
reference jar (SANY, pcal.trans and `ModelConfig`, never the TLC model
checker) beside TLAPlusSyntax. It requires the same accept or reject result,
and for TLA+ the same grouping, on:

- SANY's syntax corpus and pcal's parser corpus. Both run through Swift ports
  of the tools' own Java test harnesses.
- TLC's `ModelConfig` unit test and the 618 `.cfg` files of TLC's own tests.
- The [TLA+ RFC syntax corpus](https://github.com/tlaplus/rfcs).
- All 420 modules, 35 PlusCal algorithms and 235 `.cfg` files in
  tlaplus/Examples.

The [first-error comparison](Tools/DiagnosticComparison) checks selected
diagnostic locations and messages and reports differences across a wider
set of malformed inputs. Highlights point to the encountered token even
when a fix inserts text earlier. A missing label inside a macro includes a
note at its call. See [diagnostic differences](Documentation/TLATools.md#diagnostics)
for cases where the reference stops later or reports less detail.

Known acceptance and grouping differences live in the `*.baseline` files next to each tool in
[Tools](Tools), each with its reason. Against SANY master there is one. In
`[A]_v(x)`, SANY's tree drops `(x)`. [TLA+ tools port](Documentation/TLATools.md)
lists everything ported from the tools and each deliberate difference.

## Contributing

Read [AGENTS.md](AGENTS.md) first. In short:

- This is a port. When swift-syntax or the TLA+ tools already do something,
  do what they do.
- [swift-syntax port](Documentation/SwiftSyntax.md) records every file taken
  from swift-syntax and how it was adapted.
- [References](Documentation/References.md) pins every upstream source.
- After changing the node schema in [CodeGeneration](CodeGeneration), run
  `CodeGeneration/generate.sh`.

```sh
swift test --parallel
Tools/SANYComparison/check.sh MASTER_JAR master [EXAMPLES_DIR]
Tools/PlusCalComparison/check.sh MASTER_JAR [EXAMPLES_DIR]
Tools/TLCConfigComparison/check.sh MASTER_JAR [EXAMPLES_DIR]
```

## License

TLAPlusSyntax is licensed under the [Apache License 2.0 with the Runtime
Library Exception](LICENSE.txt). It contains code adapted from swift-syntax
(Apache 2.0 with the Runtime Library Exception) and from the TLA+ tools and
their tests (MIT). See [NOTICE](NOTICE) and [LICENSES](LICENSES).
