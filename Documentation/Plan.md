# Road to the 0.1.0 feature-complete beta

The beta covers the syntax of TLA+, both PlusCal dialects and TLC configuration files. The waves below describe the release criteria. [Current coverage](Coverage.md) and the [architecture review](ArchitectureReview.md) record the evidence so far.

## Permanent scope

The package represents, parses, constructs, traverses, edits and prints source. Syntax diagnostics, recovery and explicit trivia belong here. The parser and tokens are public. The lexer stays internal and the syntax products remain usable without a parser.

Semantic analysis, name resolution, type checking, model checking, proof checking and PlusCal translation are outside the project. So are compilation, evaluation, a runtime, a language server and an opinionated formatter. A proof node describes the written steps. A PlusCal region identifies source boundaries. Builders supply separators for new syntax and preserve the caller's layout. None of these operations requires interpreting a specification.

Keep Java, TLC, SANY and SwiftTLA out of production dependencies. Independent development checks can run reference tools on copies of emitted source. Report their results separately from syntax support.

## API changes

There is no backward compatibility requirement. When two APIs represent the same production, keep one canonical layout and migrate the examples, tests and development tools together. Remove obsolete entry points and projections. Describe breaking changes in the release notes so external clients can migrate directly.

Byte preservation is a separate requirement. Changing a Swift API must preserve the spelling, position and trivia of untouched source, including malformed input.

## Wave 1 — Finish the language

- Close the remaining symbolic operator declaration and substitution forms, expression selectors and binders, and structured proof syntax including nested `ASSUME … PROVE`.
- Check both PlusCal dialects, nested comments, host comment boundaries and translation marker ownership. Exercise configuration syntax separately.
- Account for each alternative in the [pinned grammars](References.md) in the published [expression](ExpressionCoverage.md), [module and proof](ModuleCoverage.md), [PlusCal](PlusCalCoverage.md) and [configuration](Configuration.md) coverage documents. Record reference version differences and distinguish unsupported valid input from invalid source.
- For each alternative, keep an independently written positive example and a negative control. Verify the tree and exact bytes. Retaining unsupported text in recovery does not count as a typed parse.

## Wave 2 — Make the APIs consistent

For each supported construct, publish evidence for six operations.

| Operation | Evidence |
|---|---|
| Parse | A strict parse consumes the entire input and yields the intended node. |
| Construct | A public typed constructor or builder produces the intended tokens and layout. |
| Inspect | Named children, lists and ranges identify the right occurrences. |
| Visit | A visitor reaches children in source order with matching pre- and post-visits. |
| Replace | One occurrence changes safely, stale IDs fail and a reparse confirms the intended shape. |
| Print | Untouched source, comments, line endings and trailing trivia survive byte for byte. |

Move repetitive declaration layouts, accessors, collections and visitor dispatch into the generator. Check generated output for drift and exercise it from an external package.

## Wave 3 — Harden the implementation

- Keep malformed bytes, represent missing tokens, report accurate ranges and resume at a reliable boundary. Exercise truncation, fuzz inputs and deep nesting with bounded work.
- Test both token boundaries, operator precedence and grouping after edits. Include changes that produce valid source with the wrong tree.
- Compare incremental and full parses after damage and repair, including diagnostics, ranges, tree shape and bytes.
- Measure memory, traversal and editing on deep, wide and real generated modules. Compile an independent client that imports SwiftSyntax alongside this package.

## Wave 4 — Freeze the public design

Review each public API against [SwiftSyntax conventions](SwiftSyntax.md). Reconcile the documentation and examples with the shipped products. Migrate external clients to the selected API. Record the public surface, supported toolchains, SwiftSyntax interoperability and performance on one candidate revision. Run the release checks on that same revision. Publish `0.1.0` only after all four waves have evidence on that candidate.

## Release evidence

- Capture the public symbol inventory for all library products on one
  candidate. Record the candidate revision or source fingerprint,
  toolchain and platform with the declaration and conformance inventory.
- Run Swift package tests on macOS and Ubuntu. Record toolchain, OS, revision and architecture. Build an external client with the library as a dependency and check the dependency graph.
- Run fast tree and printer tests without a JDK. Run the separate reference job with a pinned official tools artifact, its SHA-256, Java version, module search paths, input hashes, commands and full diagnostics. Missing tools mean the reference gate is pending.
- Keep generated files deterministic. Compare clean build time, import time, retained memory and time to walk, edit, print and release 1,000 then 10,000 nested expressions. Test wide declaration lists separately. Investigate growth beyond the expected effect of output size.
- Publish a support table per construct with independent columns for build, lossless read, typed read, edit, reference acceptance and known limitations. Include input counts, errors and skipped cases.
- Before public distribution, verify that [NOTICE](../NOTICE), [upstream licenses](../LICENSES) and file-level modification notices cover all bundled third-party material.

## Completion criteria for the Examples corpus

Use the [pinned inventory](../Tools/ExamplesCorpus/README.md) for each integration. Keep a result for every original path, including wrappers, duplicates, proof modules and examples that the reference tools reject. Compare each result with its previous level before updating the baseline. Rank unsupported forms by first failure, reduce representative cases into independent fixtures and rerun the entire inventory after each batch.

- Every file must reproduce its exact bytes. Check token ranges, visitor order and source identity even after recovery.
- Every valid production must have typed structure. Count full source files separately from the single-module query. Preserve preambles, epilogues and additional modules without hiding errors in the module body. For example, BufferedRandomAccessFile.tla contains three module headers.
- Verify typed inspection and a local edit on every eligible module. Check unaffected source, changed structure, stale occurrence IDs and strict reparsing. Record why a file has no eligible edit and expand the probes until every editable form has evidence.
- Check original and edited source with the same dependencies. Preserve independent evidence for missing imports, invalid syntax, semantic failures, version differences and unavailable tooling. A previously accepted original must retain acceptance after a semantics-preserving edit.
- Exercise embedded algorithms independently in both dialects. Require a typed algorithm, local edit, translation, and a typed read of the official translation. Run selected behavioral controls with TLC. A TLA+ comment alone gives no PlusCal credit.
- Refresh the pin in a dedicated change. Review added, removed and renamed paths and keep minimized regressions even if their upstream files disappear. Complete coverage requires zero unexplained gaps across the corpus and the separate grammar matrices.

## Historical Counter control

```tla
---- MODULE Counter ----
EXTENDS Naturals
VARIABLES count

Init == count = 0
Next == (count < 3) /\ (count' = count + 1)
TypeOK == count \in 0..3
====
```

```text
INIT Init
NEXT Next
INVARIANT TypeOK
CHECK_DEADLOCK FALSE
```

The transition relation admits exactly `0 → 1 → 2 → 3`. This run deliberately permits the terminal state. An independent checker must see four distinct states. Replace only the guard's `3` with `4` while retaining `TypeOK`. The next run must violate `TypeOK` at 4. Compare the two trees and the edited source. Changing both bounds would invalidate the control. Require the precise invariant failure, not merely a nonzero process exit. Repeat the positive run with deadlock checking enabled and require the distinct deadlock at 3. This separates action structure, invariant selection and command semantics.
