# Project handoff

## Active revision

Use an ordinary clone of the private RoyalPineapple/TLAPlusSyntax repository.
Fetch `development/language-coverage` and check its tip against draft PR #1.
The Wave 39 code and controls end at `0d42763`. The branch also contains
the recovery of Waves 33–35, parent references, trimmed expressions and
typed TLA+ symbolic postfix construction. Keep the PR in draft. Do not merge,
release or modify SwiftTLA.

## Integrated capabilities

The [native inventory](../Tools/ExamplesCorpus/PlusCal.md) protects 11
strict C-style algorithms plus a separate document case for Consensus.
Clients must unwrap `algorithm.loop` and `loop.assignment` when present.
Processes, labeled statements, indexed targets, macros, guards, skip,
braced conditionals and grouped with statements share the positioned overlay and TLA+
expression parser. Compound statement parsing uses an explicit stack.
The depth regression covers 127 accepted levels and rejects the next level.
The [benchmark](../Tools/Benchmarks/README.md) records faster parent access
and the measured increase in full traversal time.

## Next work

Start with either/or and verified prose boundaries in the three remaining
byzpaxos examples. Preserve the restriction on labels within a with body. Remaining areas include process locals,
process and label fairness, simultaneous assignment, control transfer,
procedures and the P dialect. Keep strict and document counts separate.
Use [coverage](Coverage.md) and the [architecture review](ArchitectureReview.md)
for independent TLA+ and storage work.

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

- The macOS Debug and Release suites each passed 419 tests. The external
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
  Twelve native edits passed retranslation and SANY on both versions.
  TLC checked both versions of Consensus, Simple, Lock, Peterson,
  Barriers, MCQuicksort and MCBinarySearch.
- Reproduce the [12 edit checks](../Tools/ExamplesCorpus/PlusCal.md#reproduction)
  with the pinned JAR, Java 21 and verified libraries. The extra theorem
  module belongs only on the fair-loop classpath.

## Checklist

- [x] Recover and normalize repository state.
- [x] Complete Wave 33 variable declaration lists.
- [x] Add C-style definition blocks and sequential assignments.
- [x] Add macros, process loops, indexed writes, guards, skip and fair algorithm markers.
- [x] Add braced conditionals, else-if chains and grouped with bindings.
- [ ] Complete PlusCal corpus coverage, tracked separately from marker detection.
- [ ] Complete TLA+ grammar coverage.
- [ ] Complete typed construction and rewriting coverage.
- [ ] Close justified SwiftSyntax architectural differences.
- [ ] Complete diagnostics and recovery.
- [ ] Implement incremental parsing against full reparses.
- [ ] Complete builders and interpolation.
- [ ] Establish performance and memory regression budgets.
- [x] Compile a macOS client that imports both syntax and parser pairs.
- [ ] Validate external Swift clients across platforms.
- [ ] Validate macOS and Ubuntu.
- [ ] Prepare API documentation and examples.
- [ ] Establish release readiness.
