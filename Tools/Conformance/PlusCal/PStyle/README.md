# P-style PlusCal statement controls

Run the checker with Python 3.8 or newer, the pinned Examples checkout, the official v1.7.4 JAR and a directory containing the three flat edited files below. It uses the same digest-verified libraries and separate extra library directory as [FairLoops](../FairLoops/README.md).

```sh
python3 Tools/Conformance/PlusCal/PStyle/check.py \
  --java "$JAVA_HOME/bin/java" --jar .build/reference/tla2tools.jar \
  --corpus .build/reference/Examples --edited-directory /absolute/path/to/edited/modules \
  --tlaps-library "$refs/tlaps" --community-modules "$refs/community" \
  --extra-library "$extra"
```

| Edited file | Original | Edited |
|---|---|---|
| `QueensPluscal.tla` | `with queens \in todo,` | `with queens \in (todo),` |
| `QueensPluscal-FourQueens.tla` | `with queens \in todo,` | `with queens \in (todo),` |
| `LeastCircularSubstring.tla` | `L7:     if b[j % n] < b[(k + i + 1) % n] then` | `L7:     if (b[j % n] < b[(k + i + 1) % n]) then` |

The checker verifies source digests and each `end algorithm` anchor, requires exactly two added parentheses and preserves every other byte, including the stale translation. The two Queens paths are checked independently under their actual module name. Fresh translation preserves each physical comment and emits the grouped domain or guard. The original L11 guard in `LeastCircularSubstring` must survive unchanged. The regenerated modules pass SANY and the supplied model checks described in [Findings](Findings.md).

`PStyleBodies` exercises the algorithm `begin` and `end algorithm`, a definition block, `while … do … end while`, grouped `with` bindings and an `if` with `elsif`. It omits eligible semicolons at clause and enclosing terminator boundaries. Variants add a terminal comma and terminal semicolon before the `with` body. [P-syntax manual, §§3.2 and 3.6](https://lamport.azurewebsites.net/tla/p-manual.pdf)

| Mutation | Required official translator diagnostic |
|---|---|
| Remove `do` after the while test | `Expected "do" but found "with"` |
| Use `end while` to close `with` | `Expected "with" but found "while"` |
| Remove the separator after `end with` before a sibling assignment | `Expected ";" but found "y"` |
| Replace `end algorithm` with `end Counter` | `Expected "algorithm" but found "Counter"` |

Each mutation exits 255 and leaves its copy byte-identical with no translation. Its repair must translate and pass SANY on a fresh copy.
