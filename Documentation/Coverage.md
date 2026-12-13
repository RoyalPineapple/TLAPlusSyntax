# Reader coverage

The [expression matrix](ExpressionCoverage.md), [module and proof matrix](ModuleCoverage.md) and [PlusCal matrix](PlusCalCoverage.md) document syntax coverage and the evidence for each operation. The [SwiftSyntax comparison](ArchitectureReview.md) tracks remaining implementation differences.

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

The [PlusCal probe](../Tools/ExamplesCorpus/PlusCal.md) detects the 35 manifest algorithms, with zero extras and byte equality across 420 files. Twenty-five pass strict parsing, including all six P-style paths. Ten examples pass the document API with independently supplied end positions. The strict check still diagnoses each epilogue.

The C-style reader accepts singular or plural global and process-local declarations, uninitialized names and bindings with comma or semicolon separators, `=` or `\in`, optional definition blocks with operator and indexed function definitions, `LOCAL`, `RECURSIVE`, `ASSUME`, and named or bare `INSTANCE`, macros and calls, guards, assertions, bare and braced conditionals, else-if chains, bare or braced `either` alternatives, grouped `with`, `skip`, and sequential and simultaneous assignments with plain, indexed and field targets. It supports a sequential statement list with multiple labeled loops or a list of processes with labeled statements and nested loops. The algorithm marker can carry `--fair`. Processes can use `fair` or `fair+`. Process labels support `+` and `-` modifiers. A `goto` target can be edited independently from its declaration. The translator checks label resolution. An indexed assignment can use `@` in its right-hand side. Native parsing does not infer a future indexed write from an argument to an unexpanded macro. The parser bounds compound statement nesting with an explicit stack.

P-style overlays retain physical keywords for algorithms, definitions, macros, processes, loops, `with`, `either` and conditionals including `elsif`. Compound targets retain each bracket, comma and field selector. A simultaneous assignment owns its separators and final semicolon. Each member has an independently positioned value. Both dialects support `print` with a positioned TLA+ operand. A P-style `else` with an empty body is distinguished from an absent `else`. The pinned translator accepts an explicit empty `else`, while the pinned Tree-sitter grammar requires a statement in every branch. Empty `then` and `elsif` bodies remain outside the native coverage.

Outside this corpus, [procedure controls](../Tools/Conformance/PlusCal/Procedures/Findings.md) cover parameters, locals, calls, return and goto, including the semicolon before `else` in a braced C-style conditional. The native tree retains a call followed by return as separate statements. Resolution, matching argument counts and return context belong to the translator. A standalone C-style braced statement group retains its own braces and any following semicolon. A preceding label remains on the group. C-style `while` retains either its braced sequence or a single bare statement. Four official skip examples and two community while examples also exercise algorithms with no global declaration.

All ten strict failures are C-style comment epilogues. The pinned translator completes all 35 originals. The [edit checks](../Tools/ExamplesCorpus/check-pluscal-edits.sh) verify 35 original/edit pairs through translation and SANY. They also run the supplied Consensus, Simple, Lock, Peterson, Barriers, MCQuicksort, MCBinarySearch, VoteProof, Echo, MCChangRoberts, 2PCwithBTM, FourQueens, LeastCircularSubstring and DiningPhilosophers models in both versions. FourQueens must violate the named `NoSolutions` invariant. Thirty-two enclosing files pass the strict TLA+ single-module check and all 35 pass the TLA+ document check.

## Reproducing the checks

Run the root Debug and Release suites, then the [Counter reference check](../README.md), the [structural comparison](../Tools/Conformance/README.md) and the [PlusCal check](../Tools/Conformance/PlusCal/README.md). Reference tools and fixtures are external inputs. The comparison uses the pinned grammar with Tree-sitter v0.24.7. Its projection compares named nodes and specified fields. Native token reconstruction and spelling ranges have distinct assertions. The alternate parser does not supply an editable Swift tree.

The Counter edit changed one byte at zero-based offset 94. SANY accepted both outputs. TLC exhausted 4 states before the edit and violated TypeOK at count 4 after it. Deadlock checking reported the original terminal state at count 3. Both builder and reader refinement runs held over 4 states and both shifted substitutions failed the initial property. The PlusCal label change from Advance to Step preserved the visible sequence 0, 1, 2, 3 followed by a control-only transition and terminal stuttering. Each translated module was also read by the Swift parser.

Checkpoint 32 passed 348 tests in each of Debug and Release, 28 corpus tests and five document controls. Native comparison matched 36 typed structures and eight expected rejections. A [separate comparison](../Tools/Conformance/Models/README.md) agreed with SANY on 34 valid and 35 malformed modules. Tree-sitter disagreed on chained equality, trailing text, an unterminated comment and junction indentation. Local TLC used a non-listening RMI socket factory because the sandbox blocks listening sockets. CI runs the unmodified official tools separately from ordinary Swift tests.
