# Conditional and grouped binding reference findings

All four pinned originals and their grouped copies passed v1.7.4 translation and SANY. The translator preserved each full physical algorithm comment and regenerated the selected `IF` guard in the edited action.

| Corpus case | Reference result |
|---|---|
| [Reachable, line 69](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/MisraReachability/Reachable.tla#L65-L76) | `IF (v \notin marked)` remains inside the fair loop and membership binding. SANY uses the digest-verified sibling `Reachability.tla`. |
| [Barriers, line 44](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/barriers/Barriers.tla#L38-L59) | `IF (rdv = N)` keeps the inner action `a4(self)`. The later `IF rdv = 0` retains its original spelling. SANY and TLC use the digest-verified sibling `Barrier.tla`. |
| [Quicksort, line 244](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/LoopInvariance/Quicksort.tla#L239-L254) | `IF (Cardinality(I) = 1)` retains the alternative branch's four grouped bindings. The generated action nests `LET` and existential quantification. |
| [BinarySearch, line 43](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/LoopInvariance/BinarySearch.tla#L38-L46) | `IF (mval = val)` retains the grouped equality bindings and the `else if` arm translated as `IF val < mval`. |

The automated checks exhaust three supplied models on both versions. All configured invariants and properties held.

| Model | Generated states per version | Distinct states per version | Depth |
|---|---:|---:|---:|
| [Barriers](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/barriers/Barriers.cfg) | 104,515 | 29,279 | 93 |
| [MCQuicksort](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/LoopInvariance/MCQuicksort.cfg) | 11,223 | 4,548 | 9 |
| [MCBinarySearch](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/LoopInvariance/MCBinarySearch.cfg) | 34,383 | 27,953 | 6 |

The supplied `MCReachable` baseline exceeded the checker's 30-second tool budget in a separate run. The checker uses translation and SANY for `Reachable`. [MCReachable manifest](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/MisraReachability/manifest.json)

The pinned translator accepts a terminal comma and terminal semicolon in grouped C-style `with` bindings. A doubled comma triggers a specific binding-operator diagnostic. Removing the separator entirely between `step = 1` and `next \in {x + step}` let the translator write a module, then SANY rejected the resulting expression. The automated syntax negatives use diagnostics attributable to the selected malformed construct. [v1.7.4 grouped binding parser](https://github.com/tlaplus/tlaplus/blob/v1.7.4/tlatools/org.lamport.tlatools/src/pcal/ParseAlgorithm.java#L1297-L1375)
