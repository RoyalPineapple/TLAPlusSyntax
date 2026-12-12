# TLAPlusSyntax

A SwiftSyntax-style Swift package for TLA+. Early construction and editing prototype.

The library builds typed syntax trees for a subset of TLA+, prints them, and supports walking and editing individual occurrences. It has no package dependencies. The parser, PlusCal and TLC configuration libraries are still planned.

## Example

```swift
import TLAPlusSyntax

let count = try IdentifierSyntax(validating: "count")
let value = ExprSyntax.reference(count)
let module = try ModuleSyntax(name: "Counter") {
  try ExtendsDeclSyntax("Naturals")
  try VariablesDeclSyntax([count])
  try OperatorDeclSyntax("Init", body: .equal(value, .integer(0)))
  try OperatorDeclSyntax("Next", body: .equal(.prime(value), .add(value, .integer(1))))
}

print(module, terminator: "")
```

The [external client](Examples/Counter/Sources/Counter/main.swift) adds a guard and an invariant. Its `SyntaxVisitor` matches `InfixOperatorExprSyntax` and selects the right operand as `IntegerLiteralExprSyntax`. The edit uses that node's `SyntaxIdentifier`. The same literal in the invariant remains unchanged. [Refinement.swift](Examples/Counter/Sources/Counter/Refinement.swift) builds a second module and a named instance with a substitution.

```sh
swift test
swift run --package-path Examples/Counter Counter
swift run --package-path Examples/Counter Counter --change-guard
CodeGeneration/generate.sh --check
```

## Reference checks

The optional harness uses Python 3, Java and the [official TLA+ tools v1.7.4](https://github.com/tlaplus/tlaplus/releases/tag/v1.7.4). It checks the JAR digest before launch. The Swift library never invokes these programs.

```sh
mkdir -p .build/reference
curl -fL https://github.com/tlaplus/tlaplus/releases/download/v1.7.4/tla2tools.jar \
  -o .build/reference/tla2tools.jar
python3 Tools/check-counter.py .build/reference/tla2tools.jar
```

The script accepts `--java /path/to/java`. Each run keeps generated modules, CFG inputs, hashes and logs in a fresh directory under `.build`. It expects two successful four-state runs and three specific failures. Those are the altered guard at 4, deadlock at 3 and the initial-state violation under the shifted substitution.

## Scope

| Area | Available |
|---|---|
| Modules | EXTENDS, variables, nullary operators, named instances, expression substitutions |
| Expressions | Identifiers, unsigned integer literals, selected binary operators, prime, parentheses, IF, tuples, named stuttering frames and qualified references |
| Syntax infrastructure | Raw layouts, typed expression and token views, UTF-8 positions and edits, tree-relative identity, traversal modes, expression rewriting |
| Generation | One conditional layout, a declaration collection and visitor/rewriter dispatch. Run `CodeGeneration/generate.sh` after changing the schema. |
| Reading files | No parser yet. Tests using raw token buffers exercise storage only. |

Use [the SwiftSyntax port notes](Documentation/SwiftSyntax.md) before extending the library. See also [design](DESIGN.md), [plan](Documentation/Plan.md), and [pinned sources](Documentation/References.md). No API stability promise yet.

## License

TLAPlusSyntax is licensed under the [Apache License 2.0 with the Runtime Library Exception](LICENSE.txt). See [NOTICE](NOTICE) for third-party credits and [LICENSES](LICENSES) for upstream terms.
