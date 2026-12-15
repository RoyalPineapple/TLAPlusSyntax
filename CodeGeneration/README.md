# Code generation for TLAPlusSyntax

This package is the schema half of swift-syntax 604.0.0's `CodeGeneration`,
adapted for TLA+.
The first commit that adds it holds the upstream text unchanged, and each
adapted file says so in its header.

- `Sources/SyntaxSupport` is the node schema. `CommonNodes.swift`,
  `DeclNodes.swift`, `ExprNodes.swift` and `ProofNodes.swift` define one node
  per SANY node kind (`tla2sany/st/SyntaxTreeConstants.java`), with children
  in the order of the matching `tla+.jj` production at tlaplus 5e4bb0c. Each
  node's documentation names its SANY kind. `TokenSpec.swift`,
  `KeywordSpec.swift` and `Trivia.swift` hold the TLA+ tokens, reserved words
  and trivia.
- `Tests/ValidateSyntaxNodes` runs upstream's naming checks on the schema.
  The expected failures list each TLA+ exception with its reason.
- `Legacy/` holds the script generators that produce the current 0.1 nodes.
  `generate.sh` runs them.

The generator and its templates are ported in phase 3, from swift-syntax
604.0.0's templates but rewritten with TLAPlusSyntax names (modules, imports,
file names and headers). Until then this package holds the schema and its
checks:

```sh
swift test --package-path CodeGeneration
```

Unlike upstream, this package does not depend on swift-syntax, and nothing
in the repository imports it. Where upstream's schema holds swift-syntax
values (`TokenSyntax`, `TypeSyntax`, doc-comment `Trivia`), ours holds plain
strings and `DocComment`. The generator's templates emit text and the output
is formatted with the toolchain's `swift format`.
