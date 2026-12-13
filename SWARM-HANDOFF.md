# TLAPlusSyntax · original coordinator handoff

This records the 12 December 2026 startup assignments and evidence.
Use the [project handoff](Documentation/Handoff.md) and
[release plan](Documentation/Plan.md) for current integration guidance.

**Working directory** — `/Users/alex/Development/TLAPlusSyntax`  
**Starting point** — 12 December 2026, local construction prototype through step 05  
**First delivery** — parse the existing Counter module, edit one occurrence through the existing typed API, print, reparse and reproduce the intended TLC counterexample. Then deliver the PlusCal loop in step 07.

## Instructions to the coordinator

Lead up to **three GPT-6.2 Sol workers at high reasoning effort** alongside yourself. You own integration, shared interfaces, validation, and the final report. Keep workers productive on disjoint files. They write implementation and tests together, review their own diff, and return changes **untested**. You build and test each assembled batch once. Repair observed failures at their owner. Keep passing components intact.

The owner's overriding direction is to make the package immediately familiar to the SwiftSyntax team. Inspect the corresponding upstream implementation first. Port the code directly where practical. Preserve its names, file layout, typed views, source positions, traversal conventions, tests and generation workflow. Require a concrete grammar difference or failing example for a departure. Retain licensing, attribution and modification notices. Keep the package independent of SwiftTLA. No edits to SwiftTLA or its trains.

**Read first** — [port policy](Documentation/SwiftSyntax.md), [implementation queue](Documentation/Plan.md), [grammar contract](Documentation/Grammar.md), [consumer examples](Documentation/Integration.md), [pinned source index](Documentation/References.md). [DESIGN.md](DESIGN.md) describes the longer-term architecture. Its API sketches are illustrative. The existing external client is executable evidence.

## Protect the starting point

At the original handoff, `main` had no commits, the project files
were untracked and no remote was configured. The inventory commands
below were used to establish the starting point.

```sh
cd /Users/alex/Development/TLAPlusSyntax
git status --short --branch
git remote -v
git rev-parse --verify HEAD || echo "No baseline commit yet"
swift --version
```

- [ ] Inventory the original files including hidden configuration. Preserve concurrent changes. Keep `.build`, `.swiftpm`, downloaded tools and evidence directories out of commits.
- [ ] If authorized to commit, review the explicit project paths and establish a local baseline commit before creating worktrees. Otherwise record a read-only file/hash inventory and use exclusive file ownership in the existing directory. Never reset, clean or stash away the starting files.
- [ ] Check the pinned sources and JAR before deleting or rebuilding anything. The local SwiftSyntax reference is inside `.build`. A package clean could remove it. Only inspect that reference.
- [ ] Share the baseline, ownership table, exact interface spellings and fixture locations with all workers. No worker stages, commits, pushes, runs CI, edits the manifest, rewrites another owner's files or launches further workers.
- [ ] Use local evidence first. Remote creation, publication, tags and changes to other repositories require separate authorization.

### Existing evidence to retain

The original 11 tests passed in Debug and Release on macOS. The original CLI and both reference modules are in [Examples/Counter](Examples/Counter). The retained logs are `.build/debug-final.log`, `.build/release-final.log` and `.build/counter-bzdu_o40/`. These are historical results for the starting files. No Linux, parser or full-language claim follows.

