# PlusCal fair algorithm and labeled loop controls

Run the checker with Python 3.8 or newer, the pinned Examples checkout, the official v1.7.4 JAR and a directory containing all three edited files.

| Module | Original | Edited |
|---|---|---|
| `SumSequence` | `n := n+1` | `n := (n+1)` |
| `Lock` | `await l = 1;` | `await (l = 1);` |
| `Peterson` | `await ~c[Other(self)] \/ turn = self;` | `await (~c[Other(self)] \/ turn = self);` |

Each edit must preserve every other byte, including the stale translation. The checker verifies the pinned input digests, translates disposable copies, compares whole physical algorithm comments, inspects refreshed actions and runs SANY. It also checks the weak fairness conjunct in `SumSequence` and runs the supplied `Lock` and `Peterson` TLC models.

`SumSequence` imports `SequencesExtTheorems.tla`. Put that module alone in a separate directory for `--extra-library`. The checker reads it using the [extra library manifest](ExtraLibrary.sha256) and copies only verified modules into the scratch classpath. The existing CommunityModules and TLAPS paths can be overridden with `--community-modules` and `--tlaps-library`. Their defaults are `community` and `tlapm/library` beside the JAR. [Corpus library setup](../../../ExamplesCorpus/README.md#reference-libraries)

```sh
extra="$(mktemp -d)"
curl -fsSL --retry 3 'https://raw.githubusercontent.com/tlaplus/CommunityModules/1805e9d5e1cef05d74806309fb87788e69b48f26/modules/SequencesExtTheorems.tla' \
  -o "$extra/SequencesExtTheorems.tla"
python3 Tools/Conformance/PlusCal/FairLoops/check.py \
  --java java --jar .build/reference/tla2tools.jar \
  --corpus .build/reference/Examples --extra-library "$extra" \
  --edited-directory /absolute/path/to/edited/modules
```

[Corpus results](Findings.md)
