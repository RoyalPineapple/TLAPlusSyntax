# TLAPlusSyntax

A Swift library for parsing, inspecting, generating and transforming TLA+
source, including PlusCal algorithms and TLC model configuration (`.cfg`)
files. It is a port of [swift-syntax](https://github.com/swiftlang/swift-syntax)
604.0.0 to TLA+: the same modules, file layout, types and API, with the Swift
grammar replaced by the grammar of the TLA+ tools (SANY, pcal.trans and TLC's
`ModelConfig`).

The tree is source accurate: printing a parsed file gives back its bytes,
comments, line endings and malformed input included. The library has no
dependencies, and it does no name resolution, level checking, proof checking,
translation or model checking.

## Modules

Each module is the swift-syntax module of the same role, renamed.

| Module | swift-syntax | Role |
|---|---|---|
| TLAPlusSyntax | SwiftSyntax | Syntax tree, generated nodes, visitor and rewriter |
| TLAPlusParser | SwiftParser | Parser for TLA+ modules, PlusCal algorithms and `.cfg` files |
| TLAPlusDiagnostics | SwiftDiagnostics | Diagnostic types and the annotated-source formatter |
| TLAPlusParserDiagnostics | SwiftParserDiagnostics | Diagnostics for a parsed tree, with the reference tools' wording |
| TLAPlusBasicFormat | SwiftBasicFormat | Formatter for generated trees (spacing, newlines, junction columns) |
| TLAPlusSyntaxBuilder | SwiftSyntaxBuilder | Build trees from string interpolation and result builders |
| TLAPlusIDEUtils | SwiftIDEUtils | Apply fix-its to source (`FixItApplier`) |
| _TLAPlusSyntaxTestSupport | _SwiftSyntaxTestSupport | Test helpers |

The node schema and the code generator are in [CodeGeneration](CodeGeneration),
ported from swift-syntax's `CodeGeneration`. Run `CodeGeneration/generate.sh`
after changing the schema.

## Example

```swift
import TLAPlusBasicFormat
import TLAPlusDiagnostics
import TLAPlusParser
import TLAPlusParserDiagnostics
import TLAPlusSyntax
import TLAPlusSyntaxBuilder

// Parse. The tree keeps every byte: `description` is the input.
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
precondition(file.description == source)

// Diagnostics, with SANY's wording.
let diagnostics = ParseDiagnosticsGenerator.diagnostics(for: file)
print(DiagnosticsFormatter.annotatedSource(tree: file, diags: diagnostics))

// Visit and rewrite, as with swift-syntax.
final class Bump: SyntaxRewriter {
  override func visit(_ node: NumberLiteralExprSyntax) -> ExprSyntax {
    guard node.literal.text == "3" else { return ExprSyntax(node) }
    return ExprSyntax(node.with(\.literal, node.literal.with(\.tokenKind, .integerLiteral("4"))))
  }
}
print(Bump(viewMode: .sourceAccurate).rewrite(file))

// Build with string interpolation, then format.
let bound = NumberLiteralExprSyntax(5)
let built: SourceFileSyntax = """
  ---- MODULE Small ----
  EXTENDS Naturals
  Bounded(x) == x < \(bound)
  ====

  """
print(built.formatted())

// PlusCal and .cfg files use the same tree. pcal's rule finds the algorithm.
let module = """
  ---- MODULE P ----
  (* --algorithm P {
    variables x = 0;
    { L: x := x + 1; }
  } *)
  ====
  """
let offset = Parser.algorithmOffset(in: module)!
let algorithm = Parser.parseAlgorithm(source: String(decoding: module.utf8.dropFirst(offset), as: UTF8.self))
let config = Parser.parseConfigFile(source: "INIT Init\nNEXT Next\n")
```

[Examples](Examples) has three small clients: Counter builds a specification
and its refinement, Reader parses and edits one, and PlusCalCounter builds a
PlusCal algorithm.

## Fidelity to the TLA+ tools

The parser ports SANY's grammar (`tla+.jj`, `Operators`, `OperatorStack`,
`JunctionListContext`, the proof level checks), pcal's `ParseAlgorithm`
(label rules included) and TLC's `ModelConfig`. The reference is tlaplus
master 5e4bb0c. [TLA+ tools port](Documentation/TLATools.md) lists the ported
sources and every deliberate difference.

The tests are the reference tools' own: SANY's syntax corpus and pcal's
parser corpus run through ports of their Java test harnesses
(`Tests/TLAPlusParserTest`). The comparison tools in [Tools](Tools) run
SANY, pcal.trans and TLC's configuration reader (never the model checker)
on probes, the [TLA+ RFC syntax corpus](https://github.com/tlaplus/rfcs) and
every module, algorithm and `.cfg` file in
[tlaplus/Examples](https://github.com/tlaplus/Examples), and require the
same acceptance and the same bracketing:

```sh
swift test --parallel
Tools/SANYComparison/check.sh MASTER_JAR master [EXAMPLES_DIR]
Tools/PlusCalComparison/check.sh MASTER_JAR [EXAMPLES_DIR]
Tools/TLCConfigComparison/check.sh MASTER_JAR [EXAMPLES_DIR]
```

Known differences live in the `*.baseline` files next to each tool, each with
its reason. Against SANY master the only one is `[A]_v(x)`, where SANY's tree
drops `(x)`.

## Contributing

Read [AGENTS.md](AGENTS.md) first. [swift-syntax port](Documentation/SwiftSyntax.md)
records the files taken from swift-syntax and how each was adapted, and
[references](Documentation/References.md) pins every upstream source.

## License

TLAPlusSyntax is licensed under the [Apache License 2.0 with the Runtime
Library Exception](LICENSE.txt). It contains code adapted from swift-syntax
(Apache 2.0 with the Runtime Library Exception) and from the TLA+ tools and
their tests (MIT). See [NOTICE](NOTICE) and [LICENSES](LICENSES).
