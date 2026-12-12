# Bare statement body reference findings

The pinned translator accepts a bare `if` branch with or without a semicolon before `else` and accepts a semicolon between a braced then branch and `else`. Its generated actions attach a dangling `else` to the nearest `if`. A `with` header can take one bare statement, including another `with` or `if`. The final separator can be omitted before the enclosing `}`. A following sibling assignment requires the separator. [v1.7.4 C statement parser](https://github.com/tlaplus/tlaplus/blob/v1.7.4/tlatools/org.lamport.tlatools/src/pcal/ParseAlgorithm.java#L1066-L1110), [v1.7.4 `with` parser](https://github.com/tlaplus/tlaplus/blob/v1.7.4/tlatools/org.lamport.tlatools/src/pcal/ParseAlgorithm.java#L1322-L1363)

All three originals and their grouped copies passed v1.7.4 translation and SANY. Each translation preserved the full physical algorithm comment and regenerated the selected condition in the action.

| Corpus case | Reference result |
|---|---|
| [TLCMC, line 141](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/TLC/TLCMC.tla#L130-L151) | The generated guard is `IF (state' \in ViolationStates)` because the action first assigns `state`. The later successor condition and assertion remain. SANY loads the pinned sibling `MCReachability`. |
| [Sailfish, line 73](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/dag-consensus/Sailfish.tla#L65-L82) | The grouped `IF (r > 2)` still contains the nested `LET votesForLeader` and quorum `IF`. SANY loads the pinned siblings `BlockDag`, `Digraph` and `Utils`. |
| [2PCwithBTM, line 44](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/transaction_commit/2PCwithBTM.tla#L41-L62) | The first failing-manager action `F1` uses `IF (TMMAYFAIL)`. `F2` still uses `IF TMMAYFAIL`. The literal `.'` after the algorithm's closing brace remains inside the physical comment. |

Both regenerated `2PCwithBTM` versions passed the supplied model with `TypeOK` and `Consistency` holding. TLC exhausted 5,841 generated states and 1,245 distinct states at depth 15 in each version. The other two cases use translation and SANY in this checker. [2PCwithBTM configuration](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/transaction_commit/2PCwithBTM.cfg)
