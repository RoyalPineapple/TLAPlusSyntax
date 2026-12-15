# TLA+ Examples corpus

Use the [pinned tlaplus/Examples checkout](https://github.com/tlaplus/Examples/tree/c84456b3f5add8b6398872821fd7dd37bc63f1e7) at revision `c84456b3f5add8b6398872821fd7dd37bc63f1e7`. From the TLAPlusSyntax root, pass the checkout directory to the development executable.

~~~sh
swift run -c release --package-path Tools/ExamplesCorpus ExamplesCorpus \
  --corpus .build/reference/Examples > .build/examples-corpus.jsonl
~~~

Each regular `.tla` file gets one JSON record in relative path order. The scanner skips symbolic links and `.git` directories. File diagnostics carry half-open UTF-8 byte ranges. The runner takes each file's earliest diagnostic by byte offset and records its code and the source token at or immediately after that offset. A strict rejection without a diagnostic has a separate `strictModuleRejected` entry.

The summary's `rankedFailures` groups those entries by diagnostic code and token. `rankedFailureFamilies` groups related blockers, such as operator parameters. `rankedFailureDetails` divides each family by the observed form, such as `CASE`, `LAMBDA`, `BY` or an indexed LET definition. Each ranking counts a file once and sorts by frequency. A first failure can hide later gaps in the same file.

The per-file record distinguishes diagnostic-free parsing, strict single-module acceptance, printer and token byte equality, token positions, and SyntaxVisitor traversal. The runner checks each diagnostic-free module in three ways.

- `formatRoundTrip` strips all trivia, formats the tree and reparses it. The comparison checks ordered node kinds, child slots, token kinds, spelling and presence. Equal token spellings alone can hide a change to junction grouping.
- `sourceFormatRoundTrip` applies the same checks to formatted source with the original trivia. It also checks the order and content of comments, including embedded PlusCal, and module prose.
- `formatStable` requires formatting that reparsed source a second time to produce identical bytes.

The structural edit uses a SyntaxRewriter: it wraps the first number literal in parentheses, or else the first string, `TRUE`/`FALSE` or bare name in an operand, junction item or definition body. A module with none of these gets a `----` separator line before its `====`. The runner verifies that only the inserted bytes changed and that the edited module reparses without diagnostics with the edit in place. The summary distinguishes verified, failed, ineligible and unattempted edits.

The three `recovered` rows in [Examples.tsv](Examples.tsv) (KVsnap, LevelSpec, AllocatorImplementation) are modules that SANY master, the grammar reference, rejects: prefix `SUBSET` or `UNION` as an operand of `\` or `\cup` is a precedence conflict there (see [SANYComparison](../SANYComparison)). MCKVsnap and AllocatorImplementation_proof extend two of them, so SANY rejects their originals too and they are `edited` rather than `accepted`. The SANY checks use the reference jar, tlaplus master 5e4bb0c.

Corpus findings appear in the report. Command, inventory and output errors exit with a failure status.

The strict scan is serial by default. Pass `--jobs 2` or `--jobs 3` to validate files concurrently, including when SANY is enabled. Both modes write the same ordered file records and summary for the same validation results. Each active SANY check has its own Java process and temporary module copies. Start with two jobs on a two-core runner and account for other reference checks that may also be running.

## Optional SANY

Pass absolute paths to Java and the reference JAR and enable SANY explicitly.

~~~sh
swift run -c release --package-path Tools/ExamplesCorpus ExamplesCorpus \
  --corpus .build/reference/Examples --sany \
  --java /absolute/path/to/java --jar "$PWD/.build/reference/tla2tools-master.jar" \
  > .build/examples-corpus-sany.jsonl
~~~

For each verified edit, the runner copies regular sibling `.tla` files into a temporary directory and invokes `tla2sany.SANY` on the original bytes. When SANY accepts the original, the runner writes the exact edited bytes to the same module filename and checks them. An original rejection ends the probe with `baselineRejected`. An accepted original followed by a rejected edit reports `editedRejected`. Both versions must pass for `accepted`. Each invocation has a 30-second limit. The runner uses SANY's parsing and semantic processing entry point and discards the temporary copy after the check.

Rejections carry `sany.reason` with a value of `missingModule`, `rootSyntax`, `dependencySyntax`, `semantic` or `unknown`. Syntax reasons require a parse diagnostic and a reported failing file. An explicit unresolved-import diagnostic supplies `sany.missingModule` and may refer to a transitive import. The missing name is the first one SANY reported with the sibling files and reference JAR available to that run. Resolving it may expose further missing imports or semantic errors. Ambiguous output is classified as `unknown`. Timeouts and invocation failures have their own statuses.

## Self-test fixtures

~~~sh
swift test --package-path Tools/ExamplesCorpus
swift run --package-path Tools/ExamplesCorpus ExamplesCorpus \
  --corpus Tools/ExamplesCorpus/Tests/ExamplesCorpusTests/Fixtures
~~~

The fixture run produces three file records. Two are strict modules: one gets a parenthesized literal, the other a separator line. The remaining file retains its bytes and reports a missing module terminator. The edited fixture imports a sibling and can exercise the opt-in SANY path.

## Per-file regression check

The [Examples workflow](../../.github/workflows/examples.yml) checks out the pinned repository separately from the Swift package. It runs the SANY-enabled command above and reports first-blocker families and details, SANY reasons for rejected originals, and first unresolved imports. Counts include model wrappers and Toolbox files as separate inputs.

Run `swift Tools/ExamplesCorpus/check.swift check .build/examples-corpus-sany.jsonl` to compare against [Examples.tsv](Examples.tsv). Each path has a minimum result. Recovered files must preserve bytes, token positions and traversal. Typed files must also pass the strict query without diagnostics. Edited files additionally pass the structural edit and reparse, but SANY rejected their original input. Accepted files pass SANY both before and after the edit. A missing file, failed edit, timeout, invocation error or newly rejected edit fails the check. Gains elsewhere cannot offset a regression.

After reviewing new successes, use the same command with `record` instead of `check`. Recording refuses to lower any existing result. Review and commit the baseline diff alongside the new grammar support. Keep the revision in the workflow and this guide in sync when upgrading the corpus.

The edit probe retains the original candidate order, then tries a string or built-in set, an eligible tuple or a reference in a value position. It avoids substituting parentheses around operator names and direct operator arguments. The reparse must have the same tree shape and token spelling after removing the single inserted group. Files with no eligible occurrence remain a separate count.

## Project coverage report

Run the standalone reporter against the same Examples checkout used to produce the complete corpus JSONL. It prints Markdown for a local report or CI job summary.

~~~sh
swift Tools/ExamplesCorpus/projects.swift \
  .build/reference/Examples .build/examples-corpus-sany.jsonl
~~~

Add a prior TSV to report changes among paths seen in both runs. The reporter accepts the checked-in per-file level baseline and the older TSV format that records `OK` or a first diagnostic. Use the baseline from before the change you want to measure.

~~~sh
swift Tools/ExamplesCorpus/projects.swift \
  .build/reference/Examples .build/examples-corpus-sany.jsonl Tools/ExamplesCorpus/Examples.tsv
~~~

The report uses each `specifications/*/manifest.json` as one project and joins its listed modules to corpus records by exact repository-relative path. A project is fully strict when every listed module has a strict typed module result. The partial count covers projects with a strict result for at least one module and a rejected or missing result for another. Unmatched paths are counted in both directions. Distinct listed paths, including Toolbox copies, count separately.

Model groups come from the manifest metadata. Exhaustive search, generation and simulation are TLC modes. Symbolic-only modules and modules with empty model lists have their own rows. Proof, PlusCal and action composition rows can overlap. Their strict counts measure the TLA+ module read. Model execution, proof checking and parsing embedded PlusCal algorithms have separate checks.

The comparison reports files that gained or lost strict status and counts paths that appear in only one input. The newly strict highlights show up to eight manifest modules with TLC models and eight other manifest modules, ordered by recorded source bytes within each group. The SANY column reports the edit-pair status recorded in the supplied JSONL.

## Structural wrapper edits

When no eligible expression exists, the runner can append a typed separator to an INSTANCE wrapper or to EXTENDS followed only by definitions. It inserts exactly a newline, four dashes and a newline before the closing delimiter's original leading trivia. Checks cover every earlier declaration, the changed token stream, stale occurrence IDs and strict reparsing. It never wraps a potentially higher-order operator argument just to raise the edit count.

## Reference libraries

The hosted job adds five [TLAPS sources](https://github.com/tlaplus/tlapm/tree/3d9a552eaa963ed13473bdbe2313bc5dfdb31833/library) and 23 [CommunityModules sources](https://github.com/tlaplus/CommunityModules/tree/1805e9d5e1cef05d74806309fb87788e69b48f26/modules) to SANY's classpath. Neither library enters the Swift package. The job checks syntax and semantic processing, without invoking the TLAPM proof manager. Use the same JAR, filenames and dependencies for both versions of each module.

To reproduce the hosted environment locally, start from the package root with the pinned Examples checkout and tools JAR in place. The two manifests protect source bytes including line endings.

~~~sh
set -eu
refs="$(mktemp -d "$PWD/.build/libraries.XXXXXX")"
mkdir "$refs/community" "$refs/tlaps"
while read -r hash file; do
  curl -fsSL --retry 3 "https://raw.githubusercontent.com/tlaplus/CommunityModules/1805e9d5e1cef05d74806309fb87788e69b48f26/modules/$file" -o "$refs/community/$file"
done < Tools/ExamplesCorpus/Community.sha256
while read -r hash file; do
  curl -fsSL --retry 3 "https://raw.githubusercontent.com/tlaplus/tlapm/3d9a552eaa963ed13473bdbe2313bc5dfdb31833/library/$file" -o "$refs/tlaps/$file"
done < Tools/ExamplesCorpus/TLAPS.sha256
scripts="$PWD/Tools/ExamplesCorpus"
(cd "$refs/community" && shasum -a 256 -c "$scripts/Community.sha256")
(cd "$refs/tlaps" && shasum -a 256 -c "$scripts/TLAPS.sha256")
swift run -c release --package-path Tools/ExamplesCorpus ExamplesCorpus \
  --corpus .build/reference/Examples --sany --java "$JAVA_HOME/bin/java" \
  --jar "$PWD/.build/reference/tla2tools-master.jar" --tlaps-library "$refs/tlaps" \
  --community-modules "$refs/community" > .build/examples.jsonl
swift Tools/ExamplesCorpus/check.swift check .build/examples.jsonl
swift Tools/ExamplesCorpus/projects.swift .build/reference/Examples .build/examples.jsonl
~~~

For separate investigations, the community path can also be a trusted JAR. The search order is the tools JAR, optional community modules and optional TLAPS library. Enriched results record the ordered classpath. Omitting these libraries can cause baseline regressions.
