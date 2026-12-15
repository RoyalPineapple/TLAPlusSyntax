# External client compatibility

Run `Tools/Compatibility/check.sh` from the package root with a Swift toolchain
that includes the host SwiftSyntax libraries. To reuse a completed build, pass
`--built-products` followed by its binary directory.

[SiblingImports.swift](SiblingImports.swift) imports all seven advertised
libraries without SPI alongside SwiftSyntax, SwiftParser, SwiftBasicFormat and SwiftIDEUtils.
[GuideClient](../GuideClient/check.sh) compiles and runs the Swift examples in
the [guide](../../README.md#guide) as a separate client.

| Product | What the clients exercise |
| --- | --- |
| TLAPlusSyntax | Inspect typed nodes, rewrite one token and compare the resulting UTF-8 bytes |
| TLAPlusParser | Parse modules, embedded PlusCal including version 1.5, and TLC configurations |
| TLAPlusSyntaxBuilder | Construct a typed source file from a string literal |
| TLAPlusBasicFormat | Format TLA+ in the same process as SwiftBasicFormat |
| TLAPlusDiagnostics | Consume typed diagnostics and render annotated source |
| TLAPlusParserDiagnostics | Diagnose broken input and check an algorithm with module-specific label options |
| TLAPlusIDEUtils | Classify tokens alongside SwiftIDEUtils and opt into the FixItApplier SPI in the guide |

`FixItApplier` requires `@_spi(FixItApplier) import TLAPlusIDEUtils`, matching
[swift-syntax 604.0.0](https://github.com/swiftlang/swift-syntax/blob/050f1a346fbbac0ca2cfb15a95274f7bd1cf0ccf/Sources/SwiftIDEUtils/FixItApplier.swift#L21-L22).
SPI can change independently of the public API. Syntax classification for
editors would be a separate follow-up.
