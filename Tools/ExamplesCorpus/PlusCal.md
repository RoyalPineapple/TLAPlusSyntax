# PlusCal inventory in the pinned Examples corpus

All 35 manifest-flagged paths have exactly one `--algorithm` or `--fair algorithm` marker in a closed TLA+ block comment. No unflagged `.tla` path has a marker. The 35 files contain 32 distinct algorithm byte slices. The Toolbox snapshots copy `DijkstraMutex.tla` twice and `QueensPluscal.tla` once.

| Style | `--algorithm` | `--fair algorithm` | Total paths | Distinct algorithms |
|---|---:|---:|---:|---:|
| C, opening brace after the algorithm name | 24 | 5 | 29 | 27 |
| P, declarations followed by `begin` and `end algorithm` | 6 | 0 | 6 | 5 |
| Total | 30 | 5 | 35 | 32 |

The reader finds all 35 markers and preserves every byte across 420 inputs. It accepts directives at the start of an outer block comment or a new line after indentation or asterisks. It skips nested comments and inline mentions. The v1.7.4 translator also translated a nested-marker control, a known difference.

## Native results

The [strict baseline](CompleteAlgorithms.txt) protects 25 paths. Ten document controls each supply the UTF-8 position after the final brace using a literal boundary in the pinned file. The document API verifies that position and checks for extra directives. The strict reader reports `plusCal.trailingAlgorithmSource` for the following prose or punctuation.

| Module | Reader | Selected expression | Typed context | Automated TLC states per version |
|---|---|---|---|---:|
| AddTwo | Strict | `x + 2` | Unlabeled loop | — |
| FindHighest | Strict | `i + 1` | Second assignment after definitions | — |
| Simple | Strict | `1` | Labeled indexed write | 723 |
| SimpleRegular | Strict | `{0,1}` | Indexed write before labeled `with` | — |
| SumSequence | Strict | `n+1` | Fair algorithm, second assignment | — |
| Lock | Strict | `l = 1` | Macro guard used by a process loop | 12 |
| Peterson | Strict | `~c[Other(self)] \/ turn = self` | Labeled process guard | 42 |
| Reachable | Strict | `v \notin marked` | Conditional inside a binding | — |
| Barriers | Strict | `rdv = N` | Labeled process conditional | 29,279 |
| Quicksort | Strict | `Cardinality(I) = 1` | Conditional before grouped bindings | 4,548 |
| BinarySearch | Strict | `mval = val` | Conditional with an else-if chain | 27,953 |
| KVsnap | Strict | `[k \in Key \|-> NoVal]` | Process-local snapshot initializer | — |
| ParReach | Strict | `u \notin marked` | Fair process with nested labeled loops | — |
| Echo | Strict | `self # initiator /\ rcvd = 1` | Conditional before the first of two assertions | 75 |
| EWD687aPlusCal | Strict | `pendingAck(network, self)` | Guard in the fourth alternative | — |
| EWD998PCal | Strict | `BOOLEAN` | Process-local membership initializer | — |
| ChangRoberts | Strict | `@ \cup {Id[self]}` | Previous value in an indexed write | 137 |
| TLCMC | Strict | `state \in ViolationStates` | First of three top-level loops | — |
| Sailfish | Strict | `r > 2` | Bare with body containing a bare conditional | — |
| QueensPluscal | Strict | `todo` | First of four grouped bindings | — |
| QueensPluscal, FourQueens snapshot | Strict | `todo` | Independently checked copy | Expected `NoSolutions` violation |
| LeastCircularSubstring | Strict | `b[j % n] < b[(k + i + 1) % n]` | L7, leaving L11 unchanged | 8,554 |
| Slush | Strict | `Terminate` | First process in a three-process algorithm | — |
| DiningPhilosophers | Strict | `hungry` | Conditional enclosing simultaneous fork updates | 67 |
| MultiPaxos | Strict | `node[r].leader # r` | Guard in the BecomeLeader macro | — |
| 2PCwithBTM | Document | `TMMAYFAIL` at F1 | Bare assignment, leaving F2 unchanged | 1,245 |
| Consensus | Document | `chosen = {}` | Macro guard and membership binding | 4 |
| BPConProof | Document | `Ballot` | Binding enclosing four choices | — |
| PConProof | Document | `SUBSET Value` | Binding in the second leader alternative | — |
| VoteProof | Document | `Value` | Binding in the alternative to IncreaseMaxBal | 6,962 |
| Bakery | Document | `num[i] > max` | Conditional inside a loop with an excluded label | — |
| Boulanger | Document | `~ flag[nxt]` | Guard in the waiting loop | — |
| DijkstraMutex, canonical | Document | `k # self` | Conditional with a jump to Li1 | — |
| DijkstraMutex, LSpec snapshot | Document | `k # self` | Independently checked copy | — |
| DijkstraMutex, Safety snapshot | Document | `k # self` | Independently checked copy | — |

