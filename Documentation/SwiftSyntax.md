# SwiftSyntax port policy

Use the [SwiftSyntax source at 51d9b4a7](https://github.com/swiftlang/swift-syntax/tree/51d9b4a7d007e6e63c95ab1ce9e34c3cced6ffee) as the implementation baseline. When facing a design question, open the corresponding upstream file first. Prefer the same type names, call shapes, file layout, tests and generation workflow. Preserve the upstream implementation where it applies. Document a deviation with the language requirement or failing test that necessitates it.

## Provenance

The following files come from [Sources/SwiftSyntax](https://github.com/swiftlang/swift-syntax/tree/51d9b4a7d007e6e63c95ab1ce9e34c3cced6ffee/Sources/SwiftSyntax). The original headers and [Apache 2.0 license with Runtime Library Exception](../LICENSES/SwiftSyntax.txt) are retained.

| Upstream | Local | Adaptation |
|---|---|---|
| AbsolutePosition.swift, SourceLength.swift, SourcePresence.swift, SyntaxHashable.swift | Same filenames in Sources/TLAPlusSyntax | Unchanged |
| AbsoluteSyntaxInfo.swift | Same | Checked Int offsets and counts |
| generated/syntaxNodes/SyntaxNodesJKLMN.swift, MemberAccessExprSyntax | QualifiedReference.swift | TLA+ qualification uses `!` and an identifier or a symbolic operator as its member. |
| SyntaxIdentifier.swift | Same | Retained tree revision identity and Int index. Opaque reconstruction omitted. |
| SyntaxTreeViewMode.swift | Same | Internal raw tokens and unexpected-token representation |
| SourceEdit.swift | Same | Removed deprecated initializers. Standard Range construction. |
| Syntax.swift | Same | Adapted root, parent and absolute-position access to Swift value cursors. |
| Trivia.swift, generated/TriviaPieces.swift | Trivia.swift | Leading bytes remain available on tokens. Structured trivia preserves nested TLA+ comments, CRLF and unexpected bytes. |
| generated/syntaxNodes/SyntaxNodesQRS.swift, SyntaxCollection.swift | ModuleAssembly.swift | The module frame carries both delimiters, ordered declarations, and optional end-of-file trivia. Imports and declarations are edited by occurrence. |
| generated/syntaxNodes/SyntaxNodesQRS.swift, SequenceExprSyntax | JunctionList.swift | TLA+ alternates bullets and operands. Construction and insertion align bullets by Unicode scalar columns and eight-column tabs. |
| .swift-format | .swift-format | Unchanged repository formatting configuration |

The generator is a small Swift program with checked-in output. The reader ports and their adaptations are recorded below. Before adding an upstream file, record its revision, preserve the header, mark adaptations in the file and update this table. Original work uses the [same license and exception](../LICENSE.txt).

The optional `TLAPlusSyntaxBuilder` target adapts SwiftSyntaxBuilder's
`ListBuilder.swift` and `Syntax+StringInterpolation.swift` at the pinned
revision. TLA+ argument lists currently store ordered expression arrays.
Templates use a throwing initializer to report invalid syntax and check
each parenthesized expression hole. Raw interpolation is intentionally
absent. Parsing is confined to the builder and parser products.

## CodeGeneration at 604.0.0

The 0.2.0 port starts from the schema half of [swift-syntax 604.0.0](https://github.com/swiftlang/swift-syntax/tree/050f1a346fbbac0ca2cfb15a95274f7bd1cf0ccf/CodeGeneration). `CodeGeneration/` was first committed unchanged, so `git log -p CodeGeneration` shows every adaptation. The project takes no dependency on swift-syntax: code is ported by copying and renaming, never imported.

| Upstream | Adaptation |
|---|---|
| SyntaxSupport/AttributeNodes, AvailabilityNodes, CompilerNodes, GenericNodes, PatternNodes, StmtNodes, TypeNodes | Removed: Swift-only node groups |
| SyntaxSupport/CommonNodes, DeclNodes, ExprNodes | Replaced by the TLA+ schema, one node per SANY node kind, plus ProofNodes |
| SyntaxSupport/SyntaxNodeKind, SyntaxNodes | TLA+ kinds; base kinds are `decl`, `expr` and `proof` |
| SyntaxSupport/TokenSpec, KeywordSpec, Trivia, Traits, BuilderInitializableTypes, ExperimentalFeatures | TLA+ tokens, reserved words, trivia (nested `(* *)`, `\*`, module prose) and traits; no experimental features |
| generate-swift-syntax | `generate-tlaplus-syntax`: templates rewritten as text with TLAPlusSyntax names; no swift-argument-parser (reads `CommandLine.arguments`); nodes split into three files by first letter instead of nine; ExperimentalFeatures, Renamed* and DocC index templates not taken |
| Utils | SwiftSyntaxBuilder replaced by `CodeBuilder.swift` (text builders); `CodeGenerationFormat` replaced by `swift format`; child-history `InitParameterMapping` not taken (no child history) |
| SyntaxSupport (all files) | No swift-syntax import: `TokenSyntax`, `TypeSyntax` and attribute values are `String`; doc-comment `Trivia` is `DocComment` (Utils.swift) |
| Tests/ValidateSyntaxNodes | Keyword children are named after the lowercased spelling; expected failures list the TLA+ exceptions |

## Runtime at 604.0.0

`Sources/TLAPlusSyntax` is swift-syntax 604.0.0's `Sources/SwiftSyntax`, renamed, plus the generated nodes. `_TLAPlusSyntaxCShims` is `_SwiftSyntaxCShims` with only the atomics and platform mutex the runtime uses. Adaptations:

| Upstream | Adaptation |
|---|---|
| SwiftSyntaxCompatibility, EditorPlaceholder, CustomTraits, Trivia+commentValue | Not taken: deprecated Swift renames, `<#placeholder#>` editing, trait conformances for Swift declarations, Swift doc comments |
| Convenience | Literal values for TLA+ numbers (`\b`, `\o`, `\h`) and decimals; Swift-only conveniences dropped |
| Identifier | No backticks or `$0` identifiers in TLA+ |
| MissingNodeInitializers | Missing declarations, expressions, proofs and syntax |
| SourceLocation | No `#sourceLocation`: presumed locations equal physical ones |
| RawSyntax | No `hasSequenceExpr` flag: the parser resolves precedence as SANY does |
| Trivia, SourceLocation | TLA+ trivia pieces (module prose; no doc comments, vertical tabs, backslashes or pounds) |

Deliberate differences from SANY's tree, recorded in the node documentation:

- `moduleHeader` keeps `----`, `MODULE` and the closing dashes as separate tokens; SANY lexes `---- MODULE` as one token.
- `terminalProof` (OBVIOUS, OMITTED) and `byProof` (BY) split SANY's single N_TerminalProof kind, so each has fixed slots.
- `exceptFieldComponent` and `exceptIndexComponent` split N_ExceptComponent for the same reason.

## Standalone productions

The fragment entry points follow SwiftParser's `SyntaxParseable` and
`generated/LayoutNodes+Parsable.swift` at the pinned revision. The protocol
lives in the parser product. TLA+ fragments use a separate result root so
the end-of-file token, remaining trivia, unexpected source and diagnostics
can survive independently of the typed expression or declaration.

## Delimiter fix-its

`TLAPlusParser/ParseDiagnosticsGenerator.swift` adapts the tree walk in
[`SwiftParserDiagnostics/ParseDiagnosticsGenerator.swift`](https://github.com/swiftlang/swift-syntax/blob/51d9b4a7d007e6e63c95ab1ce9e34c3cced6ffee/Sources/SwiftParserDiagnostics/ParseDiagnosticsGenerator.swift).
The parser already produces diagnostics. An optional second pass pairs a
diagnostic with a recovered closing delimiter and suggests a UTF-8 insertion
only when the position and enclosing syntax are unambiguous. The original
diagnostics and source bytes remain available. Callers choose which edits to apply.

## Current differences to keep visible

- `RawSyntaxArena` holds contiguous Swift child records rather than upstream's pointer allocator and C shims. The original individually nested array prototype crashed in `swift_arrayDestroy` at 10,000 levels. The current version drains uniquely owned child layouts iteratively. Preserve that test and the shared-child lifetime test in any allocator port.
- `SyntaxDataArena` retains the root. Positioned `SyntaxData` stores the SwiftSyntax parent link. Siblings share one ARC-managed `SyntaxDataReference` per child enumeration. Unique parent chains drain iteratively on teardown. The local raw records contain Swift references, so the upstream trivial-data slab layout would require a storage migration. Child buffers remain uncached. See the [benchmark results](../Tools/Benchmarks/README.md).
- `SyntaxProtocol` covers positioned declarations and collections as
  well as modules, expressions and tokens. `DeclSyntax` describes
  declaration alternatives. Trivia lives on the following token and is
  exposed as bytes or structured `Trivia`.
- `SyntaxVisitor` uses iterative typed callbacks. `SyntaxRewriter`
  applies expression callbacks in postorder from either an expression or
  module root. The builder's checked module rewrite validates each graft
  and the final module's layout. [Module rewriting](../README.md#rewriting-expressions-throughout-a-module)
- A client's origin table should key off `SyntaxIdentifier` in the current tree. Use raw UTF-8 positions for external diagnostics. A new tree has new identifiers.

## Porting workflow

Extend the SwiftParser cursor, lexeme sequence, token consumption and progress checks using TLA+ grammar rules. Keep the community grammar as an independent comparison. Every new typed wrapper should be generated from the schema where practical. Run the existing public Counter client unchanged after each port.

## Reader ports at 51d9b4a7

| Upstream source | Destination and adaptations |
|---|---|
| SwiftSyntax/SourceLocation.swift | TLAPlusSyntax/SourceLocation.swift retains binary search, clamping and UTF-8 column semantics. Index CR, LF and CRLF from source bytes. No Swift virtual file directives. |
| SyntaxNodesFile.swift, generated/syntaxNodes/SyntaxNodesQRS.swift | CodeGeneration emits failable typed views, typed visitor dispatch for expressions and positioned layouts, and expression rewriter dispatch. The existing module owns the single EOF so standalone module edits retain final comments. Diagnostics are stored on the root arena to survive a typed cast. |
| SwiftParser/Lexer/{Cursor,Lexeme,LexemeSequence,Lexer}.swift, UnicodeScalarExtensions.swift | TLAPlusParser/Lexer uses owned bytes and integer cursors, single-token strings, nested comments and TLA+ spellings. Trivia precedes the following token. The finite sequence emits EOF once. |
| SwiftParser/IncrementalParseTransition.swift and ParseSourceFile.swift | TLAPlusParser adapts the result, transition, concurrent edit validation and callback to whole document modules. The result retains original bytes so stale edits can trigger a full parse. |
| SwiftParser/{Parser,ParseSourceFile,TokenConsumer,TopLevel,LoopProgressCondition,Recovery,Expressions}.swift | TLAPlusParser consumes lexemes into the existing raw layouts. TLA+ operator ranks in the supported slice are fixed, so the sequence reduces during parsing. Unsupported regions are retained as unexpected nodes. |

The optional comparison programs and checked-out third-party reference sources are separate from the library products.

## Embedded syntax and expression extensions

The PlusCal syntax views adapt the fixed layouts and casts of SwiftSyntax's SyntaxNodesFile.swift. The parser for both dialects adapts SwiftParser's Parser.swift and TokenConsumer.swift. The shared parser uses a bounded array slice so byte offsets remain relative to the containing file. Its lexer reports complete outer comment ranges and distinguishes an unterminated outer comment from its final nested closer. The PlusCal view keeps the bytes outside that range uninterpreted.

The expression stack replaces recursive grouping after a reproducible Debug stack overflow on the 2,048-parenthesis fixture. Each group, tuple, conditional and junction has a bounded frame. The infix table uses the [pinned SANY definitions](References.md) for aliases and precedence intervals. The layout column follows JunctionListContext's scalar counting, with tabs advanced to eight-column stops. Physical source positions always count UTF-8 bytes.

The lexer tests follow SwiftParserTest/LexerTests.swift with Swift Testing assertions. The local generator still emits Swift source without a development dependency. It generates expression views, dispatch, a positioned declaration list, EXTENDS and VARIABLE(S) layouts, the conditional initializer and infix data. It also generates positioned fields for infix, prefix and postfix operator definitions, including the defining `==` token. Their constructors use the operator vocabulary from the expression layer. The spelling of unary minus in a definition is `-.`.

The PlusCal generator adapts `SyntaxSupport/StmtNodes.swift` and `SyntaxNodesFile.swift` from the same revision. It emits checked layouts and constructors for `skip`, `return`, `goto`, `assert` and `print`. In PlusCal a return statement has no expression and statements own their optional semicolon. The template also adapts `SyntaxVisitorFile.swift` for PlusCal. See the [overlay dispatch notes](ArchitectureReview.md#pluscal-visitors-and-construction). One generation check verifies the TLA+, PlusCal and TLC generated sources. Compound PlusCal statements and most other TLA+ declarations still have handwritten fields.

Visitor generation follows SwiftSyntax's `SyntaxVisitorFile.swift`.
Generated switches call the typed visit and post-visit methods. The walker
uses positioned children directly. The declaration list separately caches
decoded members for collection access.

The token, expression and definition rewriter follows SwiftSyntax's generated SyntaxRewriter pattern of rebuilding changed paths. Its explicit stack visits local declaration bodies as well as direct operands. An unchanged rewrite preserves the original positioned root. The generated function evaluation and operator application views adapt the called-expression and argument layouts of SyntaxSupport/ExprNodes.swift, using explicit TLA+ separators.

## Expression construction and trivia

The postfix initializer follows the operand and operator order in SwiftSyntax's
`SyntaxNodesOP.swift`. The symbolic postfix enum is shared with the parser,
and prime retains its separate expression kind. As in SwiftSyntax's
`SyntaxProtocol.trimmed`, `ExprSyntax.trimmed` detaches the expression from
its parent. The TLA+ lexer attaches inter-token trivia to the following token,
so only the first token's leading trivia needs removal. The PlusCal controls
use this operation to group an expression without reformatting its interior.

## Incremental document parsing

`Parser.parseDocumentIncrementally` accepts sorted, nonoverlapping edits in the previous revision’s UTF-8 coordinates. It checks untouched spans and replacements against the new buffer. Invalid offsets, inconsistent bytes or a previous diagnostic force a full document parse. Reuse excludes edits touching either edge of a module. The scanner still discovers every new header, so an inserted comment opener can conceal an otherwise unchanged sibling.

A complete outer module ends at its own closing delimiter. Its parse starts with a fresh parser and consumes no following trivia. This boundary permits reuse without per-node lookahead lengths. The new tree references immutable raw layouts and assigns a fresh revision. The callback receives occurrences from the previous tree. No chain of previous source trees is stored in the result.

Pass `reuseUnchangedDeclarations: true` to include complete, newline-led operator declarations after the final edit inside an outer module's declaration list. The unchanged suffix covers forward lookahead, and owned line trivia preserves the columns the expression parser sees. The current module parser must reach the mapped declaration boundary at outer depth. The strict single-module entry point and PlusCal overlays continue to parse their full input. [SwiftParser's incremental node lookup](https://github.com/swiftlang/swift-syntax/blob/51d9b4a7d007e6e63c95ab1ce9e34c3cced6ffee/Sources/SwiftParser/IncrementalParseTransition.swift#L184-L223)

The document edit runner compares every node’s kind, ranges, child count and token presence against a full reparse. It also checks exact output, diagnostics, fresh IDs and the set of sibling modules reported as reused.

## TLC configuration files

The configuration products share the positioned tree, raw layouts and
SwiftParser-style lexer cursor. `TLCParser/Lexer.swift` classifies words
according to the configuration grammar. It consumes the shared lexeme
sequence directly, so reading a configuration does not parse a TLA+ module.
`TLCSyntax` has no parser dependency. The generated directive vocabulary
and visitor follow the pinned `KeywordFile.swift` and `SyntaxVisitorFile.swift`
templates. The visitor uses the same iterative walk and typed dispatch as
the PlusCal overlay. A configuration has an independent file root and EOF.
