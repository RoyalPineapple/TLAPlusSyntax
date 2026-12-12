# Project handoff

## Active revision

Use an ordinary clone of the private RoyalPineapple/TLAPlusSyntax repository.
Start from the latest `origin/main`. PR #1 merged at `82f8068` and PR #2
merged at `61c48f8`. Check the live draft and merge state before resuming.
Keep subsequent work in small draft PRs. Before opting a validated change
into auto-merge, verify the expected head and all four required GitHub
Actions checks on the latest base. Never bypass them. Do not release or
modify SwiftTLA.

## Syntax only

Use [the SwiftSyntax boundary](../README.md#scope) for every API.
Represent source and recover syntax errors. Leave binding, typing, proof
checking, execution and translation to clients. A repeated substitution
target is still a syntax occurrence. External validators belong in separate
development tools and must never be required by a package product.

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
Procedures, calls, returns and a semicolon before C-style else have
[independent controls](../Tools/Conformance/PlusCal/Procedures/Findings.md).
Global declarations can be absent, so `algorithm.variable` is optional.
The macros and loop initializer throws when their dialects differ.

Generated TLA+ declaration lists, EXTENDS, VARIABLE(S) and operator definition
fields retain positions. The generator also emits four statement layouts
and 36 PlusCal visitor callbacks. The shared iterative walker visits
embedded TLA+ expressions and balances skipped children.
The incremental document API reuses unchanged outer modules. All 31
document-only edits compare the resulting tree with a full reparse.
The [benchmark](../Tools/Benchmarks/README.md) records faster parent access
and the measured increase in full traversal time.

## Next work

A read-only local check covered 134 distinct generated or companion modules
from three SwiftTLA export directories. All parsed strictly with exact byte,
token position and traversal checks. These are local observations without
per-file compiler revision attestations. No exports are vendored here.

Start with string construction (8,867 occurrences across 108 files), then
junction lists and qualified references. Keep generation, builders and
typed interpolation, diagnostics and recovery, and incremental parsing and
storage in separate reviewable changes. Use [coverage](Coverage.md) and
the [architecture review](ArchitectureReview.md). Measure wide traversal
after any visitor changes.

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

- The macOS Debug and Release suites each passed 489 tests. The external
  Examples package passed 31 tests and its document self-check passed five.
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
- [x] Support procedures, calls and return beyond the pinned corpus.
- [ ] Extend remaining PlusCal forms, including print and broader definition blocks.
- [ ] Complete TLA+ grammar coverage.
- [ ] Complete typed construction and rewriting coverage.
- [ ] Close justified SwiftSyntax architectural differences.
- [ ] Complete diagnostics and recovery.
- [x] Reuse untouched sibling modules against full document reparses.
- [ ] Extend incremental parsing inside edited modules and overlays.
- [ ] Complete builders and interpolation.
- [x] Establish initial same-machine timing and peak RSS budgets.
- [x] Compile external clients on macOS and Ubuntu, including both syntax and parser pairs.
- [x] Validate macOS and Ubuntu on the draft branch. Recheck each new head.
- [ ] Prepare API documentation and examples.
- [ ] Establish release readiness.
