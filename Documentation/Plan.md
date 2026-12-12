# First release and implementation order

**Stop planning after this page and the two boundary contracts.** Start by making the example below work. The design describes the eventual library. This page limits the work needed for the first useful cut. Items 01–07 have local macOS evidence. See [coverage](Coverage.md) for supported grammar and remaining work. See [SwiftSyntax port notes](SwiftSyntax.md) for the architecture and limits.

## Three decisions that unblock work

1. **Ship a generator first.** A pure Swift client must be able to construct, inspect, edit and export a useful TLA+ module. No parser dependency in the construction path. Keep parsed templates, editor recovery and public compatibility guarantees out of this first cut.
2. **Freeze one narrow interface.** Typed nodes, lists, UTF-8 ranges and explicit origins are the shared contract. Storage, generator templates and parser engine remain replaceable. Use the SwiftSyntax raw arena and positioned node split. Benchmark before optimizing. Code generation has to earn its complexity on one expression family.
3. **Follow SwiftParser.** Port its lexer and parser infrastructure. Use the community grammar to compare identical inputs and tree projections. Keep the production path native.

## The first client

Write this file using the structural API in [DESIGN.md](../DESIGN.md). No preformatted declaration or module fragments. Canonical spacing is the printer's responsibility. The following fixture uses a bounded variable, a guard, a primed assignment and an invariant. Configure TLC independently with the text below before building a CFG library.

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

## Commit sequence

| Order | Work | Evidence required to move on |
|---|---|---|
| 01 | SwiftPM library, tests, byte positions, token presence, trivia and raw node storage | [x] Exact print including CRLF, trailing trivia, missing siblings, nested comments and Unicode. Two identical references have distinct paths. |
| 02 | Typed module, EXTENDS, variable list, operator declaration, reference, integer, infix, prime, parentheses and conjunction | [x] A separate package builds Counter without SwiftSyntax, Java or parser dependencies. Query declarations by kind. Check output with SANY. |
| 03 | Local replace and origin tracking, independent TLC check | [x] All three Counter checks above pass. Editing one bound preserves every unrelated byte and occurrence. A stale ID is rejected. |
| 04 | One generated conditional node, list, visitor and rewriter | [x] Regeneration twice produces identical bytes. Generated and hand-built nodes share the same traversal API. No build plugin for consumers. |
| 05 | Structural module linking and substitutions | [x] Build and link the two-module [refinement example](Integration.md) without splitting text. Check the actual module closure and exercise one incorrect substitution. |
| 06 | Small reader comparison | [x] The [parser comparison](Grammar.md) has recorded results. Parse, inspect, edit and reparse Counter. Unsupported input cannot pass strict mode. |
| 07 | PlusCal vertical example | [x] Construct one C-style loop, embed it once, translate on a copy, run SANY and replay its user-visible states. Change a label and catch stale translation. |

**First useful checkpoint is 03.** A tag described as construction-only can ship there. Claim typed parsing only after 06. Claim PlusCal support only for the precise forms accepted at 07. Keep non-shipped experiments in development packages.

## Parallel work once 01 lands

- **Construction** owns wrappers, lists, module assembly and printing. Give this owner the shortest path to Counter.
- **Reading** owns the corpus adapter, token spans, operator fixtures and comparison with Tree-sitter. Work from checked-in literal input, not a generator that is still changing.
- **Reference tooling** owns an isolated client, tool identification, the Counter checks, and translator runs in temporary directories. Start with hand-written reference files.
- **Integration** owns storage and public API consistency. Merge the changes before running shared builds. Resolve disagreements on the smallest fixture before adding grammar families.

A single developer can follow the table in order. All interfaces needed for the first handoff are in [Grammar.md](Grammar.md) and [Integration.md](Integration.md). Defer extra packages, a CLI release, a formatter, incremental reparsing, generated schemas for the entire language, a language server and wholesale migration of any consumer.

## Release evidence

- Run Swift package tests on macOS and Ubuntu. Record toolchain, OS, revision and architecture. Build an external client with the library as a dependency and check the dependency graph.
- Run fast tree and printer tests without a JDK. Run the separate reference job with a pinned official tools artifact, its SHA-256, Java version, module search paths, input hashes, commands and full diagnostics. Missing tools mean the reference gate is pending.
- Keep generated files deterministic. Compare clean build time, import time, retained memory and time to walk, edit, print and release 1,000 then 10,000 nested expressions. Test wide declaration lists separately. Investigate growth beyond the expected effect of output size.
- Publish a support table per construct with independent columns for build, lossless read, typed read, edit, reference acceptance and known limitations. Include input counts, errors and skipped cases.
- Before public distribution, verify that [NOTICE](../NOTICE), [upstream licenses](../LICENSES) and file-level modification notices cover all bundled third-party material.

