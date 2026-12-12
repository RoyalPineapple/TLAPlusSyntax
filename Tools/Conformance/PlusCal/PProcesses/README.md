# PlusCal process and simultaneous assignment controls

The P-style fixture exercises a weakly fair process set with an initialized local, an equality process, a macro call inside an `either` branch, a guard, and a simultaneous assignment with an indexed field target. The C-style fixture exercises the same assignment production with isolated positive and malformed controls. [Reference results](Findings.md)

Run the controls with Python 3 and the official v1.7.4 JAR. Use the pinned corpus and reference libraries from the [examples workflow](../../../../.github/workflows/examples.yml). The checker needs the three edited files under their original basenames in one directory.

```sh
python3 Tools/Conformance/PlusCal/PProcesses/check.py \
  --java "$JAVA" \
  --jar "$TLA2TOOLS_JAR" \
  --corpus "$EXAMPLES_ROOT" \
  --edited-directory "$EDITED_DIRECTORY" \
  --tlaps-library "$TLAPS_LIBRARY" \
  --community-modules "$COMMUNITY_MODULES" \
  --extra-library "$EXTRA_LIBRARY"
```

| Corpus module | Exact grouping edit |
| --- | --- |
| `SlushProtocol/Slush.tla` | `if Terminate then` → `if (Terminate) then` |
| `DiningPhilosophers/DiningPhilosophers.tla` | `if hungry then` → `if (hungry) then` |
| `MultiPaxos-SMR/MultiPaxos.tla` | `await node[r].leader # r;` → `await (node[r].leader # r);` |

Supply edits with the existing translation intact. The checker verifies the exact byte delta and retranslates disposable copies. It checks generated fragments, outer comment preservation, and SANY acceptance for both versions, then runs the pinned Dining Philosophers model on both fresh translations.
