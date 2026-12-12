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

All 420 files reproduced the original bytes and passed token position and traversal checks. Of 81 manifest projects, 37 passed in full, 38 in part and six had no strict reads. The reader accepted 134 of 162 modules associated with a TLC model, all 46 symbolic-only modules, 144 of 212 without models and 44 of 73 with proof metadata.

Each strict file passed a structural edit and reparse. The runner wraps an eligible typed expression in parentheses or appends a typed separator to the module member list. SANY rejected 13 originals, including two missing Apalache imports, one missing TLCExt import, one missing SequencesExtTheorems import and nine semantic failures. Every accepted original retained acceptance. The increase in accepted pairs includes improved dependency resolution with pinned CommunityModules and TLAPS sources. SANY acceptance does not verify proofs.

## First blockers

Only the earliest diagnostic counts. A later blocker may surface after fixing the first. Of 96 blocked files, 19 reached `PICK` and 14 reached an unsupported `!` expression. The strict single-module check also rejects surrounding prose and sibling modules, including three modules in BufferedRandomAccessFile.tla. File-level support needs separate coverage while retaining strict single-module checks.

/Users/alex/.zlogin:21: command not found: compdef
/Users/alex/.zlogin:40: command not found: compdef
/Users/alex/.zlogin:21: command not found: compdef
/Users/alex/.zlogin:40: command not found: compdef
/Users/alex/.zlogin:21: command not found: compdef
/Users/alex/.zlogin:40: command not found: compdef
| First blocker | Files | Example |
|---|---:|---|
| unsupportedProofStep | 22 | specifications/CigaretteSmokers/CigaretteSmokers_proof.tla |
| unsupportedExpression | 21 | specifications/FiniteMonotonic/CRDT_proof.tla |
| unexpectedAfterModule | 15 | specifications/CarTalkPuzzle/CarTalkPuzzle.tla |
| missingIdentifier | 11 | specifications/Bakery-Boulangerie/Bakery.tla |
| unexpectedBeforeModule | 6 | specifications/DieHard/APADieHardest.tla |
| unexpectedModuleMember | 6 | specifications/SpecifyingSystems/AdvancedExamples/BNFGrammars.tla |
| precedenceConflict | 3 | specifications/KeyValueStore/KVsnap.tla |
| unsupportedQuantifierBinding | 3 | specifications/SingleLaneBridge/SingleLaneBridge.tla |
| functionDefinitionBinders | 2 | specifications/GameOfLife/GameOfLife.tla |
| missingExpression | 2 | specifications/CheckpointCoordination/MCCheckpointCoordination.tla |
| unsupportedLetDefinition | 2 | specifications/LeastCircularSubstring/ZSequences.tla |
| extraModule | 1 | specifications/braf/BufferedRandomAccessFile.tla |
| missingRightBracket | 1 | specifications/CheckpointCoordination/CheckpointCoordination.tla |
| operatorParameters | 1 | specifications/SpecifyingSystems/Standard/ProtoReals.tla |

## PlusCal

The C-style Counter reader recognizes one variable, a labeled while loop and a single assignment. It supports a label edit and validates the translated results separately. The P-style dialect, fair algorithms, multiple variables and general procedures remain outside this subset. The Examples manifest marks 35 modules as containing PlusCal. Twenty-five pass the surrounding TLA+ module check. This says nothing about the algorithms inside their comments.

## Reproducing the checks

Run the root Debug and Release suites, then the [Counter reference check](../README.md), the [structural comparison](../Tools/Conformance/README.md) and the [PlusCal check](../Tools/Conformance/PlusCal/README.md). Reference tools and fixtures are external inputs. The comparison uses the pinned grammar with Tree-sitter v0.24.7. Its projection compares named nodes and specified fields. Native token reconstruction and spelling ranges have distinct assertions. The alternate parser does not supply an editable Swift tree.

The Counter edit changed one byte at zero-based offset 94. SANY accepted both outputs. TLC exhausted 4 states before the edit and violated TypeOK at count 4 after it. Deadlock checking reported the original terminal state at count 3. Both builder and reader refinement runs held over 4 states and both shifted substitutions failed the initial property. The PlusCal label change from Advance to Step preserved the visible sequence 0, 1, 2, 3 followed by a control-only transition and terminal stuttering. Each translated module was also read by the Swift parser.

Checkpoint 21 passed 254 tests in each of Debug and Release and 21 corpus tests. Native comparison matched 32 typed structures and eight expected rejections. A [separate comparison](../Tools/Conformance/Models/README.md) agreed with SANY on six valid and nine malformed modules. Tree-sitter disagreed on chained equality, trailing text, an unterminated comment and junction indentation. Local TLC used a non-listening RMI socket factory because the sandbox blocks listening sockets. CI runs the unmodified official tools separately from ordinary Swift tests.
