# PlusCal sequential assignment controls

Run the official v1.7.4 translator on a disposable copy. The JAR SHA-256 is `936a262061c914694dfd669a543be24573c45d5aa0ff20a8b96b23d01e050e88`. Run SANY after successful translation. The two-assignment fixture also supplies a TLC configuration. [Official v1.7.4 release](https://github.com/tlaplus/tlaplus/releases/tag/v1.7.4)

```sh
jar="$PWD/.build/reference/tla2tools.jar"
controls="$PWD/Tools/Conformance/PlusCal/StatementSequences"
scratch="$(mktemp -d)"
cp "$controls/WhileTwoAssignments.tla" "$controls/WhileTwoAssignments.cfg" "$scratch/"
(
  cd "$scratch" &&
  java -cp "$jar" pcal.trans -nocfg -unixEOL WhileTwoAssignments.tla </dev/null &&
  java -cp "$jar" tla2sany.SANY WhileTwoAssignments.tla &&
  java -cp "$jar" tlc2.TLC -workers 1 -config WhileTwoAssignments.cfg WhileTwoAssignments
)
```

| Fixture | Case | Verified outcome |
|---|---|---|
| `WhileTwoAssignments` | Two semicolon-separated assignments share one loop label. The second reads the first target and omits the final semicolon. | Translation and SANY pass. TLC exhausts four distinct states with `ValuesAgree` holding. |
| `WhileThreeAssignments` | Three sequential assignments end with a semicolon. The middle right-hand side contains a conditional and a tuple with a comma. | Translation and SANY pass. |
| `WhileAssignmentMissingSeparator` | No semicolon separates the two assignments. | PlusCal syntax rejection. The translator reports `Expected ";" but found ":="` at line 9, column 9. |
| `WhileAssignmentMissingValue` | The second assignment omits its right-hand expression. | PlusCal syntax rejection. The translator reports an empty right-hand side at line 9, column 9. |
| `WhileAssignmentUnknownTarget` | The second assignment targets `unknown`. | PlusCal semantic rejection after `Parsing completed.` The translator names the undeclared target at line 9, column 7. |

Successful translations preserved the algorithm comment byte for byte and wrote exactly one translation block. The rejected copies exited 255 and retained their original bytes. Inserting the separator, inserting the missing expression `x`, or replacing `unknown` with `y`, respectively, made each repaired copy translate and pass SANY.

The [`FindHighest` results and release probes](Findings.md) include a separate `||` multiple-assignment comparison. The native edit control and the complete 420-file PlusCal probe passed locally on 2026-12-12.

The native [PlusCalSequenceControl](../../../ExamplesCorpus/Sources/PlusCalSequenceControl/main.swift)
performs a source-accurate structural edit on the actual `FindHighest.tla`
algorithm and writes a disposable copy. It verifies the second assignment's
occurrence, traversal, changed byte range, stale ID, reparse and retained
translation before the reference-tool run described in the findings.
