# Reader coverage

The [expression matrix](ExpressionCoverage.md) and [module and proof matrix](ModuleCoverage.md) separate lexical recognition, construction, parsing, inspection, editing, recovery and independent evidence. The [SwiftSyntax comparison](ArchitectureReview.md) tracks remaining implementation differences.

## Real specifications

[Run the Examples checks](../Tools/ExamplesCorpus/README.md) against [tlaplus/Examples at c84456b](https://github.com/tlaplus/Examples/tree/c84456b3f5add8b6398872821fd7dd37bc63f1e7). The [per-path baseline](../Tools/ExamplesCorpus/Examples.tsv) protects each file independently. The 420 paths include model wrappers, helper modules and proof files. A strict read requires one complete typed TLA+ module with no diagnostics. Embedded PlusCal remains comment text for this measurement.

| Checkpoint | Strict reads | Verified edits | SANY accepted both versions |
|---|---:|---:|---:|
| 11 | 131 | 61 | 45 |
| 12 | 205 | 181 | 140 |
| 13 | 231 | 207 | 161 |

All 420 files reproduced the original bytes and passed token position and traversal checks. Of 81 manifest projects, 21 passed in full, 47 in part and 13 had no strict reads. The reader accepted 108 of 162 modules associated with a TLC model, all 46 symbolic-only modules and 77 of 212 without models. Zero of 73 files with proof metadata passed.

The edit wraps a typed occurrence in parentheses and checks structure after reparsing. Of 231 strict files, 24 had no eligible occurrence. SANY rejected 46 originals in the test environment, which can include missing dependencies. Every accepted original retained acceptance. DieHard and TwoPhase passed both versions. Paxos passed the native edit check but its original failed SANY.

## First blockers

Only the earliest diagnostic counts. A later blocker may surface after fixing the first.

| First blocker | Files | Example |
|---|---:|---|
| unsupportedProof | 51 | specifications/CigaretteSmokers/CigaretteSmokers_proof.tla |
| unsupportedExpression | 33 | specifications/CigaretteSmokers/CigaretteSmokers.tla |
| unexpectedModuleMember | 24 | specifications/Bakery-Boulangerie/Bakery.tla |
| functionDefinitionBinders | 22 | specifications/Chameneos/Chameneos.tla |
| unsupportedDeclaration | 13 | specifications/MisraReachability/ReachabilityTest.tla |
| unsupportedAssumeProve | 11 | specifications/DieHard/DieHard_proof.tla |
| unexpectedAfterModule | 8 | specifications/CarTalkPuzzle/CarTalkPuzzle.tla |
| unexpectedBeforeModule | 6 | specifications/DieHard/APADieHardest.tla |
| missingRightAngle | 4 | specifications/SpecifyingSystems/Liveness/LiveHourClock.tla |
| proofDeclarations | 4 | specifications/ewd840/EWD840_proof.tla |
| precedenceConflict | 3 | specifications/KeyValueStore/KVsnap.tla |
| missingExpression | 2 | specifications/CheckpointCoordination/MCCheckpointCoordination.tla |
| missingIdentifier | 2 | specifications/Paxos/MCPaxos.tla |
| unsupportedQuantifierBinding | 2 | specifications/SingleLaneBridge/SingleLaneBridge.tla |
| extraModule | 1 | specifications/braf/BufferedRandomAccessFile.tla |
| missingRightBracket | 1 | specifications/CheckpointCoordination/CheckpointCoordination.tla |
| operatorParameters | 1 | specifications/SpecifyingSystems/Standard/ProtoReals.tla |
| unsupportedLetDefinition | 1 | specifications/tower_of_hanoi/Hanoi_anim.tla |

## Reproducing the checks

Run the root Debug and Release suites, then the [Counter reference check](../README.md), the [structural comparison](../Tools/Conformance/README.md) and the [PlusCal check](../Tools/Conformance/PlusCal/README.md). Reference tools and fixtures are external inputs. The comparison uses the pinned grammar with Tree-sitter v0.24.7. Its projection compares named nodes and specified fields. Native token reconstruction and spelling ranges have distinct assertions. The alternate parser does not supply an editable Swift tree.
The Counter edit changed one byte at zero-based offset 94. SANY accepted both outputs. TLC exhausted 4 states before the edit and violated TypeOK at count 4 after it. Deadlock checking reported the original terminal state at count 3. Both builder and reader refinement runs held over 4 states and both shifted substitutions failed the initial property. The PlusCal label change from Advance to Step preserved the visible sequence 0, 1, 2, 3 followed by a control-only transition and terminal stuttering. Each translated module was also read by the Swift parser.

Checkpoint 13 passed 165 tests in each of Debug and Release and five corpus tests. Native comparison matched 32 typed structures and eight expected rejections. Tree-sitter disagreed on chained equality, trailing text, an unterminated comment and junction indentation. Local TLC used a non-listening RMI socket factory because the sandbox blocks listening sockets. CI runs the unmodified official tools separately from ordinary Swift tests.