- SwiftSyntax pin — `51d9b4a7d007e6e63c95ab1ce9e34c3cced6ffee`. Look under `.build/upstream/swift-syntax-51d9b4a7d007e6e63c95ab1ce9e34c3cced6ffee/Sources/`. If absent, use the [pinned upstream tree](https://github.com/swiftlang/swift-syntax/tree/51d9b4a7d007e6e63c95ab1ce9e34c3cced6ffee).
- Official TLA+ tools v1.7.4 — `.build/reference/tla2tools.jar`, SHA-256 `936a262061c914694dfd669a543be24573c45d5aa0ff20a8b96b23d01e050e88`. [README](README.md) gives the download command. Use the same version for both controls.
- No parser currently exists. A raw token test already preserves a supplied nested comment. It does **not** show that a lexer finds the comment. The current declaration constructors and generator are partial ports. Treat those distinctions as acceptance criteria.

## Batch 1 · get the reader through Counter

### Coordinator's first change

Add the SwiftPM product and target `TLAPlusParser` depending only on `TLAPlusSyntax`, and a parser test target. Keep the construction library independent of parsing. Use `package` access narrowly for raw construction across targets. Keep pointer management and raw storage out of public API. Publish the following contract to workers before they write code.

| Boundary | Agreement |
|---|---|
| Source | `import TLAPlusParser` and `Parser.parse(source: text)` return a `SourceFileSyntax`. Support an exact UTF-8 byte entry for conformance cases. Make the parser type module-qualifiable beside `SwiftParser.Parser`. |
| Tree | `SourceFileSyntax` belongs to TLAPlusSyntax. It exposes the existing `ModuleSyntax` and original tokens. EOF and trailing trivia have one owner. Capturing the whole source as one string is insufficient. |
| Diagnostics | Recovering parse preserves the file. A strict single-module query rejects errors, missing/unexpected nodes, unsupported regions, trailing garbage and extra modules. Follow SwiftParser's existing diagnostic separation. Record exact names in the dispatch note. |
| Lexer | Adopt the pinned `Lexer.Cursor`, `Lexer.Lexeme` and `Lexer.LexemeSequence` conventions. Agree on token kinds, lookahead and how trivia and byte spans reach raw tokens. |
| Shared grammar | The coordinator owns the raw factories, syntax schema, token-kind vocabulary and generated output. Workers propose missing kinds in one list. Do not fork a second AST or duplicate the token enum. |
| Conformance | The unchanged builder client and independent inputs must exercise the same typed nodes. The new reader client belongs in a separate example. The existing Counter executable remains the control. |

Check three integration hazards yourself. `ModuleSyntax.init?` currently expects exactly seven children and builds declaration values from them. Its construction and replacement paths force unwrap after rebuilding. Invalid source must never reach those assumptions unchecked. `RawSyntax.withLeadingTrivia` and `SyntaxProtocol.syntaxTextBytes` currently use leading trivia. Preserve source ownership when adding parsed tokens. Finally, `ModuleSyntax.replacing` must preserve everything outside the selected spelling, including comments and CRLF, and reject stale IDs.

### Dispatch these three assignments together

**Sol A · SwiftParser lexer port**  
Own `Sources/TLAPlusParser/Lexer/` and `Tests/TLAPlusParserTests/Lexer/` only. Read upstream `SwiftParser/Lexer/{Cursor,Lexeme,LexemeSequence,Lexer}.swift`. Port cursor movement, lexeme boundaries and lookahead. Adapt tokens for module delimiters, keywords, identifiers, naturals, escaped strings, prime, infix operators, qualified references and comments. Keep original bytes and positions. Exercise nested block comments, line comments, CRLF, non-ASCII trivia, EOF, invalid bytes, longest matches and missing terminators. Return the actual lexeme API and any divergence from upstream. Do not implement declaration parsing.

**Sol B · SwiftParser parser port**  
Own `Sources/TLAPlusParser/` outside `Lexer/` and `Tests/TLAPlusParserTests/Parser/`. Read upstream `Parser.swift`, `ParseSourceFile.swift`, `TokenConsumer.swift`, `LoopProgressCondition.swift`, `Recovery.swift` and `Expressions.swift`. Use A's exact lexeme contract and the coordinator's factories. Deliver the Counter grammar first. Cover the declaration sequence, expression grouping, prime, conjunction, membership and range. Parse from tokens, never from lines. Preserve malformed and unsupported input with diagnostics. Explicitly classify layout-sensitive junctions you cannot yet read. Bound recovery and deep input. Do not implement an alternate scanner or change the shared schema.

**Sol C · independent reader evidence**  
Own `Examples/Reader/`, `Tests/TLAPlusParserTests/Conformance/` and `Tools/Conformance/`. Prepare literal fixtures before seeing parser output. Adapt the [pinned syntax corpus](Documentation/References.md) including named expected errors. Compare tree structure, spelling, ranges and byte fidelity separately. Provide a reader client using the same typed visitor pattern as Counter. Add an optional isolated Tree-sitter comparison with the same inputs and a compatible runtime. No production dependency. Keep each comparison's expected data independent of the printer. Hand the coordinator the run commands, input identities and expected observations. Leave execution to the coordinator.

**Coordinator · core and integration**  
Own `Package.swift`, `Sources/TLAPlusSyntax/`, `CodeGeneration/`, core tests, existing reference harness and docs. Keep upstream provenance in [SwiftSyntax.md](Documentation/SwiftSyntax.md). When a worker needs an interface change, resolve it once and send the updated contract to affected workers. Regenerate centrally. Keep the existing Counter package unchanged. Wire the reader's output into the reference harness. Never silently substitute the original builder output for the reader result.

### Acceptance for step 06

- [ ] Parse Counter from bytes. Check the named module, declarations and typed operator/operand structure. Verify the visitor sees the guard bound and the invariant bound as distinct occurrences. Inspect both IDs and UTF-8 ranges.
- [ ] Rebuild the input byte stream by enumerating actual tokens and trivia. Test both generated Counter and a manually formatted variant with a nested comment, Unicode, tabs and CRLF. Require byte equality before editing.
- [ ] Change only `count < 3` to `count < 4` through the guard operand ID. Require no other byte difference, a new tree identity and rejection of the old ID. Reparse and inspect the new guard and unchanged invariant independently.
- [ ] Require strict rejection of a missing body, unterminated comment, unconsumed token and unsupported form. Preserve the bytes in recovery mode. No hang, crash or silent success.
- [ ] Run SANY and TLC on the reader's actual files. Prove the harness uses those files by recording hashes. Original has four states. The edited model violates `TypeOK` at 4. A parser crash or parse error never earns the negative-control result.
- [ ] Record the structural comparison, covering the Counter slice and the more demanding families in [Grammar.md](Documentation/Grammar.md). Separate matched trees, deliberate syntax errors, unsupported forms, disagreements and unavailable tooling. A missing comparison leaves that box open.

## Batch 2 · PlusCal and broader TLA+ syntax

Freeze the working parser interfaces before handing out this batch. The coordinator owns new target declarations, shared expression grammar decisions, generated files and the final reference run.

| Worker | Exclusive files | Deliverable |
|---|---|---|
| A | `Sources/PlusCalSyntax/` and corresponding tests | C-style Counter loop with typed labels, variable initialization, while and assignment. Reuse TLA+ expression nodes. Embed an algorithm as a single physical comment region. |
| B | `Sources/PlusCalParser/` and corresponding tests | Open that region as a typed overlay in the original coordinate space. Preserve dialect and delimiters. Call the shared TLA+ expression reader. No comma or semicolon splitting. Unsupported P-style forms remain lossless and explicit. |
| C | `Tools/Conformance/PlusCal/` and `Examples/PlusCalCounter/` | Translator harness in a temporary copy, independently expected states, label mutation, and corpus cases from both official and community sources. |
| Coordinator | Core, TLA+ parser, manifest, generator and integration | Make the expression entry accept caller-owned terminators at valid grammar depth. Extend the operator table, junction layout and instance grammar in the order exposed by real inputs. |

- [ ] Build and parse the [CounterPCal example](Documentation/Integration.md). Locate its loop and assignment. Reprinting must emit one algorithm. Editing a label must mark the previous translation stale.
- [ ] Run the official translator on a disposable copy. Require successful translation, SANY and TLC. Compare visible `count` values 0, 1, 2, 3 with explicit treatment of control steps and terminal stuttering. Preserve original source and existing translation bytes.
- [ ] Parse both refinement modules from step 05, inspect the substitution node and repeat the reference check after a structural substitution edit. Keep the shifted-substitution error distinct from a parser failure.
- [ ] Keep broad PlusCal, proof syntax, CFG and editor support in the backlog until this slice is green. Subsequent batches follow the pinned corpus by production family. Publish coverage per operation rather than claiming the entire language.

## One integration run per assembled batch

Workers return file paths, exact upstream files and edits, new test names, expected failures, unresolved dependencies and **UNRUN**. Review ownership and license records before stacking work. Order the changes by dependency, with shared schema and manifest first, lexer and parser next, then clients and conformance. One coordinator runs the checks on matching source. No overlapping generation or edits while checks are reading that source.

```sh
set -eu
cd /Users/alex/Development/TLAPlusSyntax
CodeGeneration/generate.sh --check
swift test --jobs 2
swift test --jobs 2 -c release
python3 Tools/check-counter.py .build/reference/tla2tools.jar \
  --java /opt/homebrew/opt/openjdk@21/bin/java
```

The commands above are the **existing** baseline. Use `java` on PATH if the local Homebrew path differs. Add the new reader or translator checks supplied by C to the same run. Retain a unique evidence directory with tool versions, candidate identity, command status, inputs and diagnostics. Check both Apple and Linux builds before claiming portability. No hosted job is implied by these instructions.

Always keep the deep construction/release, shared-child lifetime, traversal mode, stale ID and deterministic generation tests. The original client must still produce exactly the following five observations.

| Input | Required result |
|---|---|
| Counter | Four distinct states, exhausted, no error |
| Guard bound raised to 4 | Invariant `TypeOK` violation with trace 0 through 4 |
| Original with deadlock checking enabled | Deadlock at 3 with trace 0 through 3 |
| Concrete and abstract counters | Four distinct concrete states, refinement holds |
| `n <- count + 1` | Both modules resolve, abstract initial property fails on the initial concrete state |

On failure, retain the first differing bytes, typed node path or missing diagnostic. Route it to the owner. Recheck affected cases after a concrete repair and run the complete batch once on the final candidate. Use waiting time for reviewing the next independent fixtures. Never weaken a negative control or count an opaque round trip as a parsed tree.

**Return to the owner** with the candidate SHA or source inventory, completed boxes, upstream deviations, exact test and reference results, evidence paths, remaining unsupported forms, and the next failing example. Keep the scope of any unrun checks explicit.
