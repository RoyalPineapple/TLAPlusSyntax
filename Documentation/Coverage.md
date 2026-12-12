# Reader coverage

The [expression matrix](ExpressionCoverage.md) and [module and proof matrix](ModuleCoverage.md) separate lexical recognition, construction, parsing, inspection, editing, recovery and independent evidence. The [SwiftSyntax comparison](ArchitectureReview.md) tracks remaining implementation differences.

## Real specifications

[Run the Examples checks](../Tools/ExamplesCorpus/README.md) against [tlaplus/Examples at c84456b](https://github.com/tlaplus/Examples/tree/c84456b3f5add8b6398872821fd7dd37bc63f1e7). The [per-path baseline](../Tools/ExamplesCorpus/Examples.tsv) protects each file independently. The 420 paths include model wrappers, helper modules and proof files. A strict read requires one complete typed TLA+ module with no diagnostics. Embedded PlusCal remains comment text for this measurement.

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

The [document reader](../Tools/ExamplesCorpus/Documents.md) read all 420 files and exposed 422 typed outer modules. All files reproduced the original bytes and passed token position and traversal checks. Of 81 manifest projects, 65 passed the strict single-module check in full, 15 in part and one had no strict reads. The strict reader accepted 149 of 162 modules associated with a TLC model, all 46 symbolic-only modules, 196 of 212 without models and 70 of 73 with proof metadata.

Each strict file passed a structural edit and reparse. The runner wraps an eligible typed expression in parentheses or appends a typed separator to the module member list. SANY rejected 17 originals, including eight unresolved imports and nine semantic failures.

## Document boundaries

The remaining 29 files have leading or trailing text or multiple outer modules. The [boundary audit](DocumentBlockers.md) identifies nine files with TLA+ fragments after the module footer. The reader preserves those fragments as exterior text. The [document edit check](../Tools/ExamplesCorpus/DocumentEdits.tsv) verified 31 independent typed edits in these files, including one per sibling. It checked the full file with SANY before and after the first module edit where the original passed. This added 23 accepted pairs. Six originals had unresolved imports, including the sibling file where SANY could not resolve Common.

In total, the native runner verified 422 edits. SANY accepted 397 original/edit pairs. Every accepted original retained acceptance. The other 23 originals had 14 unresolved imports and nine semantic failures. SANY acceptance does not verify proofs.

| First blocker | Files | Example |
|---|---:|---|
| unexpectedAfterModule | 22 | specifications/Bakery-Boulangerie/Bakery.tla |
| unexpectedBeforeModule | 6 | specifications/DieHard/APADieHardest.tla |
| extraModule | 1 | specifications/braf/BufferedRandomAccessFile.tla |

## PlusCal

The separate [PlusCal probe](../Tools/ExamplesCorpus/PlusCal.md) finds all 35 manifest algorithms, with no extras and byte equality across 420 files. Two complete algorithms pass the native parser, `LearnProofs/AddTwo.tla` and `LearnProofs/FindHighest.tla`. The current C subset accepts singular or plural global variable declarations with initialized bindings separated by commas or semicolons, an optional `define` block of named TLA+ operator definitions, and one optionally labeled while loop with one or more sequential assignments. Bindings support `=` and `\in` initializers, typed traversal and local initializer edits. Definition bodies and assignment values are typed and editable. Label, initializer, definition-body and assignment-value edits retain any existing translation and mark it stale. Loop labels and label tokens are optional, so clients must unwrap them before renaming. `||` multiple assignment remains unsupported.

The other 33 first diagnostics concern statements (22), P syntax (6) and fairness (5). The statement first tokens split into eight `process`, seven `fair` process and seven `macro` cases. The pinned official translator completed all 35 independently and preserved each algorithm's bytes. The native structural edit to `FindHighest` preserved the previous translation as stale; official retranslation, SANY with the pinned TLAPS library, and its supplied TLC model accepted the edited output. Thirty-two of the enclosing files pass the strict TLA+ single-module check and all 35 pass the TLA+ document check.

## Reproducing the checks

Run the root Debug and Release suites, then the [Counter reference check](../README.md), the [structural comparison](../Tools/Conformance/README.md) and the [PlusCal check](../Tools/Conformance/PlusCal/README.md). Reference tools and fixtures are external inputs. The comparison uses the pinned grammar with Tree-sitter v0.24.7. Its projection compares named nodes and specified fields. Native token reconstruction and spelling ranges have distinct assertions. The alternate parser does not supply an editable Swift tree.

The Counter edit changed one byte at zero-based offset 94. SANY accepted both outputs. TLC exhausted 4 states before the edit and violated TypeOK at count 4 after it. Deadlock checking reported the original terminal state at count 3. Both builder and reader refinement runs held over 4 states and both shifted substitutions failed the initial property. The PlusCal label change from Advance to Step preserved the visible sequence 0, 1, 2, 3 followed by a control-only transition and terminal stuttering. Each translated module was also read by the Swift parser.

Checkpoint 32 passed 348 tests in each of Debug and Release, 28 corpus tests and five document controls. Native comparison matched 36 typed structures and eight expected rejections. A [separate comparison](../Tools/Conformance/Models/README.md) agreed with SANY on 34 valid and 35 malformed modules. Tree-sitter disagreed on chained equality, trailing text, an unterminated comment and junction indentation. Local TLC used a non-listening RMI socket factory because the sandbox blocks listening sockets. CI runs the unmodified official tools separately from ordinary Swift tests.
