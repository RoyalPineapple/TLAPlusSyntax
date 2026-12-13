# Reader coverage

The [expression matrix](ExpressionCoverage.md), [module and proof matrix](ModuleCoverage.md), [PlusCal matrix](PlusCalCoverage.md) and [configuration guide](Configuration.md) document syntax support by operation. The [SwiftSyntax comparison](ArchitectureReview.md) tracks implementation differences.

A complete typed read exposes the production without diagnostics. Construction and typed visitor dispatch have their own controls. An edit checks a selected occurrence or collection operation and can verify the resulting bytes and reparsed shape. Source checks cover UTF-8 bytes, token ranges and trivia, including opaque text and recovery nodes. The independent checks record named-node structure, syntax rejection or tool acceptance for their specific fixtures.

## Real specifications

[Run the Examples checks](../Tools/ExamplesCorpus/README.md) against [tlaplus/Examples at c84456b](https://github.com/tlaplus/Examples/tree/c84456b3f5add8b6398872821fd7dd37bc63f1e7). The table records historical checkpoints. The [per-path baseline](../Tools/ExamplesCorpus/Examples.tsv) protects each file independently. The 420 paths include model wrappers, helper modules and proof files. A strict read requires one complete typed TLA+ module with no diagnostics. Embedded PlusCal remains comment text for this measurement.

| Checkpoint | Strict reads | Verified edits | SANY accepted both versions |
|---|---:|---:|---:|
| 11 | 131 | 61 | 45 |
| 12 | 205 | 181 | 140 |
| 13 | 231 | 207 | 161 |
| 14 | 240 | 216 | 167 |
| 15 | 254 | 230 | 179 |
| 16 | 260 | 236 | 181 |
| 17 | 275 | 251 | 200 |
| 18 | 277 | 272 | 220 |
| 19 | 291 | 291 | 279 |
| 20 | 311 | 311 | 299 |
| 21 | 324 | 324 | 311 |
| 23 | 344 | 344 | 328 |
| 24 | 357 | 357 | 341 |
| 26 | 363 | 363 | 347 |
| 31 | 391 | 391 | 374 |

The [document baseline](../Tools/ExamplesCorpus/Documents.md) records 422 typed outer modules across 420 files. Separate checks passed for byte reconstruction, token positions and traversal on all files. Of 81 manifest projects, 65 passed the strict single-module check in full, 15 in part and one had no strict reads. The strict reader accepted 149 of 162 modules associated with a TLC model, all 46 symbolic-only modules, 196 of 212 without models and 70 of 73 with proof metadata.

Each strict file passed a structural edit and reparse. The runner wraps an eligible typed expression in parentheses or appends a typed separator to the module member list. SANY rejected 17 originals, including eight unresolved imports and nine semantic failures.

## Document boundaries

The remaining 29 files have leading or trailing text or multiple outer modules. The [boundary audit](DocumentBlockers.md) identifies nine files with TLA+ fragments after the module footer. The reader preserves those fragments as exterior text. The [document edit check](../Tools/ExamplesCorpus/DocumentEdits.tsv) verified 31 independent typed edits in these files, including one per sibling. It checked the full file with SANY before and after the first module edit where the original passed. This added 23 accepted pairs. Six originals had unresolved imports, including the sibling file where SANY could not resolve Common.

In total, the native runner verified 422 edits. SANY accepted 397 original/edit pairs. Every accepted original retained acceptance. The other 23 originals had 14 unresolved imports and nine semantic failures.

| First blocker | Files | Example |
|---|---:|---|
| unexpectedAfterModule | 22 | specifications/Bakery-Boulangerie/Bakery.tla |
| unexpectedBeforeModule | 6 | specifications/DieHard/APADieHardest.tla |
| extraModule | 1 | specifications/braf/BufferedRandomAccessFile.tla |

## PlusCal

The [PlusCal baseline](../Tools/ExamplesCorpus/PlusCal.md) finds 35 marked algorithms with byte equality across all 420 files. Of the 35, 25 pass strict algorithm parsing, including all six P-style paths. The other ten pass document parsing with independently supplied end offsets. Those ten have C-style epilogues that the strict API diagnoses. Decorative stars, line comments and nested block comments can also form valid strict trailing trivia. [Trailing trivia controls](../Tests/PlusCalParserTests/TrailingCommentTriviaTests.swift)

The [PlusCal matrix](PlusCalCoverage.md) lists typed construction, inspection, visit and edit support in both dialects. For example, both dialects have typed `define` entries for operator and indexed function definitions, supported `LOCAL` declarations, `RECURSIVE`, `ASSUME` and named or bare `INSTANCE`. The reference controls translate both forms and check the resulting modules with SANY. [Extended definition controls](../Tools/Conformance/Models/README.md)

The [independent edit checks](../Tools/ExamplesCorpus/check-pluscal-edits.sh) verify 35 original/edit pairs through translation and SANY. They also run selected supplied TLC models, including an expected `NoSolutions` violation for FourQueens. On the enclosing TLA+ source, 32 files pass the strict single-module check and all 35 pass the document check.

## Remaining grammar coverage

- The TLA+ parser accepts `⟨`, `⟩` and `⟩_` in tuple and action syntax, `≜` in declarations, `←` in substitutions and `∷` in labels. The original tokens survive printing and edits. The newer pinned SANY grammar lists these spellings. The v1.7.4 JAR rejects them lexically, so the release-JAR controls use the ASCII equivalents. [Expression inventory](ExpressionCoverage.md#lexical-productions-and-operator-inventory) · [Module and proof inventory](ModuleCoverage.md) · [SANY token rules](https://github.com/tlaplus/tlaplus/blob/308bdb6df1b3f4e3cea97d274c9624d41c70d884/tlatools/org.lamport.tlatools/javacc/tla%2B.jj#L1081-L1103)
- The native P-style conditional supports an explicit empty `else`. Empty `then` and `elsif` arms remain outside its coverage. The P-syntax manual requires a statement in every arm. The v1.7.4 translator gave mixed results across empty-arm fixtures. [PlusCal reference evidence](PlusCalCoverage.md#independent-evidence-and-open-syntax-coverage)

## Reproducing the checks

Run the root Debug and Release suites, then the [Counter reference check](../README.md), the [structural comparison](../Tools/Conformance/README.md) and the [PlusCal check](../Tools/Conformance/PlusCal/README.md). Reference tools and fixtures are external inputs. The comparison uses the pinned grammar with Tree-sitter v0.24.7. Its projection compares named nodes and specified fields. Native token reconstruction and spelling ranges have distinct assertions. The alternate parser does not supply an editable Swift tree.

The Counter edit changed one byte at zero-based offset 94. SANY accepted both outputs. TLC exhausted 4 states before the edit and violated TypeOK at count 4 after it. Deadlock checking reported the original terminal state at count 3. Both builder and reader refinement runs held over 4 states and both shifted substitutions failed the initial property. The PlusCal label change from Advance to Step preserved the visible sequence 0, 1, 2, 3 followed by a control-only transition and terminal stuttering. Each translated module was also read by the Swift parser.

The recorded native grammar-model comparison matched 36 typed modules and 38 expected rejections. The [pinned SANY fixture run](../Tools/Conformance/Models/README.md) passed 93 controls, comprising 45 accepted modules, one syntax-only acceptance and 47 expected syntax rejections. Tree-sitter comparisons have recorded differences on chained equality, trailing text, an unterminated comment and junction indentation. CI runs the reference tools separately from ordinary Swift tests.
