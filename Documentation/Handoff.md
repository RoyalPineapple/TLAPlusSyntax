# Project handoff

## Active revision

The [0.0.8 release](https://github.com/RoyalPineapple/TLAPlusSyntax/releases/tag/0.0.8)
at `5e2b81d` recorded contextual PlusCal assignment fields. For current
client code, use the [structured proof examples](../README.md#structured-proofs),
[PlusCal migration notes](../README.md#pluscal) and
[configuration guide](Configuration.md). The measurements below identify
their own revisions.

Keep subsequent work in small draft PRs. Verify the expected head and
required checks against the latest base before enabling auto-merge.
Use the [release evidence checklist](Plan.md#release-evidence) to assemble
results for a release candidate.

## Syntax only

Represent source and recover syntax errors. Leave binding, typing, proof
checking, execution and translation to clients. A repeated substitution
target is still a syntax occurrence. External validators belong in separate
development tools. [Library scope](../README.md#scope)

## Integrated capabilities

The TLA+ parser offers a single-module reader, a document reader and
expression, declaration, operator-definition and declaration-list fragments.
Use `requireSingleCompleteModule()` for strict single-module parsing.
Fragments retain EOF trivia and unexpected source in their roots.
`requireCompleteSyntax()` checks the whole fragment before returning the
typed node. Selected recovery diagnostics carry delimiter insertion edits.
[Reading fragments](../README.md#parsing-source-fragments)

`StringLiteralExprSyntax(content:)` and `ExprSyntax.string(_:)` build a
single quoted token. The parser-backed `TLAPlusSyntaxBuilder` validates
parenthesized expression holes in typed templates and provides result
builders for tuple, call and index elements. Authored layout APIs cover
inline junctions, operator body boundaries, tuple elements, function
constructor bodies and infix separators. Check the assembled module with
`validatingLayout()` when placement affects parsing.
[Expression builders](../README.md#expression-builders)

Generated TLA+ views cover the declaration list, imports, variables,
constants, recursive signatures, symbolic and ordinary operator definitions,
indexed functions and theorems. Typed `LOCAL` composition retains the
qualifier and its comments. `ProofSyntax` distinguishes terminal and
structured proofs. The generator also emits PlusCal statement and
collection layouts and the TLC directive vocabulary. The language visitors
use the same iterative walker, including balanced post-visits after skipped
children. [Architecture review](ArchitectureReview.md)

All 35 pinned PlusCal paths have typed edit checks, including six P-style
examples. Twenty-five parse strictly. Ten require an explicit
UTF-8 end position before prose or punctuation. Sequential statements are
available through `algorithm.statements`. Each explicit label belongs to its
positioned `LabeledStmtSyntax`, including the label on a single sequential while.
The convenience `algorithm.loop` projects the underlying while when it is the
sole statement. A binding can omit its initializer,
so `initialValue` and `initializerOperator` are optional as well.

The overlay supports print statements, process fairness, label modifiers, initialized and
uninitialized locals, goto, assertions, braced and bare conditionals,
grouped bindings, mixed choices, labeled loops, macros and indexed writes.
P-style processes retain their physical delimiters. Simultaneous assignments
have separate members and ordered index and field components. The parser
recognizes previous-value syntax on the right of supported indexed and
field assignments. Procedures, calls, returns and a semicolon before
C-style else have separate controls. [Procedure controls](../Tools/Conformance/PlusCal/Procedures/Findings.md)
Global declarations can be absent, so `algorithm.variable` is optional.
The initializer for macros plus a loop requires matching dialects.

Use the builder's `SourceFileSyntax(topLevelItems:endOfFileToken:)` to
assemble modules and `ExtramodularTextSyntax(bytes:)` as one document.
You can pass a parsed document's `topLevelItems` to reuse its layout.
Supply the item separators in their trivia. A standalone module's final
trivia precedes the next item or the document's final trivia, and only the
document owns an EOF token. The builder checks boundaries by reparsing.
[Document construction controls](../Tests/TLAPlusSyntaxBuilderTests/DocumentConstructionTests.swift)

Use `SourceFileSyntax.replacingOuterModule(_:with:)` to replace one direct
module by occurrence ID, including when siblings have identical names.
The document keeps its exterior text and EOF. Pass a replacement that
belongs inside a document and therefore has no EOF token.
[Document edit controls](../Tests/TLAPlusSyntaxBuilderTests/OuterModuleEditingTests.swift)

Use `LetInExprSyntax.positionedDeclarations` with the builder to insert
before or replace one direct LET member. Use a constant directive's ID
to append a typed binding to that section. Both edit paths retain
surrounding source. [Local definition edits](../README.md#inserting-a-local-definition),
[configuration edits](Configuration.md).

The incremental document API reuses unchanged outer modules and can opt in
to reuse eligible operator declarations in an unchanged suffix of an edited
module. Document edit controls compare incremental output with a full reparse.
[Incremental parsing](SwiftSyntax.md#incremental-document-parsing)

## Evidence at the 0.0.6 baseline

The pinned Examples floors cover 420 files and 422 typed outer modules.
Of 391 strict single-module reads with verified native edits, 374 have
accepted SANY pairs. The document-only probe adds 31 native edits and 23
accepted SANY pairs. The probes read and edit retained source, and SANY
checks parsing and semantic processing of each tested version.
[Coverage and per-path baselines](Coverage.md)

The configuration probe covers 235 pinned Examples files, including four
without a value to edit. [Configuration syntax](Configuration.md#limits-and-validation)

The 0.0.6 development measurement rebuilt 8,403 declaration contents with
typed constructors and assembled 268 modules using authored trivia and
retained frames. Checked removal of 44 parenthesis pairs across 31
definitions yielded byte equality for every measured declaration content
and complete module. With parentheses left in place, 8,372 declaration
contents and 237 modules matched exactly. SANY accepted all 268 modules
independently.
[0.0.6 validation](https://github.com/RoyalPineapple/TLAPlusSyntax/releases/tag/0.0.6)

## Checking edits

A no-op module rewrite should preserve the original revision, bytes and
expression callback coverage. For an edit, compare the emitted bytes with
an independently prepared change at the selected occurrence. Reparse and
compare the syntax shape as well. A valid identifier such as `DOMAINy` can
otherwise hide an unintended change to `DOMAIN(x)`. Use `rewriteChecked`
for role, comment and layout validation. Report ineligible files separately
when a test requires a particular expression kind.
[Module rewrites](../README.md#rewriting-expressions-throughout-a-module)

## Next work

Extend declaration and expression coverage and retain recovery controls at
each new boundary. Keep generation, construction, diagnostics and storage
changes reviewable independently. Measure wide traversal after visitor
changes. [Architecture review](ArchitectureReview.md), [Benchmarks](../Tools/Benchmarks/README.md)

## Recovery record

On 2026-12-12 the uncommitted changes from checkout `3abeb72`, Wave 33 drafts
and validation inputs were archived before integration into a clean worktree.

The pending generator, generated-source and NOTICE attribution edits were
reconciled from the original checkout. `CodeGeneration/generate.sh --check`
passed before Wave 33 integration.

## Earlier validation on 2026-12-12

- A local sample of 134 development modules passed strict parsing and
  checks of bytes, token positions and traversal.
- The macOS Debug and Release suites each passed 489 tests. The external
  Examples package passed 31 tests and its document self-check passed five.
  Generated output was deterministic.
- The document runner preserved bytes and positions and checked each edited
  tree against a full reparse. The hosted Examples job enforced per-path
  native and SANY baselines.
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

## Recovery-era checklist

- [x] Recover and normalize repository state.
- [x] Complete Wave 33 variable declaration lists.
- [x] Add C-style definition blocks and sequential assignments.
- [x] Add macros, process loops, indexed writes, guards, skip and fair algorithm markers.
- [x] Add braced conditionals, else-if chains and grouped with bindings.
- [x] Add mixed choices, process fairness, initialized locals, assertions and indexed previous values.
- [x] Add goto, label modifiers, default initialization and all 29 C-style corpus edits.
- [x] Verify typed edits and reference translations for all 35 PlusCal paths.
- [x] Support procedures, calls and return beyond the pinned corpus.
- [x] Support print and mixed declarations in both PlusCal definition dialects.
- [ ] Complete TLA+ grammar coverage.
- [ ] Complete typed construction and rewriting coverage.
- [ ] Close justified SwiftSyntax architectural differences.
- [ ] Complete diagnostics and recovery.
- [x] Reuse untouched sibling modules against full document reparses.
- [x] Add opt-in reuse of eligible operator declarations in edited modules.
- [ ] Extend incremental reuse to more declaration and overlay forms.
- [x] Add typed expression templates and authored expression layout checks.
- [x] Establish initial same-machine timing and peak RSS budgets.
- [x] Compile external clients on macOS and Ubuntu, including both syntax and parser pairs.
- [x] Validate macOS and Ubuntu on the draft branch. Recheck each new head.
- [ ] Extend API documentation and examples.
