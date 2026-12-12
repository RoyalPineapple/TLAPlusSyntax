# Wave 33 PlusCal declaration findings

## Corpus baseline

All 420 local `.tla` files and 81 manifests matched the public Examples archive at `c84456b3f5add8b6398872821fd7dd37bc63f1e7` byte for byte. Fresh v1.7.4 translation of disposable copies succeeded for all 35 detected paths, including the 18 with declaration diagnostics. Each copy retained its algorithm range and contained one complete translation block. [Pinned Examples archive](https://codeload.github.com/tlaplus/Examples/tar.gz/c84456b3f5add8b6398872821fd7dd37bc63f1e7)

The retained Wave 32 `verified.jsonl` contains 420 byte-equal native reads, 35 detected algorithms across 32 distinct algorithm byte slices, and one complete native algorithm (`LearnProofs/AddTwo.tla`). The other 34 detected paths first failed on variable declarations (18), P syntax (6), fairness (5) or statements (5). Native Wave 33 results are **UNRUN** here. [PlusCal inventory and reproduction](../../../ExamplesCorpus/PlusCal.md)

The 18 declaration failures cover 16 distinct algorithms after accounting for the two Dijkstra Toolbox copies. They all concern global C-style lists of two to six initialized bindings. Fifteen lists start with `variables` and three with `variable`.

| Form | Paths | Representative source |
|---|---:|---|
| First failure at the comma after an `=` initializer | 17 | [Bakery.tla](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/Bakery-Boulangerie/Bakery.tla#L61-L64) |
| First failure at `\in`; the list uses semicolons between bindings | 1 | [FindHighest.tla](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/LearnProofs/FindHighest.tla#L12-L18) |
| Membership initialization after two `=` bindings | 3 | [DijkstraMutex.tla](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/dijkstra-mutex/DijkstraMutex.tla#L56-L60) and its Toolbox copies |
| No final separator before `define` | 2 | [BPConProof.tla](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/byzpaxos/BPConProof.tla#L249-L255), [PConProof.tla](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/byzpaxos/PConProof.tla#L190-L194) |

## Next grammar cases

| Construct immediately after the list | Paths | Cases exposed by declaration support |
|---|---:|---|
| `process` or `fair process` | 10 | Six ordinary and four fair process headers. Dijkstra includes an uninitialized local `variable temp;`. Bakery and KVsnap add initialized local lists. [DijkstraMutex.tla](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/dijkstra-mutex/DijkstraMutex.tla#L56-L62), [KVsnap.tla](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/KeyValueStore/KVsnap.tla#L26-L46) |
| `define` | 7 | FindHighest provides a compact parameterized definition followed by a labeled loop with two assignments. Echo and EWD998 also stop at `define` in the earlier statement-diagnostic group. [FindHighest.tla](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/LearnProofs/FindHighest.tla#L16-L24), [Echo.tla](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/echo/Echo.tla#L27-L37), [EWD998PCal.tla](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/ewd998/EWD998PCal.tla#L19-L34) |
| `macro` | 1 | Barriers has repeated parameterized macro declarations and calls inside a process. [Barriers.tla](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/barriers/Barriers.tla#L9-L44) |

## Additional release behavior

- A trailing comma before a C-style body translated and passed SANY. A missing separator after `x = 0` before a body or `macro` made the translator report an unmatched delimiter at the subsequent `:=`. The same omission before `define`, `process` and `fair process` translated and passed SANY in the tested cases.
- Initializers containing a quantifier binder comma (`\A i, j \in 1..2: i + j < 5`) or the string `",;"` translated and passed SANY when followed by another binding.
- The release JAR rejected the Unicode membership spelling `∈` as an illegal lexeme. This result is specific to the pinned release used for conformance.
- For `variables x = 0 y = 1;`, the translator wrote a translation and SANY rejected the resulting TLA+ expression. The two tool outcomes give distinct evidence about initializer boundaries.
