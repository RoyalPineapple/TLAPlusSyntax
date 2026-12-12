# PlusCal fair process, local binding and assertion controls

Run the checker with Python 3.8 or newer, the pinned Examples checkout, the official v1.7.4 JAR and a directory containing the five edited modules below. It uses the same digest-verified proof libraries and separate extra library directory as [FairLoops](../FairLoops/README.md).

```sh
python3 Tools/Conformance/PlusCal/FairProcesses/check.py \
  --java "$JAVA_HOME/bin/java" --jar .build/reference/tla2tools.jar \
  --corpus .build/reference/Examples --edited-directory /absolute/path/to/edited/modules \
  --tlaps-library "$refs/tlaps" --community-modules "$refs/community" \
  --extra-library "$extra"
```

| Module | Original | Edited |
|---|---|---|
| `KVsnap` | `snapshotStore = [k \in Key \|-> NoVal],` | `snapshotStore = ([k \in Key \|-> NoVal]),` |
| `ParReach` | `if (u \notin marked)` | `if ((u \notin marked))` |
| `EWD687aPlusCal` | `when pendingAck(network, self);` | `when (pendingAck(network, self));` |
| `EWD998PCal` | `variables active \in BOOLEAN,` | `variables active \in (BOOLEAN),` |
| `Echo` | `if (self # initiator /\ rcvd = 1)` | `if ((self # initiator /\ rcvd = 1))` |

Each edit must insert exactly two parentheses and retain every other byte, including the stale translation. The checker verifies the pinned sources, translates disposable copies, compares whole physical algorithm comments, inspects the changed actions and runs SANY. It also checks that the four fair processes retain their weak fairness conjuncts and Echo retains both assertions. The supplied `MCEcho` model runs on both variants. [Corpus findings](Findings.md)

`FairLocalAssert` has a weakly fair process with `=` and `\in` local initializers and an assertion. It passes translation, SANY and a 16-state TLC model. The same source with `fair+` translates and passes SANY with `SF_vars` in place of `WF_vars`.

| Mutation | Required result |
|---|---|
| `assert ;` | Translator exits 255 with `Empty expression in assert statement`. |
| Local initializer `n := 0` | Translator exits 255 with `Expected ";" but found ":="`. |
| `assert(FALSE);` | Translation and SANY pass. TLC exits 14 and identifies the assertion failure at its source line and column. |

The two syntax rejections must retain their bytes and write no translation. Restoring the original spelling must translate and pass SANY on a fresh copy. [C-syntax manual, §§3.2.9 and 3.3](https://lamport.azurewebsites.net/tla/c-manual.pdf)
