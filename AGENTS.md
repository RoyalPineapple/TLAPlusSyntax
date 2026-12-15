# Working on TLAPlusSyntax

These rules apply to every agent and contributor working in this repository.

## Direction for 0.2.0

TLAPlusSyntax is being ported, not redesigned. Two kinds of reference code are
copied faithfully:

- **Shape** comes from swift-syntax **604.0.0** (the latest release): the
  `CodeGeneration/SyntaxSupport` node schema and templates, the raw syntax
  arena, the `SwiftParser` infrastructure, `SyntaxRewriter`, and
  `SwiftBasicFormat`.
- **Grammar** comes from the reference tools: SANY's `tla+.jj`,
  `JunctionListContext`, `OperatorStack` and `Operators` for TLA+;
  `ParseAlgorithm` in pcal.trans for PlusCal, label rules included; TLC's
  `ModelConfig` for `.cfg` files. tlapm's parser is a second witness for proofs.

When a reference does something, do what it does. Keep its names where they
fit, keep its comments where they explain a rule, and record each deliberate
difference in Documentation with the reason. Do not invent a new design where
a reference already has one.

## When a problem appears

Stop and question it before you plan a fix. A failing test, a parse
difference from SANY or a slow build is first a question: why does this
happen, and should it happen at all? Compare against what the reference or
the design says must be true. Name the assumption behind the symptom and check
it in the code, against the reference tool or with a measurement. Always
prefer a systemic fix, one that removes the cause for every case, over a fix
for the one case in front of you. Propose exemptions, longer limits, skips,
baseline entries or workarounds only after the cause is known and cannot be
fixed.

## Licensing

Copied code keeps its license. swift-syntax is Apache-2.0 with the Runtime
Library Exception; tlaplus is MIT; tlapm is BSD-2-Clause.

- Keep the original copyright header on every copied or adapted file and add a
  line saying it was adapted for TLAPlusSyntax.
- Add each upstream repository, its exact revision and its license to
  `NOTICE` and `LICENSES/` before the first file from it lands.
- List copied source files and the changes made in
  `Documentation/SwiftSyntax.md` (or the matching file for the TLA+ tools).

## Checks

Make the changes for a phase first and validate once at the end of the phase.

```sh
swift test --parallel
Tools/SANYComparison/check.sh MASTER_JAR master [EXAMPLES_DIR]
Tools/TLCConfigComparison/check.sh MASTER_JAR [EXAMPLES_DIR]
Tools/PlusCalComparison/check.sh MASTER_JAR
python3 Tools/Benchmarks/build_time.py --baseline 0.1.1 --candidate HEAD
```

- The grammar reference is **tlaplus master 5e4bb0c**, fetched as the
  timestamped snapshot `tla2tools-1.8.0-20261215.021118-145.jar` and pinned by
  digest in `reference.yml` and `examples.yml`. Port from that revision of the
  tlaplus sources. The `Reference drift` job reports how the newest snapshot
  and the v1.7.4 release differ from it, without gating merges. Moving the pin
  is a deliberate change: update the URL, digest and `*.master.baseline` files
  together.
- The comparison tools run SANY, pcal.trans and TLC's configuration reader
  only. They never run the TLC model checker.
- Each `*.baseline` file lists known differences from a reference, each with
  its reason in the comment header. A change that removes a difference must
  delete its line; a change that adds one needs a reason or a fix.
- Clean release build time must not grow past 0.1.1. The critical path is
  TLAPlusSyntax then TLAPlusParser; most of it is SIL optimization spread over
  the hand-written builder and editing APIs, not one hot function.

## Git

Work on a branch and open a draft pull request. Never push to `main`.
