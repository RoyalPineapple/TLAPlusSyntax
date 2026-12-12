# Control transfer reference findings

All five pinned corpus paths translated and passed SANY for both the original and the grouped edit. Fresh translation preserved each full physical comment. The edit checks independently bound the algorithm by its final brace and retained every byte of the prose epilogue.

| Corpus case | Reference result |
|---|---|
| [Bakery, line 74](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/Bakery-Boulangerie/Bakery.tla#L60-L104) | The grouped conditional becomes `IF (num[i] > max[self])`. The `ncs:-` label still excludes `ncs` from the process fairness condition. |
| [Boulanger, line 145](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/Bakery-Boulangerie/Boulanger.tla#L140-L167) | The grouped `await` becomes `(~ flag[nxt'[self]])` because the enclosing action has already assigned the process-local `nxt`. The `ncs` fairness exclusion remains. |
| [DijkstraMutex, line 62](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/dijkstra-mutex/DijkstraMutex.tla#L56-L84) | The guard becomes `IF (k # self)`. `temp` still initializes from `defaultInitValue` and action `Li3d` still sends `pc[self]` to `Li1`. |
| [LSpec Toolbox copy, line 62](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/dijkstra-mutex/DijkstraMutex.toolbox/LSpec-model/DijkstraMutex.tla#L56-L84) | The same three generated fragments hold. |
| [Safety Toolbox copy, line 62](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/dijkstra-mutex/DijkstraMutex.toolbox/Safety-4-processors/DijkstraMutex.tla#L56-L84) | The same three generated fragments hold. |

The two Toolbox source files have identical pinned bytes and are distinct from the main `DijkstraMutex.tla` file. Their physical algorithm comments match the main copy. Bakery and Boulanger have a final newline before the indented prose `this ends the comment containing the PlusCal code`. The Dijkstra copies have `Notes on the PlusCal version:` immediately after the final brace's newline.

The synthetic positive model exhausts four distinct states. The variant jumping to `Unreachable` passes translation and SANY but TLC reports the expected invariant violation at `x = 2`. A target that names no label is rejected by the translator after `Parsing completed.`. In a separate probe, an omitted target consumed the semicolon as the target and the translator diagnosed the following separator. The automated syntax control instead removes the semicolon after a valid target so its diagnostic matches the malformed construct. [v1.7.4 goto parser](https://github.com/tlaplus/tlaplus/blob/v1.7.4/tlatools/org.lamport.tlatools/src/pcal/ParseAlgorithm.java#L1589-L1605), [C-syntax manual, §§3.2.11 and 3.8](https://lamport.azurewebsites.net/tla/c-manual.pdf)
