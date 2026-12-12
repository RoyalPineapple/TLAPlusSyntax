# PlusCal control transfer and label controls

Run the checker with Python 3.8 or newer, the pinned Examples checkout, the official v1.7.4 JAR and a directory containing five flat edited files. It uses the same digest-verified libraries and separate extra library directory as [FairLoops](../FairLoops/README.md).

```sh
python3 Tools/Conformance/PlusCal/ControlTransfer/check.py \
  --java "$JAVA_HOME/bin/java" --jar .build/reference/tla2tools.jar \
  --corpus .build/reference/Examples --edited-directory /absolute/path/to/edited/modules \
  --tlaps-library "$refs/tlaps" --community-modules "$refs/community" \
  --extra-library "$extra"
```

| Edited file | Original | Edited |
|---|---|---|
| `Bakery.tla` | `if (num[i] > max)` | `if ((num[i] > max))` |
| `Boulanger.tla` | `await ~ flag[nxt];` | `await (~ flag[nxt]);` |
| `DijkstraMutex.tla` | `if (k # self)` | `if ((k # self))` |
| `DijkstraMutex-LSpec.tla` | `if (k # self)` | `if ((k # self))` |
| `DijkstraMutex-Safety.tla` | `if (k # self)` | `if ((k # self))` |

The last two edited files correspond to the Toolbox `LSpec-model` and `Safety-4-processors` source paths. All three Dijkstra input paths are checked separately and translated under the actual module name in separate scratch directories.

The checker verifies source digests and literal algorithm-end anchors. Every edit must add exactly two parentheses and retain all other bytes, including surrounding prose and stale translation. The regenerated versions must preserve the physical comment, contain the grouped expression and pass SANY. [Corpus findings](Findings.md)

`DefaultLocalAndGoto` covers an uninitialized local, a weak-fairness exclusion `Start:-`, a strong-fairness annotation `Finish:+`, and a transfer to the named `Finish` label. The produced TLA+ retains the default initialization and both fairness effects. A four-state TLC model verifies the invariant that the transfer skips the intervening assignment.

| Mutation | Required result |
|---|---|
| Remove the separator after `goto Finish` | PlusCal syntax rejection identifying the expected semicolon. |
| Remove the label from the successor to `goto` | PlusCal control-flow rejection identifying the required label. |
| Jump to the undefined target `Missing` | PlusCal target resolution rejection identifying `Missing` after parsing completes. |
| Jump to the existing label `Unreachable` | Translation and SANY pass. TLC identifies `Allowed` failing at `x = 2`. |

The three translator rejections must retain their bytes and write no translation. Restoring the original spelling or label must translate and pass SANY on a fresh copy. [C-syntax manual, §§3.2.11, 3.7 and 4.1](https://lamport.azurewebsites.net/tla/c-manual.pdf)
