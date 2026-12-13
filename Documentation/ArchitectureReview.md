# SwiftSyntax compatibility review

This review describes the implementation in this checkout against pinned SwiftSyntax sources.
[SwiftSyntax at 51d9b4a7](https://github.com/swiftlang/swift-syntax/tree/51d9b4a7d007e6e63c95ab1ce9e34c3cced6ffee), [Source map](SwiftSyntax.md)

The development compatibility check compiles a standalone program using
SwiftSyntax, SwiftParser and all seven public TLA+, PlusCal and TLC
configuration products. Qualified parser, file and token types coexist
in one process. The client edits one occurrence in each syntax, checks
UTF-8 token positions and exact printing, and strictly reparses the edits.
The PlusCal fixture checks contextual field names and the order of mixed
`define` entries. The CFG fixture checks a contextual model value and
preserves the bytes and diagnostic range of an unterminated comment
through recovery and repair. The macOS and Ubuntu jobs use the compiler
host libraries.
[Compatibility check](../Tools/Compatibility/check.sh)

| Upstream location | Current implementation and constraint | Port decision |
|---|---|---|
| SwiftSyntax/Raw/RawSyntaxArena.swift | Upstream allocates nodes in slabs and retains child arenas. The current immutable Swift arrays use an iterative release path to avoid a reproduced 10,000-level destruction crash. | Keep lifetime and deep-release controls. Measure retained memory and compare upstream slab allocation before adopting unsafe storage. |
| SwiftSyntax/Syntax.swift and SyntaxIdentifier.swift | Both representations separate immutable raw storage from absolute position and occurrence identity. Positioned siblings now share a reference to their parent data. Parent lookup is constant time. Module and overlay edits copy the path back up from the selected occurrence. | Measure retained memory and traversal overhead before adopting a slab allocator. Preserve the 20,000-level retained-leaf regression test. |
| SyntaxSupport/DeclNodes.swift, ExprNodes.swift and SyntaxCollectionsFile.swift | Code generation covers fixed expression layouts, import and variable lists, constant and recursive signatures, symbolic and ordinary operator definitions, indexed functions, theorems, individual PlusCal statements and eight PlusCal collections. The positioned declaration list caches decoded declaration values. | Preserve token separators, missing children and trivia when extending generated views. |
| SyntaxVisitorFile.swift and SyntaxRewriterFile.swift | Generated visitor dispatch covers expression nodes, positioned layout views, EXCEPT paths and the PlusCal node kinds listed in the [overlay schema](../CodeGeneration/Sources/generate-pluscal-syntax/main.swift). The iterative walker balances post-visits after skipped subtrees and visits tokens. Token, expression and operator or function definition callbacks run in postorder from expression or module roots. Grouping follows TLA+ precedence intervals. The builder adds comment and layout checks. | Extend dispatch to the remaining declarations and collections as they gain lightweight positioned views. Retain the explicit stack for deep trees. |
| SwiftParser/Recovery.swift and SwiftParserDiagnostics/ParseDiagnosticsGenerator.swift | Missing nodes are zero-width. Unexpected text retains original bytes. The reader emits diagnostics during parsing and can abandon an ambiguous suffix. A separate pass projects selected delimiter insertion fix-its. | Preserve source bytes and strict rejection while extending local synchronization. |
| SwiftParser/IncrementalParseTransition.swift | The document API reuses unchanged outer modules after checking concurrent edits and rescanning headers. Opt-in reuse within an edited module is limited to complete, newline-led operator declarations in an unchanged suffix reached by the parser. Stale input or prior diagnostics trigger a full parse. | Compare reuse with a full parse, including layout-sensitive junctions and comments. |
| SwiftSyntaxBuilder/Syntax+StringInterpolation.swift and ResultBuildersFile.swift | Module and expression-list builders use Swift result builders. The parser-backed builder validates typed expression template holes by parenthesizing them and checking shape and UTF-8 ranges. | Preserve token, comment and grouping boundaries as construction coverage grows. |

The Examples job checks exact printing, coordinates, traversal and edits
of parsed source. Fresh typed construction with authored layout has its
own reparse and shape checks. Separate SANY runs assess acceptance of
the actual bytes. [Coverage](Coverage.md), [0.0.6 development evidence](Handoff.md#evidence-at-the-006-baseline)

## Lexical and construction boundaries

The byte lexer lives inside `TLAPlusParser`. The PlusCal parser uses it in
bounded comment regions and the configuration parser classifies its tokens
in directive context. ASCII names use letters, digits and underscores
and require a letter. TLA+ and PlusCal also accept the standalone names
`ℕ`, `ℤ` and `ℝ` from the newer grammar. Configuration names retain
their ASCII spelling rules. The lexer also recognizes selected Unicode
operator aliases and retains UTF-8 in strings and comments. Trivia precedes
the following token. TLA+ positions count UTF-8 bytes, while junction
columns count Unicode scalars with eight-column tab stops. The TLA+ reader
caps diagnostics at 100 and group nesting at 128.
[Lexer and incremental architecture](SwiftSyntax.md), [Configuration limits](Configuration.md#limits-and-validation)

`StringLiteralExprSyntax(content:)` and `ExprSyntax.string(_:)` emit one
quoted token, escaping quotation marks, backslashes, line feeds, carriage
returns, tabs and form feeds. The lexer retains written escapes and
diagnoses malformed strings. Reference string cases have separate
coverage. [Expression coverage](ExpressionCoverage.md)

`TLAPlusSyntax` provides structural construction. `TLAPlusSyntaxBuilder`
uses the native parser for checked interpolation, authored junctions
and declaration boundaries, infix layout and final module validation.
Templates verify each parenthesized expression hole. Exact construction
uses explicit trivia, including element or body trivia at supported
seams. [Expression builders](../README.md#expression-builders)

## Declaration insertion and proof parsing

The generated `DeclListSyntax` retains its positioned node, including parent
and occurrence identity. Module insertion and replacement reuse surrounding
layouts and assign a fresh revision. To insert before the footer, use the
declaration list's `endIndex` with `ModuleSyntax.inserting`.
Decoding the edited list still visits all declarations because `DeclSyntax`
is a value enum. The visitor carries positioned module and declaration-list
views through their enter and exit callbacks. A typed module supplies its
decoded declarations, including nested modules. A type-erased root uses the
normal validating cast. An uncastable wrapper leaves its raw children
available for traversal. The builder also checks selected
LET member edits and outer-module replacement in a document against the
reparsed layout. [Module and LET edit coverage](ModuleCoverage.md)

Checkpoint 19 introduced an explicit stack for numbered proof levels. The level is part of TLA+ syntax, so the parser must match each QED with its enclosing proof and return a lower marker to the caller. A 64-level positive and a 1,024-level recovery control protect that boundary. The generated visitor exposes terminal proofs, structured proofs and
positioned proof steps. Use the `ProofSyntax` choice to inspect the proof
attached to a theorem or step. Step field accessors remain handwritten.

## PlusCal visitors and construction

`PlusCalSyntaxVisitor` inherits the generated TLA+ visitor and uses the same iterative walk. The TLA+ product has no dependency on the overlay. When its switch reaches an unhandled kind, a package-only protocol passes the occurrence to the generated PlusCal switch. An ordinary TLA+ visitor still descends into the embedded expressions. Skipping children retains a balanced post-visit, even for identical calls in the same statement list. The overlay's physical file container is separate from the typed algorithm, so the entry point is `visitor.walk(algorithm)`.

Constructors check the dialect of child statements at each compound boundary. Labels take their statement's dialect. An explicit C-style or P-style body rejects incompatible compound children. The single-loop convenience initializer follows the loop's spelling. This restriction prevents the builder from emitting a mixture of braces and keyword boundaries that the parser cannot read back.

## Whole documents

SwiftParser parses the entire file into a root with an EOF token. The opt-in `Parser.parseDocument(source:)` entry point follows this convention. A TLA+ source can include prose and several outer modules, so the document root retains their ordered ranges and the EOF owns final trivia. Extramodular text has its own token kind. `Parser.parse(source:)` targets the single-module layout. `requireSingleCompleteModule()` checks it strictly. A document module has no individual EOF, so strict extraction and printing of a standalone module remain separate operations.

Expression and declaration fragments have independent roots and EOF
tokens. `syntaxTextBytes` preserves trailing trivia and unexpected source.
`requireCompleteSyntax()` checks the whole fragment before returning its
typed production. When composing fragments into a module, carry EOF
trivia explicitly to the next source boundary.
[Fragment reading](../README.md#parsing-source-fragments), [Module composition](../README.md#combining-typed-declarations-with-existing-source-sections)
