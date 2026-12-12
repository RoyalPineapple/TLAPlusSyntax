# PlusCal macro corpus findings

The Wave 35 protected probe encounters its first diagnostic at `macro` in seven C-style algorithms. These contain 28 top-level macro declarations, with five zero-parameter, 22 unary and one binary declaration. All seven use `await` or `when` somewhere in a macro body. [Pinned Examples inventory](../../../ExamplesCorpus/PlusCal.md)

| Corpus block | Macro forms | Following body |
|---|---|---|
| `Barriers` | Four unary macros, including `await`. | `process` |
| `BPConProof` | Nine macros with zero or one parameter, including calls to earlier declarations. Two assignment-only bodies and a call precede the first `when`. | `process` |
| `Consensus` | One zero-parameter macro with `when` and a membership `with`. | Labeled `while` with a single `Choose()` call. |
| `PConProof` | Seven macros with zero or one parameter, including calls to earlier declarations. Two assignment-only bodies and a call precede the first `when`. | `process` |
| `VoteProof` | Unary `IncreaseMaxBal` and binary `VoteFor`, both using `when`. | `process` |
| `Lock` | Two unary macros, including `await`. | `process` |
| `2PCwithBTM` | Three unary macros using `await`, `either` and `if`. | `fair process` |

## Reference edits

The `Consensus` algorithm is embedded in an outer comment with prose before the directive and after the algorithm's closing brace. Fresh v1.7.4 translation accepted both the original and the grouped `when` expression while preserving the full physical comment. It changed the generated `Next` guard from `chosen = {}` to `(chosen = {})`. The typed overlay spans the physical comment. The document reader checks the final brace against an independently supplied position and attaches the epilogue to the comment closer. SANY accepted both regenerated modules with the verified CommunityModules and TLAPS libraries. The supplied TLC model exhausted four distinct states in each version with `TypeOK`, `Inv` and `Success` holding. [Consensus source](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/byzpaxos/Consensus.tla#L13-L99), [Consensus model](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/byzpaxos/Consensus.cfg)

The original and grouped `AddTwo` and `FindHighest` copies also translated, preserved their physical algorithm comments and passed SANY. Their regenerated actions contained `x' = (x + 2)` and `i' = (i + 1)`, respectively. [AddTwo source](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/LearnProofs/AddTwo.tla#L12-L29), [FindHighest reference procedure](../StatementSequences/Findings.md)

## Release probes

- Calls to earlier macros inside declarations translated and passed SANY. A forward call was diagnosed as undefined. The reference translator recognizes `call Put(...)` as a procedure call and reports a missing procedure when `Put` only names a macro. [v1.7.4 macro parser](https://github.com/tlaplus/tlaplus/blob/v1.7.4/tlatools/org.lamport.tlatools/src/pcal/ParseAlgorithm.java#L1657-L1711)
- Separate probes for equality and membership bindings passed SANY in nested `with` blocks and in grouped bindings separated by a comma or semicolon. An omitted `with` expression produced a specific diagnostic. Omitting the entire `await` or `when` expression produced a generic error. The fixture set uses the attributable `with` error as its missing-expression negative.
- Passing a subscripted variable as the assignment target argument translated and passed SANY. Passing `x + 1` as the target argument produced a translation that SANY rejected.
