# P-style statement reference findings

The v1.7.4 translator accepts grouped P-style `with` bindings with a terminal comma or semicolon before `do`. Semicolons may be omitted before `elsif`, `else` and closing `end` tokens. A sibling after `end with` requires its separator. `elsif` shares the containing `end if`. The separate `else if` spelling parses as an `if` nested in the else branch and requires its own `end if` in addition to the outer terminator. [P-syntax manual, §§3.2.2–3.2.6](https://lamport.azurewebsites.net/tla/p-manual.pdf), [v1.7.4 `if` parser](https://github.com/tlaplus/tlaplus/blob/v1.7.4/tlatools/org.lamport.tlatools/src/pcal/ParseAlgorithm.java#L1152-L1220)

All three original and grouped copies passed v1.7.4 translation and SANY while preserving their full physical algorithm comments. The Queens source files are byte-identical and are checked as separate paths.

| Corpus case | Reference result |
|---|---|
| [QueensPluscal, line 53](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/N-Queens/QueensPluscal.tla#L45-L68) | The edited action emits `\E queens \in (todo)` and retains the subsequent `LET` binding. |
| [FourQueens Toolbox copy, line 53](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/N-Queens/QueensPluscal.toolbox/FourQueens/QueensPluscal.tla#L45-L68) | The same translation checks pass. Both versions of the supplied `MC` model report the expected `NoSolutions` invariant violation. Each run found 40 distinct states before the violation. |
| [LeastCircularSubstring, line 31](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/LeastCircularSubstring/LeastCircularSubstring.tla#L27-L47) | `L7` gains the grouped condition and `L11` retains the original condition bytes. SANY and TLC load the pinned sibling `ZSequences.tla`. |

The small `LeastCircularSubstring` model passes on both versions with 8,681 generated states, 8,554 distinct states and search depth 95. The FourQueens model uses the supplied negative configuration, and the checker requires a named `NoSolutions` failure from TLC. [LeastCircularSubstring small model](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/LeastCircularSubstring/MCLeastCircularSubstringSmall.cfg), [FourQueens model](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/N-Queens/QueensPluscal.toolbox/FourQueens/MC.cfg)
