# TeachingConcurrency process findings

Both C-style algorithms declare `process (proc \in 0..N-1)` and use indexed assignment targets. `Simple` begins its process body with two labeled assignments. `SimpleRegular` begins with two labeled assignments and follows them with a labeled `with` statement. The two selected edits wrap only the right-hand expression of the first labeled assignment. [Simple source](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/TeachingConcurrency/Simple.tla#L28-L34), [SimpleRegular source](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/TeachingConcurrency/SimpleRegular.tla#L62-L70)

Fresh v1.7.4 translation preserved the full physical comments of all four copies. The edited copies entered translation with the supplied stale translations and emerged with `(1)` and `({0,1})` in their generated `EXCEPT` updates. All four passed SANY using the digest-verified TLAPS library.

TLC also exhausted the supplied models for each original and each edit. `PCorrect`, `TypeOK` and `Inv` held in all runs.

| Model | Generated states per version | Distinct states per version | Search depth |
|---|---:|---:|---:|
| [Simple](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/TeachingConcurrency/Simple.cfg) | 1,842 | 723 | 11 |
| [SimpleRegular](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/TeachingConcurrency/SimpleRegular.cfg) | 1,454,776 | 277,726 | 25 |

The checker uses the smaller model in its normal run. To reproduce the larger model check, copy `SimpleRegular.cfg` into each regenerated copy's directory and run `java -Xmx512m -cp "$jar:$tlaps" tlc2.TLC -workers 1 -config SimpleRegular.cfg SimpleRegular` there with absolute JAR and library paths.
