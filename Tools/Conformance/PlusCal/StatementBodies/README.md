# PlusCal bare statement body controls

Run the checker with Python 3.8 or newer, the pinned Examples checkout, the official v1.7.4 JAR and a directory containing the three flat edited modules below. It uses the same digest-verified libraries and separate extra library directory as [FairLoops](../FairLoops/README.md).

```sh
python3 Tools/Conformance/PlusCal/StatementBodies/check.py \
  --java "$JAVA_HOME/bin/java" --jar .build/reference/tla2tools.jar \
  --corpus .build/reference/Examples --edited-directory /absolute/path/to/edited/modules \
  --tlaps-library "$refs/tlaps" --community-modules "$refs/community" \
  --extra-library "$extra"
```

| Module | Original | Edited |
|---|---|---|
| `TLCMC` | `if (state \in ViolationStates)` | `if ((state \in ViolationStates))` |
| `Sailfish` | `if (r > 2)` | `if ((r > 2))` |
| `2PCwithBTM` | `F1: if (TMMAYFAIL)` | `F1: if ((TMMAYFAIL))` |

The checker verifies source digests and the pinned algorithm-end anchors. Every edit must add exactly two parentheses and retain all other bytes, including the stale translation and any trailing comment content. Regenerated modules must preserve the physical comment, contain the grouped condition and pass SANY. Both versions of `2PCwithBTM` also run the supplied TLC model.

`BareIfElse` verifies that the first `else` binds to the nearest `if` and a later `else` can bind to the outer `if`. `NestedBareWith` exercises terminal comma and semicolon in nested headers, a bare `if` as the body and a trailing separator before a sibling. A variant drops the sibling and the final separator before the enclosing `}`. [C-syntax manual, §§3.2.2 and 3.2.6](https://lamport.azurewebsites.net/tla/c-manual.pdf)

| Mutation | Required official translator diagnostic |
|---|---|
| Empty bare `if` condition | `Empty if test` |
| Missing separator before the sibling assignment | `Expected ";" but found ":="` |
| Semicolon between the `with` header and its body | `Expected ":=" but found "with"` |
| Label added inside the bare `with` body | `` Label in `with' statement `` |

Each mutation exits 255 and leaves its copy byte-identical with no translation. Restoring the original spelling or removing the inserted punctuation or label must translate and pass SANY on a fresh copy. [Corpus findings](Findings.md)
