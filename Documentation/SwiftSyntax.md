# swift-syntax port

TLAPlusSyntax is [swift-syntax 604.0.0](https://github.com/swiftlang/swift-syntax/tree/050f1a346fbbac0ca2cfb15a95274f7bd1cf0ccf)
(`050f1a3`) ported to TLA+. Each module is the swift-syntax module of the same
role, copied and renamed (`Swift` to `TLAPlus`), with Swift's grammar replaced
by the grammar of the TLA+ tools (see [TLA+ tools port](TLATools.md)). The
project imports nothing from swift-syntax; the only exception is the
development check `Tools/Compatibility`, which builds against the toolchain's
own SwiftSyntax to show that both libraries can be used in one program.

Every adapted file keeps its swift-syntax header and adds a line saying it was
adapted for TLAPlusSyntax. The license is in [LICENSES/SwiftSyntax.txt](../LICENSES/SwiftSyntax.txt).
Before changing a ported file, open the upstream file at 604.0.0 and keep its
shape; record any new difference here with the reason.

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
| SwiftSyntaxCompatibility, CustomTraits, Trivia+commentValue | Deprecated Swift renames, Swift declaration traits and Swift doc comments are omitted. |
| EditorPlaceholder | `TokenSyntax.isEditorPlaceholder` recognizes the identifier markers emitted by the missing-node initializers. Typed Swift placeholder expansion is omitted. |
| SyntaxSupport/Traits, generated/SyntaxTraits | `NamedDeclSyntax` covers functions and PlusCal macros, procedures and processes with direct name tokens. `WithStatementsSyntax` uses `StmtListSyntax`. |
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


## Parser (SwiftParser)

`Sources/TLAPlusParser` keeps SwiftParser's infrastructure: `Parser`,
`TokenConsumer`, `TokenSpec`/`TokenSpecSet`, `Lookahead`, `Recovery`,
`LoopProgressCondition`, `TokenPrecedence`, `TriviaParser`,
`IncrementalParseTransition`, `ParseSourceFile`, `CollectionNodes+Parsable`
and the lexer (`Lexer/Cursor`, `Lexeme`, `LexemeSequence`, `Lexer`; Swift's regex
and string-literal lexers are not taken). The grammar files (`TopLevel`, `Declarations`, `Expressions`,
`Names`, `Proofs`, `PlusCal`, `Config`, `ParseAlgorithm`, `Operators`,
`OperatorStack`, `JunctionListContext`) are ports of the TLA+ tools, not of
swift-syntax.

| Upstream | Adaptation |
|---|---|
| Lexer/Cursor | TLA+ tokens; nested `(* *)` comments; columns counted in UTF-16 units with tabs to eight-column stops, as SANY's JavaCC stream does |
| Parser, TokenConsumer | Entry points include `parse(source:)`, `parseAlgorithm(source:)`, `parseAlgorithm(in:)` and `parseConfigFile(source:)` |
| IsValidIdentifier | `String.isValidTLAPlusIdentifier(for:)` uses the TLA+ variable and field-selector productions. |
| StringLiteralRepresentedLiteralValue | A TLA+ string has one token. Decode its six escapes and return nil for malformed literals. |
| CollectionNodes+Parsable, generated/LayoutNodes+Parsable | The PlusCal counterparts of code blocks and statement lists are `BlockStmtSyntax` and `StmtListSyntax`. `ParameterSyntax` and `ProcedureParameterSyntax` use the same productions as operator and PlusCal procedure declarations, including the trailing comma. |
| Expressions (precedence) | No `SequenceExpr` folding pass: the parser reduces operators with SANY's `OperatorStack` while parsing |
| TokenDiagnostic | Kinds are TLA+ lexer errors plus the errors SANY's parser throws (precedence conflict, step levels, `@` misuse, ...), attached to the token SANY reports |

The PlusCal schema keeps the optional `fairKeyword` and `fairnessPlus`
tokens on `AlgorithmBodySyntax` for version 1.5. The previous
`unexpectedBeforeBodyStart` property forwards to the leading recovery
slot. The new initializer parameters have defaults. A forwarding
overload retains the previous signature for clients that store the
initializer as a function.

### Incremental source files

`TopLevel.swift` adapts SwiftParser’s `parseCodeBlockItem` boundary to
complete units in outer and nested modules. Both direct source-file parsing
and the incremental entry points register units. `Parser.swift` stores the reuse
information in `LookaheadRanges`. `IncrementalParseTransition.swift`
checks the original inspected range even after a previous cache hit.
That range includes the remainder of the last inspected line because
longest-match token recognition can read beyond the returned token.

TLA+ junctions depend on the input column and SANY’s `belchDEF` can
mark the next definition while parsing the current one. Reuse requires
matching column, line-start status, nesting level and limit, parser
features and relative definition marker. The parser skips registration
for erroneous units or ambiguous marker state. On a hit it restores the
following marker and lexer history in `Lexer/LexemeSequence.swift`.
When a whole nested module is reused, its children retain their entries
so the next edit can invalidate the module and still reuse unaffected
units inside it.

## Diagnostics (SwiftDiagnostics, SwiftParserDiagnostics)

`TLAPlusDiagnostics` is SwiftDiagnostics renamed. `TLAPlusParserDiagnostics` is
SwiftParserDiagnostics with messages reworded to SANY's, pcal's or TLC's text.
It adds `PlusCalChecks.swift` (pcal's label and statement-sequence checks) and
`ConfigChecks.swift` (TLC's value checks), which run as part of
`ParseDiagnosticsGenerator`.

`ParseDiagnosticsGenerator.swift` retains SwiftParserDiagnostics’ single
argument `diagnostics(for:)` and adds a separate overload for PlusCal options.
Together with `ParserDiagnosticMessages.swift`, `LexerDiagnosticMessages.swift`
and `Lexer/Cursor.swift`, it adapts repairs for split names, duplicate
semicolons and malformed quotes, and identifies missing PlusCal conditions.
A prime after a TLA+ expression remains a postfix operator.

## BasicFormat (SwiftBasicFormat)

`TLAPlusBasicFormat` keeps SwiftBasicFormat's engine (`BasicFormat`,
`Indenter`, `InferIndentation`) with TLA+ spacing and newline rules. It also
owns the columns that decide a parse: junction bullets and the token after a
bullet are aligned, as SANY's `JunctionListContext` requires.

In `BasicFormat.swift`, a leading junction bullet supplies indentation
for its list only. The formatter records the original indentation before
aligning bullets, so another pass does not indent comments and expressions
again. An operator following a finished list must stay at or to the left
of the list's bullet column to preserve grouping. The PlusCal introducers
`--algorithm` and `--fair` stay contiguous for pcal's marker search.

SwiftBasicFormat forces a newline only where Swift's grammar needs a
separator between items. TLA+ needs none between `LET` definitions, before
`IN` or between `CASE` arms (SANY finds a definition by its `==` and an arm by
its `[]`), so those keep the author's lines; when they are broken, the items
are still indented. Module units, proof steps and later junction items keep
their forced newlines. A list's first bullet may stay after the token before
it, as in `Init == /\ x = 0` or `ELSE /\ a`; the later bullets then line up
under it, at its column counted as SANY counts (UTF-16 units, tabs to the next
eight-column stop). Lines the author indented under such a bullet keep their
columns, so when formatting would move the bullet (for example by adding a
space before it), `formatted()` formats again with that bullet on a line of
its own. Ranges are written `1..N` and paired temporal operators
`[]<>P` and `<>[]P`, without spaces, as TLA+ specifications write them.

## Builder (SwiftSyntaxBuilder)

`TLAPlusSyntaxBuilder` is SwiftSyntaxBuilder renamed: string interpolation,
result builders, `ValidatingSyntaxNodes` and convenience initializers, with
TLA+ literals. Interpolation in the middle of a line keeps the line's column,
so an interpolated junction stays aligned. `Syntax+StringInterpolation.swift`
counts the entire line when earlier substitutions precede whitespace.
When a shift changes the tab stops, `Indenter.swift` expands tab trivia
to its width at the original UTF-16 column. This includes tabs between
nested bullets. Shifts by a multiple of eight columns preserve tabs.
`ResultBuilderExtensions.swift` lifts concrete PlusCal statements and
sequences into `StmtListBuilder`. The generator emits statement closures
and preserves the original parameters-only macro builder. Both statement
lists and braced blocks support interpolation.

SwiftSyntaxBuilder's `ValidatingSyntaxNodes.swift` uses `hasError` to decide
when to generate diagnostics. Here, `init(validating:)` also runs the default
diagnostic generator for algorithm and configuration roots. A complete tree
can still violate pcal's label rules or TLC's configuration rules. Validation
throws with the full set of diagnostics if any is an error. Other structurally
clean nodes keep the upstream fast path.

## IDEUtils, test support and performance tests

- `TLAPlusIDEUtils` ports SwiftIDEUtils’ `SyntaxClassification.swift`,
  `SyntaxClassifier.swift` and `Syntax+Classifications.swift`. The categories
  follow TLA+ token kinds. Real numerals use the parent’s child key paths
  to color their three tokens as one literal. The visitor merges adjacent
  runs and keeps upstream behavior at touching token and trivia boundaries.
  PlusCal in module trivia is a comment until parsed as an algorithm.
  `FixItApplier.swift` still requires `@_spi(FixItApplier)`. Name lookup
  falls outside the syntax layer.
- `_TLAPlusSyntaxTestSupport` and `_TLAPlusSyntaxGenericTestSupport` are the
  swift-syntax test support modules renamed.
- `Tests/TLAPlusParserTest` keeps swift-syntax's `assertParse` harness
  (`Assertions.swift`, `ParserTestCase.swift`); its inputs and expectations come
  from the TLA+ tools' test suites (see [TLA+ tools port](TLATools.md)).
- `Tests/PerformanceTest` and `Sources/_InstructionCounter` are swift-syntax's
  performance tests, run on `BPConProof.tla` from tlaplus/Examples.
- `CodeGeneration/Tests/ValidateSyntaxNodes` runs swift-syntax's schema rules;
  its expected failures list the TLA+ exceptions with reasons.
