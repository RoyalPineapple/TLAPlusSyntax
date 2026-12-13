# Maintenance handoff

The four development waves closed with [0.1.0](https://github.com/RoyalPineapple/TLAPlusSyntax/releases/tag/0.1.0)
at [`082c38ba`](https://github.com/RoyalPineapple/TLAPlusSyntax/commit/082c38ba6b4c99f2bdd549494ce12300135bced4).
This is the feature-complete beta for the [documented grammar](Coverage.md).
Use the [maintenance plan](Plan.md) to decide which changes belong in a release.

## Reproducing a consumer issue

Start with the exact package version, Swift toolchain, smallest failing source
and the public API call. Keep the original bytes, including line endings and
comments. Choose the entry point that matches the consumer's input.

| Input | What to check |
|---|---|
| TLA+ | Use `requireSingleCompleteModule()` for a single module, `Parser.parseDocument(source:)` for exterior text or multiple modules, and `requireCompleteSyntax()` for [fragments](../README.md#parsing-source-fragments). |
| PlusCal | Record the dialect and host comment. Ten of the 35 [example algorithms](Coverage.md#pluscal) require a caller-supplied UTF-8 end offset before trailing material. |
| TLC configuration | Check the word's position in the [directive or binding](Configuration.md#source-forms). For example, `NEXT` can start a directive or spell a model value. |

For a replacement, verify the selected occurrence, untouched bytes and
reparsed child structure. Replacing `(x)` in `DOMAIN(x)` with `y` can produce
a valid identifier, `DOMAINy`, if the tokens join. The [boundary tests](../Tests/TLAPlusSyntaxBuilderTests/CompactReplacementBoundaryTests.swift)
check that the prefix expression survives. For [incremental edits](SwiftSyntax.md#incremental-document-parsing),
compare the result with a full parse, including diagnostics and positions.

## Verifying a fix

Add a failing regression case and an unaffected control. Check the
[grammar and reference differences](Coverage.md#remaining-grammar-coverage)
before changing accepted spellings. Keep external validation separate from
the Swift package tests.

The [final beta PR](https://github.com/RoyalPineapple/TLAPlusSyntax/pull/42/checks)
and [merged build](https://github.com/RoyalPineapple/TLAPlusSyntax/actions/runs/49060796727)
record the checks for 0.1.0. The release includes the public API inventory
and migration notes. Collect [fresh evidence](Plan.md#release-evidence) for
each candidate, including the [per-file corpus checks](../Tools/ExamplesCorpus/README.md).

## Historical records

The 0.1.0 tag preserves the [original assignments](https://github.com/RoyalPineapple/TLAPlusSyntax/blob/0.1.0/SWARM-HANDOFF.md),
[0.0.6 reconstruction measurements](https://github.com/RoyalPineapple/TLAPlusSyntax/blob/0.1.0/Documentation/Handoff.md#evidence-at-the-006-baseline)
and [checkout recovery and earlier validation](https://github.com/RoyalPineapple/TLAPlusSyntax/blob/0.1.0/Documentation/Handoff.md#recovery-record).
