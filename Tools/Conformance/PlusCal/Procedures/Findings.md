# PlusCal procedure findings

The official v1.7.4 translator and SANY accepted both procedure fixtures. The C translation initializes a frame with the call arguments, saves the return address and procedure variables, and restores them on return. The P tail call reuses the saved return address and replaces the frame. The P call followed by `goto Done` stores `Done` as its return address. [Pinned translator source](https://github.com/tlaplus/tlaplus/blob/v1.7.4/tlatools/org.lamport.tlatools/src/pcal/ParseAlgorithm.java#L1496-L1587)

A terminal call can omit its semicolon before the C closing brace or P `end algorithm`. The P fixture also omits the terminal semicolon after `return` before `end procedure`. The call separator is required before `return` or `goto`. The C fixture accepts both `}; else` and `} else`. [C-syntax manual](https://lamport.azurewebsites.net/tla/c-manual.pdf) · [P-syntax manual](https://lamport.azurewebsites.net/tla/p-manual.pdf)

| Mutation | Diagnostic | Phase |
| --- | --- | --- |
| Membership parameter default | `Expected "," but found "\in"` | Syntax |
| Membership local initializer | `Expected ";" but found "\in"` | Syntax |
| Return with a value | `Expected ";" but found "1"` | Syntax |
| Trailing comma in call arguments | `Empty argument in call statement` | Syntax |
| `end process` in a procedure | `Expected "procedure" but found "process"` | Syntax |
| Call followed by `return` or `goto` without a separator | Missing semicolon at the next statement | Syntax |
| Call with too few arguments | `Procedure Increment called with wrong number of arguments` | Semantic |
| Call to an absent procedure | `Call of non-existent procedure Missing` | Semantic |
| Return in the main body | `statement not in procedure` | Semantic |

Every listed negative exited 255. The semantic negatives reported `Parsing completed.` before rejecting the source. Each repaired fixture translated and passed SANY.

The supplied C model passed TLC with five generated states, four distinct states, and a complete search depth of four. It checks the value and empty stack at `Done`.