For each row, the native control independently locates the physical comment and expression in the pinned bytes. It checks every token range, trivia, traversal and occurrence identity. It groups the expression, compares the full edited bytes, requires the old occurrence to be stale and verifies that the retained translation is unchanged. Reparsing must yield a parenthesized expression with the expected operand kind. The separate reference checks require fresh translations, preserved comment bytes, changed generated actions and successful SANY processing. The TLC column counts distinct states in the automated checks. See also the [sequential](../Conformance/PlusCal/StatementSequences/Findings.md), [macro](../Conformance/PlusCal/Macros/Findings.md), [process](../Conformance/PlusCal/Processes/Findings.md), [fair loop](../Conformance/PlusCal/FairLoops/Findings.md), [conditional](../Conformance/PlusCal/Conditionals/Findings.md), [choice](../Conformance/PlusCal/Choices/Findings.md), [fair process](../Conformance/PlusCal/FairProcesses/Findings.md), [previous value](../Conformance/PlusCal/PreviousValue/Findings.md), [control transfer](../Conformance/PlusCal/ControlTransfer/Findings.md), [statement body](../Conformance/PlusCal/StatementBodies/Findings.md), [P-style sequential](../Conformance/PlusCal/PStyle/Findings.md) and [P-style process](../Conformance/PlusCal/PProcesses/Findings.md) reports. The Reachable model exceeded the 30-second check budget.

All 29 C-style paths and all six P-style paths have native edit checks. The ten strict rejections are C-style comment epilogues. The [procedure fixtures](../Conformance/PlusCal/Procedures/Findings.md) separately exercise a semicolon between a braced then arm and `else`, calls, returns and omitted globals. The table below counts all occurrences by file.

| Ranked body form | Paths | Representative source |
|---|---:|---|
| `while` | 32 | `LearnProofs/AddTwo.tla:12`, short C algorithm with one variable and an unlabeled while |
| `with` | 25 | `N-Queens/QueensPluscal.tla:45`, P algorithm with grouped bindings |
| `process` | 24 | `locks_auxiliary_vars/Lock.tla:11`, C algorithm with a process, macros, and `await` |
| `if` | 23 | `LoopInvariance/BinarySearch.tla:38`, compact fair C algorithm |
| `define` | 13 | `LearnProofs/FindHighest.tla:11`, short C algorithm with a definition block |
| `await` and `either` | 9 each | `Bakery-Boulangerie/Bakery.tla:60` uses both |
| `macro` and `skip` | 8 each | `barriers/Barriers.tla:9` uses both |
| `goto` and `when` | 7 each | `dijkstra-mutex/DijkstraMutex.tla:56` uses `goto`. `byzpaxos/Consensus.tla:62` uses `when`. |
| `assert` | 2 | `echo/Echo.tla:27` and `TLC/TLCMC.tla:92` |

Counts are by relative path. Styles are determined by the first token after the name and the matching algorithm terminator. Body-form counts use tokens outside nested comments and strings and can overlap. They measure source incidence.

## Reproduction

From the repository root with the pinned Examples checkout and v1.7.4 JAR installed, run the two commands independently.

```sh
swift run -c release --package-path Tools/ExamplesCorpus PlusCalCorpus .build/reference/Examples \
  Tools/ExamplesCorpus/Examples.tsv Tools/ExamplesCorpus/CompleteAlgorithms.txt > .build/pluscal.jsonl
swift Tools/Conformance/PlusCal/check-examples.swift .build/reference/tla2tools.jar \
  --corpus .build/reference/Examples
```

Run the structural edits and external tools after preparing the [pinned libraries](README.md#reference-libraries). Keep the `refs` directory from that recipe. The fair-loop checker verifies and stages only `SequencesExtTheorems.tla` from the additional directory. This leaves the TLA+ corpus classpath unchanged.

```sh
extra="$(mktemp -d)"
curl -fsSL --retry 3 'https://raw.githubusercontent.com/tlaplus/CommunityModules/1805e9d5e1cef05d74806309fb87788e69b48f26/modules/SequencesExtTheorems.tla' \
  -o "$extra/SequencesExtTheorems.tla"
Tools/ExamplesCorpus/check-pluscal-edits.sh .build/reference/Examples \
  .build/reference/tla2tools.jar "$JAVA_HOME/bin/java" "$extra" "$refs/community" "$refs/tlaps"
```

The native probe rejects marker discrepancies, byte changes and loss of a previously complete algorithm. The separate translator check uses fresh copies and verifies the algorithm bytes from marker through comment closer, translation boundaries and untouched originals.
