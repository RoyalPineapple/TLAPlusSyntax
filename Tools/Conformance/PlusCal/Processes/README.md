# PlusCal process controls

Run the checker with Python 3.8 or newer, the pinned Examples checkout, the official v1.7.4 JAR and a directory containing edited `Simple.tla` and `SimpleRegular.tla` copies. The TLAPS library defaults to `tlapm/library` beside the JAR. Use `--tlaps-library` to select a different path. The checker verifies the TLAPS library and the original corpus inputs by digest. [Reference library setup](../../../ExamplesCorpus/README.md#reference-libraries)

```sh
python3 Tools/Conformance/PlusCal/Processes/check.py \
  --jar .build/reference/tla2tools.jar --java java \
  --corpus .build/reference/Examples \
  --edited-directory /absolute/path/to/edited/TeachingConcurrency
```

The checker verifies these exact changes to the first labeled assignment, including the original spaces and retained translation.

| Module | Original | Edited |
|---|---|---|
| `Simple` | `a: x[self] := 1 ;` | `a: x[self] := (1) ;` |
| `SimpleRegular` | `a1: x[self] := {0,1} ;` | `a1: x[self] := ({0,1}) ;` |

Both versions of each module must translate on a disposable copy, preserve the full physical algorithm comment and pass SANY. The edited versions must regenerate the corresponding `EXCEPT` updates with the grouped value. The automated check runs the supplied `Simple.cfg` model for both versions and requires 723 distinct states at depth 11.

The checked-in `ProcessForms` fixture covers a membership process set, an equality process identifier, initialized local variables, indexed assignment targets and labeled statement sequences. Two mutations derive specific negative controls from that fixture. Removing the set expression requires the translator's `Empty process id` diagnostic with unchanged input. Replacing the set with `MissingWorkers` translates and requires an unknown-operator semantic diagnostic from SANY. Restoring `1..2` yields the passing fixture. [C-syntax manual, §3.3](https://lamport.azurewebsites.net/tla/c-manual.pdf)

[Corpus results](Findings.md)
