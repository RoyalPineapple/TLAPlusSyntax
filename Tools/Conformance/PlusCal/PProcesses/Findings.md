# PlusCal process and simultaneous assignment findings

The translator and SANY from the official v1.7.4 JAR accepted the P-style process fixture with an initialized local immediately followed by `begin`, and with a terminal comma or semicolon before `begin`. The output contains both kinds of process in `ProcSet`, a process-indexed local initializer, a weak fairness conjunct, and a macro-expanded action in the second `either` branch. [P-syntax manual](https://lamport.azurewebsites.net/tla/p-manual.pdf)

Both dialects accepted simultaneous assignment with an indexed field target. The first member generates an `EXCEPT` update. The second member reads the field from the original tuple. The C-style multi-index variant also passed SANY and generated an `EXCEPT` target with both indices, the field selector, and `@` in the update. The earlier sequential assignment control independently checked the state-read difference in TLC. [C-syntax manual](https://lamport.azurewebsites.net/tla/c-manual.pdf) · [Sequential assignment findings](../StatementSequences/Findings.md)

| Malformed fixture mutation | Reference diagnostic |
| --- | --- |
| P-style `end algorithm` for `end process` | `Expected "process" but found "algorithm"` |
| P-style `end if` for `end either` | `Expected "either" but found "if"` |
| C-style dangling `\|\|` | `Bad assignment statement` |
| C-style adjacent assignment members without `\|\|` | `Expected ";" but found ":="` |
| C-style repeated `\|\|` | `Assignment to undeclared variable \|\|` |

Each rejection exits 255 and leaves its input untouched. The repeated separator is a semantic rejection after `Parsing completed.`. The other four fail in parsing. Repairing each mutation restores translation and SANY acceptance. [Pinned translator source](https://github.com/tlaplus/tlaplus/blob/v1.7.4/tlatools/org.lamport.tlatools/src/pcal/ParseAlgorithm.java)

Slush, Dining Philosophers, and MultiPaxos passed translation and SANY in their original and grouped forms. Each fresh translation preserved the full physical algorithm comment and placed the grouped expression in the expected generated action. In MultiPaxos, the other expansion of `node[self].leader # self` remained ungrouped. TLC completed the supplied Dining Philosophers model on both versions with 336 generated states, 67 distinct states, and a complete search depth of 29.
