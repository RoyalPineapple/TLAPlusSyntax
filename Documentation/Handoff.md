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
`Tools/Conformance/PlusCal/DefinitionBlocks/`. Next, represent sequential
assignments inside one labeled loop so `LearnProofs/FindHighest.tla` can become
a second complete native corpus algorithm. Validate its edited translation
with the official tool and SANY before adding it to the complete baseline.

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

Native PlusCal coverage still has one complete algorithm; the next blockers
include process, macro and statement sequences. PlusCal variable wrappers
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

- [x] Recover and normalize repository state.
- [x] Complete Wave 33 variable declaration lists.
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
