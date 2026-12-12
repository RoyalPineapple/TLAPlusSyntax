# Project handoff

## Active revision

Use an ordinary clone of the private RoyalPineapple/TLAPlusSyntax repository.
Fetch `development/language-coverage` and check its tip against draft PR #1.
Wave 45 includes the P-style process implementation at `6892443` and the
[35 native edit controls](../Tools/ExamplesCorpus/PlusCal.md). Keep the PR in draft. Do not merge,
release or modify SwiftTLA.

## Integrated capabilities

All 35 pinned PlusCal paths have typed edit checks, including six P-style
examples. Twenty-five parse strictly. Ten require an explicit
UTF-8 end position before prose or punctuation. Sequential statements are
available through `algorithm.statements`. The convenience `algorithm.loop`
and `loop.assignment` are optional. A binding can omit its initializer,
so `initialValue` and `initializerOperator` are optional as well.

The overlay supports process fairness, label modifiers, initialized and
uninitialized locals, goto, assertions, braced and bare conditionals,
grouped bindings, mixed choices, labeled loops, macros and indexed writes.
P-style processes retain their physical delimiters. Simultaneous assignments
have separate members and ordered index and field components.
An unexpanded macro cannot supply implicit scope for a previous value.
The reference translator accepts a semicolon between a braced then arm
and else. The native parser still rejects that form.

Generated TLA+ declaration lists, EXTENDS and VARIABLE(S) retain positions.
The incremental document API reuses unchanged outer modules. All 31
document-only edits compare the resulting tree with a full reparse.
The [benchmark](../Tools/Benchmarks/README.md) records faster parent access
and the measured increase in full traversal time.

## Next work

Next are procedures, calls and return, algorithms without globals,
and generated statement layouts. Continue measuring parent traversal and
memory. Use [coverage](Coverage.md) and the [architecture
review](ArchitectureReview.md) for independent TLA+ and storage work.

## Recovery record

The previous coordinator left an original checkout at `3abeb72` with a large
uncommitted tree, a candidate Git directory under `.build`, and Wave 33 drafts.
On 2026-12-12 those were copied to a sibling recovery directory,
`/Users/alex/Development/TLAPlusSyntax-recovery-20261212`, before the clean
worktree was created. It contains the candidate Git directory and bundle,
the complete original worktree patch and untracked-file archive, Wave 33
drafts, the previous integration evidence, pinned reference tools and upstream
source checkouts. Do not remove that recovery
directory until the integrated branch and its validation evidence are secure.
An ordinary clone does not need it for past committed work.

The pending generator, generated-source and NOTICE attribution edits were
reconciled from the original checkout. `CodeGeneration/generate.sh --check`
passed before Wave 33 integration.

## Validation on 2026-12-12

- The macOS Debug and Release suites each passed 469 tests. The external
  Examples package passed 28 tests and its document self-check passed five.
  Generated output was deterministic.
- The 420 documents retained their bytes and 422 typed outer modules.
  The strict reader accepted 391. All 422 module edits passed native checks.
  The hosted Examples job also checks per-path SANY baselines.
- The independent comparison matched 36 typed structures and eight expected
  native rejections. Tree-sitter disagreed on four cases. The native grammar
  model results matched all 69 SANY controls.
- Counter, refinement, deadlock, mutated guard, shifted substitution and
  PlusCal Counter controls passed. All 35 embedded originals translated.
  All 35 native edits passed retranslation and SANY on both versions.
  TLC checked both versions of Consensus, Simple, Lock, Peterson,
  Barriers, MCQuicksort, MCBinarySearch, VoteProof, Echo, MCChangRoberts,
  2PCwithBTM, FourQueens, LeastCircularSubstring and DiningPhilosophers.
- Reproduce the [35 edit checks](../Tools/ExamplesCorpus/PlusCal.md#reproduction)
  with the pinned JAR, Java 21 and verified libraries. The extra theorem
  module is isolated from the general TLA+ corpus classpath.

## Checklist

- [x] Recover and normalize repository state.
- [x] Complete Wave 33 variable declaration lists.
- [x] Add C-style definition blocks and sequential assignments.
- [x] Add macros, process loops, indexed writes, guards, skip and fair algorithm markers.
- [x] Add braced conditionals, else-if chains and grouped with bindings.
- [x] Add mixed choices, process fairness, initialized locals, assertions and indexed previous values.
- [x] Add goto, label modifiers, default initialization and all 29 C-style corpus edits.
- [x] Verify typed edits and reference translations for all 35 PlusCal paths.
- [ ] Extend PlusCal beyond the pinned examples.
- [ ] Complete TLA+ grammar coverage.
- [ ] Complete typed construction and rewriting coverage.
- [ ] Close justified SwiftSyntax architectural differences.
- [ ] Complete diagnostics and recovery.
- [x] Reuse untouched sibling modules against full document reparses.
- [ ] Extend incremental parsing inside edited modules and overlays.
- [ ] Complete builders and interpolation.
- [ ] Establish performance and memory regression budgets.
- [x] Compile a macOS client that imports both syntax and parser pairs.
- [ ] Validate external Swift clients across platforms.
- [x] Validate macOS and Ubuntu on the draft branch. Recheck each new head.
- [ ] Prepare API documentation and examples.
- [ ] Establish release readiness.
