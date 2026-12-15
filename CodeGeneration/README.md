# Code generation for TLAPlusSyntax

This package is swift-syntax 604.0.0's `CodeGeneration`, adapted for TLA+.
The first commit that adds it holds the upstream text unchanged, and each
adapted file says so in its header.

- `Sources/SyntaxSupport` is the node schema. `CommonNodes.swift`,
  `DeclNodes.swift`, `ExprNodes.swift` and `ProofNodes.swift` define one node
  per SANY node kind (`tla2sany/st/SyntaxTreeConstants.java`), with children
  in the order of the matching `tla+.jj` production at tlaplus 5e4bb0c. Each
  node's documentation names its SANY kind. `TokenSpec.swift`,
  `KeywordSpec.swift` and `Trivia.swift` hold the TLA+ tokens, reserved words
  and trivia.
- `Sources/generate-tlaplus-syntax` is the generator. Its templates follow
  upstream's one for one (same file names, same order of declarations) and
  write the `generated` folders of `TLAPlusSyntax`, `TLAPlusParser`,
  `TLAPlusParserDiagnostics` and `TLAPlusSyntaxBuilder`. Upstream's
  experimental-feature, renamed-API and DocC index templates are not taken:
  TLA+ has none of those.
- `Sources/Utils` holds the template helpers. `CodeBuilder.swift` replaces
  SwiftSyntaxBuilder: `SourceFile`, `Decl`, `Switch`, `Case` and `IfConfig`
  build text in the shape of upstream's `SourceFileSyntax`, `*DeclSyntax`,
  `SwitchExprSyntax`, `SwitchCaseSyntax` and `IfConfigDeclSyntax` builders.
- `Tests/ValidateSyntaxNodes` runs upstream's naming checks on the schema.
  The expected failures list each TLA+ exception with its reason.
- `generate.sh` runs the generator; `generate.sh --check` generates into a
  scratch folder and fails if any checked-in file differs, as upstream's
  `swift-syntax-dev-utils verify-source-code` does.

Run the generator, then the schema checks:

```sh
swift run --package-path CodeGeneration generate-tlaplus-syntax
swift test --package-path CodeGeneration
```

The generator takes an optional destination (default: the repository's
`Sources`) and `--verbose`. It formats what it writes with `swift format`, then
marks each file `// swift-format-ignore-file` as upstream's are.

Unlike upstream, this package does not depend on swift-syntax, and nothing
in the repository imports it. Where upstream's schema holds swift-syntax
values (`TokenSyntax`, `TypeSyntax`, doc-comment `Trivia`), ours holds plain
strings and `DocComment`. The generator's templates emit text and the output
is formatted with the toolchain's `swift format`.
