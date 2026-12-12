# PlusCal macro, guard and `with` controls

Run the checker with Python 3.8 or newer and the official v1.7.4 JAR. Every translator invocation runs on a disposable copy. The checker verifies the JAR digest, checks that accepted translations preserve the physical algorithm comment byte for byte, and runs SANY on the generated module. [Official v1.7.4 release](https://github.com/tlaplus/tlaplus/releases/tag/v1.7.4)

```sh
python3 Tools/Conformance/PlusCal/Macros/check.py \
  --jar .build/reference/tla2tools.jar --java java
```

| Fixture | Case | Expected result |
|---|---|---|
| `MacroDeclarations` | Two-parameter and zero-parameter declarations, a call to an earlier macro, and a call argument with a nested tuple comma. | Translation and SANY pass. The generated `y' = x'` observes the updated value from the preceding call. |
| `MacroGuardsAndWith` | A macro contains `await`, `when`, and nested `with` blocks with `=` and `\in` bindings. | Translation and SANY pass. The generated action contains both guards and both bindings. |
| `MacroMissingParameterComma` | A declaration omits the comma between parameters. | PlusCal syntax rejection identifying the expected comma. |
| `MacroCallMissingArgument` | A call has a comma followed by an empty argument. | PlusCal syntax rejection identifying the empty argument. |
| `MacroWithMissingExpression` | A membership binding omits its set expression. | PlusCal syntax rejection identifying the empty `with` expression. |
| `MacroWrongArity` | A syntactically complete call supplies one argument to a two-parameter macro. | PlusCal semantic rejection identifying the wrong number of arguments. |

Each negative check requires its specific diagnostic, exit status 255 and byte-identical input with no translation. Its minimal repair must translate and pass SANY on another copy. [C-syntax manual, §§3.2.5–3.2.6 and 3.5](https://lamport.azurewebsites.net/tla/c-manual.pdf)

## Optional corpus edits

`--corpus` runs the original `Consensus.tla` from the pinned Examples checkout. Use `--edited` to also pass a copy with exactly `when chosen = {};` changed to `when (chosen = {});`. Use `--edited-learn-proofs` to additionally check both original and edited `AddTwo.tla` and `FindHighest.tla`. The provided LearnProofs copies must group `x + 2` and `i + 1`, respectively, in their assignments. Each edited input must retain the original translation and every byte outside the selected edit.

```sh
python3 Tools/Conformance/PlusCal/Macros/check.py \
  --jar .build/reference/tla2tools.jar --java java \
  --corpus .build/reference/Examples \
  --edited /absolute/path/to/edited/Consensus.tla \
  --edited-learn-proofs /absolute/path/to/edited/LearnProofs
```

The corpus check verifies exact input digests, requires the generated action to contain the selected grouping after retranslation, and runs SANY on every regenerated copy. It also checks the supplied Consensus model with TLC and requires exactly four distinct states. The TLAPS and CommunityModules directories default to `tlapm/library` and `community` beside the JAR. Override them with `--tlaps-library` and `--community-modules`. Both directories are verified against the corpus manifests. [Reference library setup](../../../ExamplesCorpus/README.md#reference-libraries)

[Corpus findings and reference behavior](Findings.md)
