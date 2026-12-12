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

All 420 files reproduced the original bytes and passed token position and traversal checks. Of 81 manifest projects, 49 passed in full, 27 in part and five had no strict reads. The reader accepted 137 of 162 modules associated with a TLC model, all 46 symbolic-only modules, 174 of 212 without models and 64 of 73 with proof metadata.

Each strict file passed a structural edit and reparse. The runner wraps an eligible typed expression in parentheses or appends a typed separator to the module member list. SANY rejected 16 originals, including seven unresolved imports (Apalache, TLCExt, SequencesExtTheorems, FunctionTheorems and GraphTheorems) and nine semantic failures. Every accepted original retained acceptance. The increase in accepted pairs includes improved dependency resolution with pinned CommunityModules and TLAPS sources. SANY acceptance does not verify proofs.

## First blockers

Only the earliest diagnostic counts. A later blocker may surface after fixing the first. The strict reader rejects 63 files. The [document reader](../Tools/ExamplesCorpus/Documents.md) separately reads 379 of 420 files, including 21 with [exterior text](ModuleBoundaries.md) and one containing three sibling modules. All 420 pass document layout, printing, token positions and traversal. The additional 22 documents have no structural edit or paired SANY claim. The [remaining 41 documents](DocumentBlockers.md) include 13 selector or qualified-name failures.

/Users/alex/.zlogin:21: command not found: compdef
/Users/alex/.zlogin:40: command not found: compdef
/Users/alex/.zlogin:21: command not found: compdef
/Users/alex/.zlogin:40: command not found: compdef
/Users/alex/.zlogin:21: command not found: compdef
/Users/alex/.zlogin:40: command not found: compdef
/Users/alex/.zlogin:21: command not found: compdef
/Users/alex/.zlogin:40: command not found: compdef
/Users/alex/.zlogin:21: command not found: compdef
/Users/alex/.zlogin:40: command not found: compdef
| First blocker | Files | Example |
|---|---:|---|
| unexpectedAfterModule | 15 | specifications/CarTalkPuzzle/CarTalkPuzzle.tla |
| missingIdentifier | 13 | specifications/Bakery-Boulangerie/Bakery.tla |
| unsupportedExpression | 7 | specifications/FiniteMonotonic/CRDT_proof.tla |
| unexpectedBeforeModule | 6 | specifications/DieHard/APADieHardest.tla |
| unexpectedModuleMember | 6 | specifications/SpecifyingSystems/AdvancedExamples/BNFGrammars.tla |
| precedenceConflict | 3 | specifications/KeyValueStore/KVsnap.tla |
| unsupportedLetDefinition | 3 | specifications/LeastCircularSubstring/ZSequences.tla |
| unsupportedQuantifierBinding | 3 | specifications/SingleLaneBridge/SingleLaneBridge.tla |
| functionDefinitionBinders | 2 | specifications/GameOfLife/GameOfLife.tla |
| missingExpression | 2 | specifications/CheckpointCoordination/MCCheckpointCoordination.tla |
| extraModule | 1 | specifications/braf/BufferedRandomAccessFile.tla |
| missingRightBracket | 1 | specifications/CheckpointCoordination/CheckpointCoordination.tla |
| operatorParameters | 1 | specifications/SpecifyingSystems/Standard/ProtoReals.tla |

## PlusCal

The C-style Counter reader recognizes one variable, a labeled while loop and a single assignment. It supports a label edit and validates the translated results separately. The P-style dialect, fair algorithms, multiple variables and general procedures remain outside this subset. The Examples manifest marks 35 modules as containing PlusCal. Twenty-seven pass the surrounding TLA+ module check. This says nothing about the algorithms inside their comments.

## Reproducing the checks

Run the root Debug and Release suites, then the [Counter reference check](../README.md), the [structural comparison](../Tools/Conformance/README.md) and the [PlusCal check](../Tools/Conformance/PlusCal/README.md). Reference tools and fixtures are external inputs. The comparison uses the pinned grammar with Tree-sitter v0.24.7. Its projection compares named nodes and specified fields. Native token reconstruction and spelling ranges have distinct assertions. The alternate parser does not supply an editable Swift tree.

The Counter edit changed one byte at zero-based offset 94. SANY accepted both outputs. TLC exhausted 4 states before the edit and violated TypeOK at count 4 after it. Deadlock checking reported the original terminal state at count 3. Both builder and reader refinement runs held over 4 states and both shifted substitutions failed the initial property. The PlusCal label change from Advance to Step preserved the visible sequence 0, 1, 2, 3 followed by a control-only transition and terminal stuttering. Each translated module was also read by the Swift parser.

Checkpoint 25 passed 275 tests in each of Debug and Release and 22 corpus tests and five document controls. Native comparison matched 33 typed structures and eight expected rejections. A [separate comparison](../Tools/Conformance/Models/README.md) agreed with SANY on 17 valid and 22 malformed modules. Tree-sitter disagreed on chained equality, trailing text, an unterminated comment and junction indentation. Local TLC used a non-listening RMI socket factory because the sandbox blocks listening sockets. CI runs the unmodified official tools separately from ordinary Swift tests.
