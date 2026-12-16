# TLA+ tools port

The grammar of TLAPlusParser is ported from the TLA+ tools at
[tlaplus master 5e4bb0c](https://github.com/tlaplus/tlaplus/tree/5e4bb0c6d36f18541dce9c5b22bc077b8445d5ff)
(MIT License, [LICENSES/TLAPlus.txt](../LICENSES/TLAPlus.txt)). The same
revision, as the snapshot jar `tla2tools-1.8.0-20261215.021118-145`, is the
reference every check compares against. Each ported file names the Java
sources and methods it ports in its header.

## Ported sources

| Reference | Local | Notes |
|---|---|---|
| SANY `javacc/tla+.jj` | `TopLevel`, `Declarations`, `Expressions`, `Names`, `Proofs` in Sources/TLAPlusParser | Functions name the productions they port. `belchDEF` lookahead decides where a definition ends. |
| SANY `Operators.java`, `Operator.java` | `Operators.swift` | Operator spellings, synonyms, precedence intervals and associativity. |
| SANY `OperatorStack.java` | `OperatorStack.swift` | Precedence is resolved while parsing, as SANY does; a conflict is a diagnostic on the token SANY reports. |
| SANY `JunctionListContext.java` | `JunctionListContext.swift` | Bullet alignment; columns in UTF-16 units, tabs to eight-column stops. |
| SANY proof level checks in `tla+.jj` | `Proofs.swift` | `pushProofLevel`, `popProofLevel`, `correctLevel`, `beginsProof`. |
| pcal `ParseAlgorithm.java` | `PlusCal.swift` | Both dialects. The parser stops at the algorithm's end, like pcal. |
| pcal `trans.java` | `ParseAlgorithm.swift` | Algorithm and translation markers, nested comment termination and text following the closing comment. |
| pcal `trans.java`, `ParseAlgorithm.FindToken`, `ProcessOptions`, `getAlgorithm` and `PcalParams.VersionToNumber` | `ParseAlgorithm.swift`, `PlusCal.swift`, `PlusCalOptions+Module.swift` | Module options select the body grammar and label checks. |
| pcal label and statement checks | `PlusCalChecks.swift` in TLAPlusParserDiagnostics | Missing and misplaced labels, label names, statement sequences; `PlusCalOptions.addsLabels` is `-label`. |
| TLC `ModelConfig.java` | `Config.swift` | `parse` and `parseValue`. |
| TLC value checks | `ConfigChecks.swift` in TLAPlusParserDiagnostics | 32-bit integers, no string escapes, no negative literals. |

The parser follows SANY's `isLabel` check for unqualified names and
label arguments. During recovery it reduces pending postfix operators
before inserting a missing infix operator. Proof step references follow
`PrimitiveExp`, with numeric levels limited to Java's signed 32-bit range.

In a fairness expression such as `WF_[A]_v(B)`, SANY's `FairnessHook`
takes the last argument clause from the action's subscript. The Swift
parser follows the chain of action subscripts to recover that clause.
An explicit second clause leaves the first attached to the subscript
so all tokens remain in the tree.

For placement, pcal reads physical lines and removes the contents of an
existing translation before looking for the algorithm. The Swift port
recognizes LF, CRLF and CR and skips those translation lines in place.
This keeps the marker's UTF-8 offset relative to the original module, even
when tabs or multibyte characters precede it.

### Recovery while editing

The reference parsers can stop at an error. The Swift parser must retain
the original bytes and leave later declarations available to clients.

- If an operand is required and SANY's definition lookahead has marked
  `x +` followed on the next line by `Good == 42` as an infix definition,
  recover at `Good`. After a complete expression the multiline infix
  definition remains valid.
- In a configuration, a directive keyword can itself be a value. Recover
  at a line-start keyword followed by a lone name when consuming the
  keyword would strand that name without a binder. Keep non-identifier
  tokens in identifier-only slots such as a module scope as unexpected
  syntax, so printing the tree retains them.

## Deliberate differences

These change the tree's shape. Only the `ModelConfig` name rule also changes what is accepted:

- `moduleHeader` keeps `----`, `MODULE` and the closing dashes as separate
  tokens; SANY lexes `---- MODULE` as one token.
- `terminalProof` (OBVIOUS, OMITTED) and `byProof` (BY) split SANY's
  N_TerminalProof, and `exceptFieldComponent` and `exceptIndexComponent` split
  N_ExceptComponent, so that each node has fixed slots.
- In `[A]_v(x)`, SANY's tree ends the subscript at `v` and drops `(x)`;
  TLAPlusSyntax keeps `v(x)` as an operator application. This is the one
  entry in the master baselines.
- `ModelConfig` takes whatever token comes next as a name (`tt.image`).
  TLAPlusSyntax takes identifiers, numbers, strings and operator symbols
  (`++ <- PlusPlus`, `Plus <- +`), and reports punctuation or a TLA+ keyword
  in that place as unexpected, so that a name keeps a typed token. No
  configuration in TLC's tests or tlaplus/Examples uses one.
- PlusCal and `.cfg` files share the TLA+ schema and parser ("one tree, one
  parser"), where the tools have three separate parsers.

### PlusCal module options

`Parser.parseAlgorithm(in:)` reads the first `PlusCal options` declaration
in the file, including text after the algorithm. Version 1.5 permits
`fair` or `fair+` before a uniprocess body in either dialect. This is
independent of a `--fair algorithm` marker or a fair process.
`Parser.parseAlgorithm(source:)` parses standalone text with the default
grammar. Pass `PlusCalOptions(in:)` to diagnostics to honor `label`.
The parser leaves command-line option errors and translation to pcal.

### Standalone PlusCal fragments

`PlusCal.swift` uses `ParseAlgorithm.GetStmtSeq` for standalone statement
lists. A standalone braced block selects `GetCStmtSeq` even after a label.
Other standalone statements use p-syntax. The enclosing algorithm still
chooses the dialect when parsing a whole algorithm.

### Diagnostics

`ParseAlgorithm.getAlgorithm` checks duplicate macros, expands calls
and adds labels. The Swift checker follows `ExpandMacrosInStmtSeq`,
`ExpandMacroCall` and `InnerAddLabels` locally. It needs the macro's arity
and substituted variables to check whether two assignments require
separate labels. As in `GetMacro`, a macro body expands against earlier
declarations only. Substitution reaches assignments inside nested
statement sequences before label checks run. `GetEither` checks the
first arm as well as each subsequent arm. A comma in a call or procedure
parameter list requires another argument or parameter. A missing label inside a macro points at its statement
with a note at the call. Resolving a procedure declaration is downstream
work, as recorded for `bug-05-12-10` in the PlusCal comparison.

The first-error comparison records four deliberate location differences.

| Input | Swift location | Reference location |
|---|---|---|
| QuestionOp | Invalid `?` | Space after it where JavaCC fails |
| CMissingSemi | Before the next assignment | After pcal reads its name into the preceding expression |
| DefineKeywordHead | Start of the malformed definition | Following `begin` |
| WithBindingNoProgress | Invalid binding name `]` | Following `{` where pcal expects a binder |

A diagnostic can highlight the next token while its fix inserts punctuation
before a newline. Operator messages use the source spelling and explain
grouping. Several pcal messages listing missing labels become separate
diagnostics. Swift keeps coordinates in the diagnostic and avoids embedding
Java exceptions in the message. Some reference errors only supply a line
or start position, so those comparisons cannot establish full range parity.

The [comparison report](../Tools/DiagnosticComparison) preserves the raw
messages. These are the remaining wording differences by input.

| Inputs | Reason |
|---|---|
| AndOr, ChainEq, ChainImp, ChainLt, CupCap, DotDotChain, EqualityChain, Equiv, OrAnd, PowAssoc, Precedence, SetDiff | Show the operator as written and suggest parentheses. |
| MissingBody, TrailingToken, MissingOperand, Junction, UTF16, ProofLevel | Name the unexpected syntax, expected expression or bad proof level. The highlight supplies the token location. |
| QuestionOp, UnterminatedComment | Report the lexical fault directly. |
| LargeInteger, NestedSets, StringEscape | Explain TLC’s integer limit, identify the invalid `<<` before the ensuing missing brace, or report the escape separately from its line. |
| AssignAfterIf, DoubleAssign, ElsifLabels, MacroAssignTwice, NoLabelWhile, NoLabelsProcess, ProcNoReturn, ProcVarsAfterCall, StmtAfterGoto | Report each missing label at its statement. |
| MacroArity, MacroTwice, MacroUndefined, ReturnInProcess | Leave translator punctuation and source coordinates out of the text. |
| ProcInDefault, CMissingSemi, DefineKeywordHead, WithBindingNoProgress | Describe the declaration, binding or missing semicolon at the recovery site. |

`WithSecondAssign` and `ReturnInUniprocess` match checks made during
translation. The report distinguishes these from syntax rejections.

## Tests

The tests are the tools' own, run through ports of their Java harnesses:

| Reference test | Local |
|---|---|
| `test/tla2sany/corpus` and `TlaPlusSyntaxCorpusTests`, `TlaPlusParserOutputTranslator`, `test/util/SyntaxCorpusFileParser`, `AstNode` | `Tests/TLAPlusParserTest/TLAPlusSyntaxCorpusTests.swift` and helpers; inputs in `Inputs/tla2sany-corpus`, unchanged |
| `test/pcal/parser/corpus` and `PlusCalSyntaxCorpusTests`, `PlusCalParserOutputTranslator` | `Tests/TLAPlusParserTest/PlusCalSyntaxCorpusTests.swift`; inputs in `Inputs/pcal-corpus`, unchanged |
| `test/tlc2/tool/impl/Github1455ModelConfigTest` | `Tests/TLAPlusParserTest/Github1455ModelConfigTests.swift`; a `ConfigFileException` is an error diagnostic on the same line |

SANY's list of expected failures is kept, except "Mistaken Set Filter Tuples
Test", which TLAPlusSyntax passes (SANY differs only in the kind
N_IdentifierTuple). `testAllTlaPlusNodesUsed` checks that the corpus reaches
every SANY node kind the translator maps.

## Comparison tools

The tools in [Tools](../Tools) run the reference jar (SANY, pcal.trans and
TLC's `ModelConfig`, never the model checker) and TLAPlusSyntax on the same
inputs, and require the same acceptance and, for TLA+, the same bracketing:

| Tool | Inputs |
|---|---|
| SANYComparison | Probes, Models, the retired 0.1 test modules, the TLA+ RFC syntax corpus, SANY's syntax corpus, all 420 modules of tlaplus/Examples |
| PlusCalComparison | Probes, the 0.1 PlusCal inputs, the 87 algorithms of TLC's own tests (`test-model/pcal`), the algorithms in tlaplus/Examples |
| TLCConfigComparison | Probes, the 0.1 `.cfg` inputs, the 618 `.cfg` files of TLC's own tests (`test-model`), all 235 `.cfg` files of tlaplus/Examples |

The [first-error comparison](../Tools/DiagnosticComparison) also checks
selected error messages, lines and token ranges. It records the native
coordinates alongside UTF-8 offsets where available. For example, SANY
highlights a closing parenthesis after a missing operand. Swift can report
the insertion point before that token. The report distinguishes these
ranges even when they start at the same byte.

CI gates on master 5e4bb0c. The non-gating `Reference drift` job compares
against the newest snapshot and the v1.7.4 release. Each `*.baseline` file
lists the known differences with their reasons; v1.7.4 baselines record what
changed between v1.7.4 and master (`@` as a name, Unicode spellings, prefix
`SUBSET`/`UNION` beside `\cup`, `\` and `\X`, theorems after submodules).
