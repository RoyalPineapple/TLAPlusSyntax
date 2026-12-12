# PlusCal inventory in the pinned Examples corpus

All 35 manifest-flagged paths have exactly one `--algorithm` or `--fair algorithm` marker in a closed TLA+ block comment. No unflagged `.tla` path has a marker. The 35 files contain 32 distinct algorithm byte slices. The Toolbox snapshots copy `DijkstraMutex.tla` twice and `QueensPluscal.tla` once.

| Style | `--algorithm` | `--fair algorithm` | Total paths | Distinct algorithms |
|---|---:|---:|---:|---:|
| C, opening brace after the algorithm name | 24 | 5 | 29 | 27 |
| P, declarations followed by `begin` and `end algorithm` | 6 | 0 | 6 | 5 |
| Total | 30 | 5 | 35 | 32 |

The parser formerly found ten algorithm markers. It now finds all 35 and preserves every byte across all 420 inputs. Of the 25 additional markers, 15 follow prose or other content and ten follow asterisks. The reader accepts directives at the start of an outer block comment or a new line after indentation or asterisks. It skips nested comments and inline mentions. The v1.7.4 translator also translated a nested-marker control, a known difference. The reader still diagnoses arbitrary trailing prose after an algorithm.

Two complete native algorithms are `LearnProofs/AddTwo.tla` and `LearnProofs/FindHighest.tla`. The first has a C-style loop without an explicit label; the second has a definition block and two sequential assignments under one loop label. Wave 33 added global C-style variable binding lists with singular or plural keywords, comma or semicolon separators, and `=` or `\in` initialization. Wave 34 added optional C-style `define` blocks with named TLA+ operator definitions, including empty blocks and an optional trailing semicolon. Wave 35 added assignment lists inside one labeled or unlabeled while loop and protected `FindHighest` in [CompleteAlgorithms.txt](CompleteAlgorithms.txt). In a fresh native probe, the first diagnostics on the remaining files concern statement forms (22), P syntax (6) and fairness (5). The 22 statement first tokens are eight `process`, seven `fair` process and seven `macro` cases. These are first failures. The table below counts all occurrences by file, including forms behind an earlier failure. The [variable controls](../Conformance/PlusCal/VariableDeclarations/Findings.md), [definition controls](../Conformance/PlusCal/DefinitionBlocks/Findings.md) and [sequence controls](../Conformance/PlusCal/StatementSequences/Findings.md) separate parser recovery from independently diagnosed translator and SANY rejections.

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

For `FindHighest`, the native structural-edit control selects the second
assignment by occurrence, groups its right-hand side, checks unchanged bytes,
stale identity, traversal and reparsing, then writes an edited copy. Run the
official translator on that copy before checking the supplied
`MCFindHighest.tla` and configuration. The [sequence control report](../Conformance/PlusCal/StatementSequences/Findings.md)
records SANY and TLC outcomes for the original and edited versions.

```sh
swift run -c release --package-path Tools/ExamplesCorpus PlusCalSequenceControl \
  .build/reference/Examples/specifications/LearnProofs/FindHighest.tla \
  .build/findhighest/FindHighest.tla
```

The native probe rejects marker discrepancies, byte changes and loss of a [previously complete algorithm](CompleteAlgorithms.txt). The separate translator check uses fresh copies and verifies the algorithm bytes from marker through comment closer, translation boundaries and untouched originals. All 35 passed translation. Only the Counter demonstration runs TLC on the two translated versions.
