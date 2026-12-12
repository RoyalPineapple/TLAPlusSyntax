# SwiftSyntax port policy

Use the [SwiftSyntax source at 51d9b4a7](https://github.com/swiftlang/swift-syntax/tree/51d9b4a7d007e6e63c95ab1ce9e34c3cced6ffee) as the implementation baseline. When facing a design question, open the corresponding upstream file first. Prefer the same type names, call shapes, file layout, tests and generation workflow. Preserve the upstream implementation where it applies. Document a deviation with the language requirement or failing test that necessitates it.

## Provenance

The following files come from [Sources/SwiftSyntax](https://github.com/swiftlang/swift-syntax/tree/51d9b4a7d007e6e63c95ab1ce9e34c3cced6ffee/Sources/SwiftSyntax). The original headers and [Apache 2.0 license with Runtime Library Exception](../LICENSES/SwiftSyntax.txt) are retained.

| Upstream | Local | Adaptation |
|---|---|---|
| AbsolutePosition.swift, SourceLength.swift, SourcePresence.swift, SyntaxHashable.swift | Same filenames in Sources/TLAPlusSyntax | Unchanged |
| AbsoluteSyntaxInfo.swift | Same | Checked Int offsets and counts |
| SyntaxIdentifier.swift | Same | Retained tree revision identity and Int index. Opaque reconstruction omitted. |
| SyntaxTreeViewMode.swift | Same | Internal raw tokens and unexpected-token representation |
| SourceEdit.swift | Same | Removed deprecated initializers. Standard Range construction. |
| Syntax.swift | Same | Adapted root, parent and absolute-position access to Swift value cursors. |
| .swift-format | .swift-format | Unchanged repository formatting configuration |

The remaining implementation was written for this package. The generator is currently a small Swift program with checked-in output. Upstream code generation templates and SwiftParser internals remain to be ported. Before adding an upstream file, record its revision, preserve the header, mark adaptations in the file and update this table. The choice of license for original work remains with the project owner.

## Current differences to keep visible

- `RawSyntaxArena` holds contiguous Swift child records rather than upstream's pointer allocator and C shims. The original individually nested array prototype crashed in `swift_arrayDestroy` at 10,000 levels. The current version drains uniquely owned child layouts iteratively. Preserve that test and the shared-child lifetime test in any allocator port.
- `SyntaxDataArena` retains the root. `Syntax` carries a value cursor and can recover a parent by walking from the root. This costs more than SwiftSyntax's cached parent reference. Revisit when moving in the upstream allocator.
- `SyntaxProtocol` currently covers modules, expressions, typed expression views and tokens. Several declaration constructors are still plain values. Trivia is stored as bytes on the leading token. Declared token kinds and operator families are a subset.
- `SyntaxVisitor` uses SwiftSyntax-style callbacks and iterative walking. `SyntaxRewriter` currently rewrites expressions in postorder. Upstream's full rewriting and trivia interfaces are still pending.
- A client's origin table should key off `SyntaxIdentifier` in the current tree. Use raw UTF-8 positions for external diagnostics. A new tree has new identifiers.

## Next port

Start with SwiftParser's cursor, lexeme sequence, token consumption and progress checks. Substitute the TLA+ token vocabulary and layout rules where the grammar differs. Keep the community grammar as an independent comparison. Every new typed wrapper should be generated from the schema where practical. Run the existing public Counter client unchanged after each port.

## Reader ports at 51d9b4a7

| Upstream source | Destination and adaptations |
|---|---|
| SwiftSyntax/SourceLocation.swift | TLAPlusSyntax/SourceLocation.swift retains binary search, clamping and UTF-8 column semantics. Index CR, LF and CRLF from source bytes. No Swift virtual file directives. |
| SyntaxNodesFile.swift, generated/syntaxNodes/SyntaxNodesQRS.swift | CodeGeneration emits failable typed views and expression visitor/rewriter dispatch. The existing module owns the single EOF so standalone module edits retain final comments. Diagnostics are stored on the root arena to survive a typed cast. |
| SwiftParser/Lexer/{Cursor,Lexeme,LexemeSequence,Lexer}.swift, UnicodeScalarExtensions.swift | TLAPlusParser/Lexer uses owned bytes and integer cursors, single-token strings, nested comments and TLA+ spellings. Trivia precedes the following token. The finite sequence emits EOF once. |
| SwiftParser/{Parser,ParseSourceFile,TokenConsumer,TopLevel,LoopProgressCondition,Recovery,Expressions}.swift | TLAPlusParser consumes lexemes into the existing raw layouts. TLA+ operator ranks in the supported slice are fixed, so the sequence reduces during parsing. Unsupported regions are retained as unexpected nodes. |

The optional comparison programs and checked-out third-party reference sources are separate from the library products.
