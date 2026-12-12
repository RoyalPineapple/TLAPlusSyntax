# PlusCal previous-value controls

Run the check with the pinned v1.7.4 JAR and Examples checkout, and a directory containing `ChangRoberts.tla` with only the requested right-hand side grouped.

```sh
python3 Tools/Conformance/PlusCal/PreviousValue/check.py \
  --java /path/to/java \
  --jar .build/reference/tla2tools.jar \
  --corpus .build/reference/Examples \
  --edited-directory /path/to/edits
```

The harness verifies the original, edit, and model inputs by digest or exact byte comparison. Every translator, SANY, and TLC check uses a disposable copy. The optional `--tlaps-library`, `--community-modules`, and `--extra-library` flags match the other reference harnesses. ChangRoberts uses modules supplied by the official tools and does not require those libraries.

## ChangRoberts

The edit groups one right-hand side inside the original algorithm comment.

```diff
- msgs[succ(self)] := @ \cup {Id[self]}
+ msgs[succ(self)] := (@ \cup {Id[self]})
```

Both copies translated and passed SANY. The edited translation changed the replacement expression at `![succ(self)]` and retained the nested EXCEPT replacement expressions and the weak fairness formula. The original source, edited source, and pinned model files retained their bytes.

| Pinned `MCChangRoberts` model | Generated | Distinct | Remaining | Depth |
|---|---:|---:|---:|---:|
| Original | 227 | 137 | 0 | 10 |
| Grouped RHS | 227 | 137 | 0 | 10 |

Both runs passed the supplied `TypeOK` and `Correctness` invariants and `Liveness` property with `N = 3`. The supplied configuration disables deadlock checking.

## Scope controls

An indexed assignment bound `@` in its generated EXCEPT replacement. An explicit TLA+ EXCEPT also bound `@` in the right-hand side of a plain assignment. A macro argument containing `@` translated successfully when expansion placed it inside an indexed assignment's replacement. This last result tests translator expansion separately from lexical validation by the native reader.

The translator also completed when a mutation placed `@` in a variable initializer, a loop guard, an assertion, a plain assignment RHS, an assignment index, a `with` binding expression, or a standalone TLA+ operator. In every case SANY emitted the semantic diagnostic `@ used where its meaning is not defined.` while returning exit code zero. The harness therefore checks diagnostics as well as process status and translation output.

Reference controls ran with OpenJDK 21. Swift validation is independent.
