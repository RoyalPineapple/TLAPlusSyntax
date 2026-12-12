# PlusCal conditional and grouped `with` controls

Run the checker with Python 3.8 or newer, the pinned Examples checkout, the official v1.7.4 JAR and a directory containing four flat edited module files. It shares the digest-verified proof libraries and separate extra library directory used by [FairLoops](../FairLoops/README.md).

```sh
python3 Tools/Conformance/PlusCal/Conditionals/check.py \
  --java "$JAVA_HOME/bin/java" --jar .build/reference/tla2tools.jar \
  --corpus .build/reference/Examples --edited-directory /absolute/path/to/edited/modules \
  --tlaps-library "$refs/tlaps" --community-modules "$refs/community" \
  --extra-library "$extra"
```

Each edit inserts only two parentheses around the selected condition and retains the old translation. The checker verifies original module digests, independently locates the physical comments, compares every edited byte and confirms that fresh translation emits the edited guard. SANY and any model checks run on the regenerated copies. [Library setup](../../../ExamplesCorpus/README.md#reference-libraries)

| Module | Original | Edited |
|---|---|---|
| `Reachable` | `if (v \notin marked)` | `if ((v \notin marked))` |
| `Barriers` | `if (rdv = N)` | `if ((rdv = N))` |
| `Quicksort` | `if (Cardinality(I) = 1)` | `if ((Cardinality(I) = 1))` |
| `BinarySearch` | `if (mval = val)` | `if ((mval = val))` |

`BracedConditional` covers `if`, `else if`, `else`, labels in the branches and a labeled successor with an `if` that has no `else`. Its generated translation contains separate actions for those labels. `GroupedWithConditional` covers mixed `=` and `\in` bindings, both inter-binding separator kinds and both terminal separators. The translation retains the branch-specific equality bindings and the membership quantifiers. [C-syntax manual, §§3.2.2, 3.2.6 and 3.7](https://lamport.azurewebsites.net/tla/c-manual.pdf)

| Mutation | Required official translator diagnostic |
|---|---|
| Empty `if` condition | `Empty if test` |
| Empty braced then branch | `Empty statement list` |
| Missing expression in a grouped membership binding | `Empty with expression` |
| Unlabeled successor to a conditional with labeled branches | `Missing label at the following location` |

Each mutation exits 255 and leaves its copy byte-identical with no translation. Restoring the removed syntax or label must translate and pass SANY on a fresh copy. [Corpus findings](Findings.md)
