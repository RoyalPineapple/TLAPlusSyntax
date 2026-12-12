# PlusCal assignment sequence findings

## FindHighest

The pinned Examples `FindHighest` has two sequential assignments inside one labeled `while` after its `define` block. On a disposable copy, the selected edit grouped the entire right-hand side of the second assignment, changing `i := i + 1;` to `i := (i + 1);`. The edit touched only the algorithm. Its input still contained the supplied translation. Official v1.7.4 retranslation preserved the edited algorithm bytes and refreshed the generated action with `i' = (i + 1)`. The unedited copy also translated and preserved its algorithm bytes. [FindHighest source](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/LearnProofs/FindHighest.tla#L10-L36)

Both regenerated copies passed SANY through the supplied `MCFindHighest` wrapper with the digest-verified TLAPS library on the classpath. TLC used the supplied configuration and exhausted 1,523 generated states, 742 distinct states and search depth 5 on each copy. All four configured invariants held. [MCFindHighest configuration](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/LearnProofs/MCFindHighest.cfg), [TLAPS digest manifest](../../../ExamplesCorpus/TLAPS.sha256)

To reproduce, copy `FindHighest.tla`, `MCFindHighest.tla` and `MCFindHighest.cfg` into each scratch directory. Apply the edit to one copy before invoking these commands from each directory. Set `jar` and `tlaps` to absolute paths to the pinned JAR and verified library directory. [Reference library setup](../../../ExamplesCorpus/README.md#reference-libraries)

```sh
java -cp "$jar:$tlaps" pcal.trans -nocfg -unixEOL FindHighest.tla </dev/null
java -cp "$jar:$tlaps" tla2sany.SANY MCFindHighest.tla
java -cp "$jar:$tlaps" tlc2.TLC -workers 1 -config MCFindHighest.cfg MCFindHighest
```

## Sequential and multiple assignments

In `WhileTwoAssignments`, `x := x + 1;` followed by `y := x` generates `y' = x'`. A separate disposable probe replaced the separator with `||` to form one multiple assignment. That version generated `y' = x`, passed SANY and violated `ValuesAgree` in TLC on its first step at `x = 1, y = 0`. The checked-in fixtures exercise sequential assignment syntax. [C-syntax manual, §§2.1 and 3.2.1](https://lamport.azurewebsites.net/tla/c-manual.pdf)

## Additional release behavior

- An empty `while` body was rejected with `Empty statement list`. Two final semicolons produced `Expected ":=" but found "}"`. A doubled separator between assignments was interpreted as a target and produced an undeclared-variable error naming `;`.
- Adding a label before either assignment translated and passed SANY with an additional control point. Assigning to the same variable twice within the original single label was rejected with a missing-label diagnostic. [C-syntax manual, §2.7](https://lamport.azurewebsites.net/tla/c-manual.pdf)