## After the first slice

Extend in consumer order. Add LET and binding forms, INSTANCE, EXCEPT, functions and records, action and temporal operators, C/P PlusCal syntax and richer CFG coverage. Use the [pinned suites](References.md) to choose each next missing form. Preserve unsupported proof text before offering typed proof nodes. Ship features as they become independently useful. Do not make a complete TLA+ type checker a dependency of syntax tooling.

## Completion criteria after Step 07

Prioritize valid TLA+ 2 and both PlusCal dialects, including proofs and the generated TLA+ translation. Keep every shipped library entirely in Swift. Only separate development checks may invoke SANY, the official PlusCal translator or TLC. Check actual printed files in those jobs. A strict Swift parse establishes syntax within the supported grammar. Name resolution, semantic levels, translation and model behavior stay with the reference tools.

Follow SwiftParser for invalid input. Keep all original bytes, mark inserted tokens missing, retain unexpected input and resume at an unambiguous boundary when practical. Strict queries may reject invalid input immediately. Preserve diagnostic ranges and every existing negative control. Never silently repair source. Defer sophisticated recovery, a separate diagnostic visitor and suggested fix-its until valid-input coverage is broad.

Track the [pinned grammar and suites](References.md) by production and alternative. The TLA+ grammar has 41 named productions, but Expression alone has many alternatives. Neither the production count nor a pass rate on a selected corpus measures overall completion. For each family, require an independently authored valid input, typed structure, byte reconstruction, a local edit and reparse, and an invalid control. Track unsupported valid forms separately from malformed inputs and disagreements between references. Keep builder and reader coverage separate in [Coverage.md](Coverage.md).

| Batch | Work | Evidence |
|---|---|---|
| 08 | Nested modules, named theorems, bounded function definitions, labels and colon operators | Finish the three initial RFC files, including malformed cases. Check nested edits and single EOF ownership. |
| 09 | Constants, assumptions and finite sets | Print and reparse nested sets. Check declarations and assumptions with SANY. |
| 10 | Remaining declaration forms, operator parameters, recursive and local definitions, instantiation | Cover each Unit alternative and parameter shape, including operator arguments and substitutions. |
| 11 | Quantifiers, comprehension, records, function constructors, CASE, CHOOSE and LAMBDA | Exercise binder boundaries, mixed delimiters and nested scopes. |
| 12 | Complete operator vocabulary, aliases, actions, fairness, temporal formulas and subexpression references | Compare precedence, fixity and layout against the pinned grammar and SANY. |
| 13 | ASSUME/PROVE, proof steps, labels, USE/HIDE and proofs | Check step boundaries and exact preservation of nested proofs. |
| 14 | C and P PlusCal statements, procedures, macros, processes and fairness | Run both dialect corpora and translate edited copies. Read emitted TLA+ and compare selected TLC traces. |

Run the wider RFC and community suites and real example modules throughout. Before claiming full coverage, account for every alternative, resolve or document version differences, and eliminate unexplained valid-input failures. Extend TLC configuration separately. Keep the release checks above, including both platforms.

## Completion criteria for the Examples corpus

Use the [pinned inventory](../Tools/ExamplesCorpus/README.md) for each integration. Keep a result for every original path, including wrappers, duplicates, proof modules and examples that the reference tools reject. Compare each result with its previous level before updating the baseline. Rank unsupported forms by first failure, reduce representative cases into independent fixtures and rerun the entire inventory after each batch.

- Every file must reproduce its exact bytes. Check token ranges, visitor order and source identity even after recovery.
- Every valid production must have typed structure. Count full source files separately from the single-module query. Preserve preambles, epilogues and additional modules without hiding errors in the module body. For example, BufferedRandomAccessFile.tla contains three module headers.
- Verify typed inspection and a local edit on every eligible module. Check unaffected source, changed structure, stale occurrence IDs and strict reparsing. Record why a file has no eligible edit and expand the probes until every editable form has evidence.
- Check original and edited source with the same dependencies. Preserve independent evidence for missing imports, invalid syntax, semantic failures, version differences and unavailable tooling. A previously accepted original must retain acceptance after a semantics-preserving edit.
- Exercise embedded algorithms independently in both dialects. Require a typed algorithm, local edit, translation, and a typed read of the official translation. Run selected behavioral controls with TLC. A TLA+ comment alone gives no PlusCal credit.
- Refresh the pin in a dedicated change. Review added, removed and renamed paths and keep minimized regressions even if their upstream files disappear. Complete coverage requires zero unexplained gaps across the corpus and the separate grammar matrices.
