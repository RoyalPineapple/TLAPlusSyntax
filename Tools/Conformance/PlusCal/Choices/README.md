# PlusCal `either` and `or` controls

Run the checker with Python 3.8 or newer, the pinned Examples checkout, the official v1.7.4 JAR and a directory containing flat `BPConProof.tla`, `PConProof.tla` and `VoteProof.tla` edits. It uses the same digest-verified proof libraries and separate extra library directory as [FairLoops](../FairLoops/README.md).

```sh
python3 Tools/Conformance/PlusCal/Choices/check.py \
  --java "$JAVA_HOME/bin/java" --jar .build/reference/tla2tools.jar \
  --corpus .build/reference/Examples --edited-directory /absolute/path/to/edited/modules \
  --tlaps-library "$refs/tlaps" --community-modules "$refs/community" \
  --extra-library "$extra"
```

| Module | Original domain | Edited domain | Selection |
|---|---|---|---|
| `BPConProof` | `Ballot` | `(Ballot)` | The acceptor's `with` around `either Phase1b(b)`. |
| `PConProof` | `SUBSET Value` | `(SUBSET Value)` | The `with` alternative calling `Phase1c(S)`. |
| `VoteProof` | `Value` | `(Value)` | The `with` alternative calling `VoteFor(b, v)`. |

The checker verifies each pinned source digest and locates the algorithm's closing brace using the first line of epilogue prose. Its edit check requires exactly two added parentheses and preserves every other byte, including the epilogue and stale translation. The regenerated versions must preserve the physical comment, contain the grouped existential domain and pass SANY through the corresponding sibling chain. Both versions of `VoteProof` also run the supplied TLC model. [Library setup](../../../ExamplesCorpus/README.md#reference-libraries)

`LabeledBracedChoice` covers two braced alternatives with multiple statements, a semicolon after the first brace, labels in the alternatives and a labeled successor. `MixedChoiceClauses` combines a braced assignment, two bare macro calls, a bare `with` statement and an assignment following the choice.

| Mutation | Required official translator diagnostic |
|---|---|
| Remove all `or` alternatives | `either` statement has no `or` |
| Empty a braced alternative | `Empty statement list` |
| Drop the final clause's semicolon before the following assignment | `Expected ";" but found "y"` |
| Remove the label from the successor to labeled alternatives | `Missing label at the following location` |

Each mutation exits 255 and leaves its copy byte-identical with no translation. Restoring the removed syntax or label must translate and pass SANY on a fresh copy. [Release behavior and corpus results](Findings.md)
