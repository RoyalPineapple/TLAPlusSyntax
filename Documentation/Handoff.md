# Project handoff

## Active revision and work

The published development branch is `development/language-coverage`; fetch its
tip and inspect `git log -5 --oneline` for the current revision. At recovery,
it was `6930dc3ad5aef3c581a035d28565155a55be79d8`. Draft PR #1 targets
`main`. The local candidate commit `facff904c271a89acc2616fc52c8161efc9e509c`
has the same Git tree as the published development commit. Continue from the
published branch in an ordinary checkout; the candidate repository is a
recovery artifact, not the working Git directory.

Wave 33 adds typed PlusCal variable binding lists and parser support. The
declaration layout follows SwiftSyntax pattern binding lists: a declaration
has a keyword and binding list; each binding has a name, initializer operator,
value and optional trailing separator. The last binding owns any terminal
semicolon. Positive and negative fixtures are in
`Tools/Conformance/PlusCal/VariableDeclarations/`.

Wave 34 adds C-style `define` blocks whose children reuse native TLA+ operator
declarations. The block holds a positioned list and optional terminal semicolon.
Its parser calls the shared TLA+ definition parser and preserves typed recovery
for a missing definition body. Controls are in
`Tools/Conformance/PlusCal/DefinitionBlocks/`.

Wave 35 adds positioned sequential assignments inside a C-style while loop.
`LearnProofs/FindHighest.tla` is now the second protected complete native
algorithm. The native control in `Tools/ExamplesCorpus/Sources/PlusCalSequenceControl/`
selects its second assignment by occurrence, edits and reparses it. The next
22 statement-first corpus cases begin with eight `process`, seven `fair`
process and seven `macro` tokens. Choose the next grammar family from those
real examples and retain separate C/P and fairness coverage measurements.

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

## Validation and next work

Wave 33 local validation on macOS, 2026-12-12:

- `CodeGeneration/generate.sh --check` passed.
- Root Debug and Release suites each passed 360 tests.
- The Examples package passed 28 tests and its document self-check passed five controls.
- All 420 corpus documents retained exact bytes and typed outer modules; the
  protected document names and order matched.
- The PlusCal corpus probe found all 35 algorithms, retained exact bytes in
  all 420 files and kept the existing complete `LearnProofs/AddTwo.tla` parse.
  The remaining first diagnostics are 23 statements, six P-style dialect and
  five fairness cases. No algorithm was lost.
- The independent structure check matched 36 native cases, rejected eight
  expected cases, and matched 34 valid and 35 malformed grammar models.
- Counter, refinement, mutated guard, deadlock and substitution reference
  controls passed. The PlusCal Counter translation and TLC controls passed.
- Four new positive variable-list fixtures translated and passed SANY. An
  unclosed initializer received a specific reference syntax diagnostic. The
  missing-value fixture produced only a generic reference failure and is a
  native recovery control. The official translator completed all 35 pinned
  corpus algorithms on disposable copies.

Native PlusCal coverage has two complete algorithms; the next blockers include
processes, macros, P-style syntax and fairness. PlusCal variable wrappers
follow the pinned SwiftSyntax pattern binding collection shape with the
project's existing safe value cursors. `VariableBindingListSyntax` materializes
its positioned children in an array for random-access traversal. Unicode `∈`
is deferred because the pinned v1.7.4 translator rejects that spelling.

Wave 34 local validation on macOS, 2026-12-12:

- Root Debug and Release suites each passed 370 tests.
- The PlusCal corpus probe found all 35 algorithms, retained exact bytes in
  all 420 files, and kept the existing complete algorithm. All nine previously
  definition-first paths now reach a later construct; the first diagnostic
  totals remain 23 statement forms, six P-style and five fairness cases.
- The PlusCal Counter translator, SANY and TLC reference controls passed after
  the shared ancestor-path edit change.
- Three independent definition fixtures and their minimal repairs translated
  and passed SANY. The three negatives distinguish a PlusCal syntax error, a
  generated TLA+ syntax error and an unknown-name semantic error whose SANY
  process exits zero. The controls report diagnostics explicitly.

Wave 35 local validation on macOS, 2026-12-12:

- Root Debug and Release suites each passed 377 tests, and the Examples
  package passed 28 tests. Generation remained deterministic.
- The PlusCal corpus probe found all 35 algorithms, retained exact bytes in
  all 420 files and completed two typed algorithms. The remaining first
  diagnostics were 22 statements, six P-style and five fairness cases.
- `PlusCalSequenceControl` verified the physical `FindHighest` region, typed
  traversal, distinct occurrences, one structural assignment edit, unchanged
  surrounding bytes, stale-ID rejection and strict reparsing. Official
  retranslation preserved the edited algorithm bytes. SANY accepted the
  resulting module with the digest-verified TLAPS library; its supplied TLC
  model exhausted 1,523 generated and 742 distinct states, depth five, with
  all four invariants holding.
- Independent two- and three-assignment fixtures translated and passed SANY.
  The two-assignment TLC control exhausted four distinct states. A separate
  `||` multiple-assignment probe violated its value-order invariant, proving
  the two forms have different meanings. Syntax and semantic negative controls
  received specific reference diagnostics.

- [x] Recover and normalize repository state.
- [x] Complete Wave 33 variable declaration lists.
- [x] Add C-style definition blocks and sequential assignments.
- [ ] Complete PlusCal corpus coverage, tracked separately from marker detection.
- [ ] Complete TLA+ grammar coverage.
- [ ] Complete typed construction and rewriting coverage.
- [ ] Close justified SwiftSyntax architectural differences.
- [ ] Complete diagnostics and recovery.
- [ ] Implement incremental parsing against full reparses.
- [ ] Complete builders and interpolation.
- [ ] Establish performance and memory regression budgets.
- [ ] Validate external Swift clients.
- [ ] Validate macOS and Ubuntu.
- [ ] Prepare API documentation and examples.
- [ ] Establish release readiness.
