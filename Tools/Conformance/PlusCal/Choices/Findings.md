# `either` and `or` reference findings

C-style alternatives can contain one bare statement or a braced statement sequence. The pinned v1.7.4 translator accepted all forms below and SANY accepted their translations. A choice with labeled alternatives generated separate actions and required a label on its following statement. [C-syntax manual, §§3.2.3 and 3.7](https://lamport.azurewebsites.net/tla/c-manual.pdf), [v1.7.4 choice parser](https://github.com/tlaplus/tlaplus/blob/v1.7.4/tlatools/org.lamport.tlatools/src/pcal/ParseAlgorithm.java#L1243-L1287)

| Tested C-style form | Result |
|---|---|
| `either { skip }; or { skip }` | The explicit semicolon after the nonfinal braced alternative is accepted. |
| `either A(); or B();` | Bare macro calls can carry explicit semicolons on both alternatives. |
| `either { skip } or A();` followed by `y := x;` | Mixing a braced and a bare alternative works with the final semicolon before the successor. |
| `either A() or with (next \in {1, 2}) { x := next }` before the enclosing `}` | A nested statement can serve as one bare alternative. The final semicolon is optional at this boundary. |
| `either A() or with (next \in {1, 2}) { x := next };` followed by `y := x;` | The semicolon separates the final alternative from the next statement. |

Omitting the last semicolon in `either A() or B()` before `y := x;` produced `Expected ";" but found "y"`. Two unbraced statements in `either A(); y := x; or B();` produced the missing-`or` diagnostic. An empty braced alternative produced `Empty statement list` in either position.

## Corpus edits

Both versions of all three algorithms translated and passed SANY. The edited translations contained the grouped domain under `\E`. Each physical comment retains prose after the closing algorithm brace and the selected edit preserves it byte for byte.

| Corpus case | Anchor | Epilogue starts |
|---|---|---:|
| [BPConProof](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/byzpaxos/BPConProof.tla#L407-L426) | Line 409 groups the `Ballot` domain outside the four-way choice. | 425 |
| [PConProof](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/byzpaxos/PConProof.tla#L306-L317) | Line 309 groups the `SUBSET Value` domain in one of three alternatives. | 316 |
| [VoteProof](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/byzpaxos/VoteProof.tla#L190-L202) | Line 194 groups the `Value` domain in the second alternative. | 200 |

SANY uses the matching regenerated siblings for `BPConProof`, `PConProof` and `VoteProof`, in dependency order starting with the pinned `Consensus.tla`. The supplied `VoteProof` model passed its five invariants and `Refines` property on each regenerated copy. Both runs exhausted 318,877 generated states and 6,962 distinct states at depth 14. The Examples manifest lists depth 15 for the same state counts. The automated check pins the depth printed by the v1.7.4 tools. [VoteProof model](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/byzpaxos/VoteProof.cfg), [Examples manifest](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/byzpaxos/manifest.json)
