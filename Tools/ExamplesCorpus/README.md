# TLA+ Examples corpus

Use the [pinned tlaplus/Examples checkout](https://github.com/tlaplus/Examples/tree/c84456b3f5add8b6398872821fd7dd37bc63f1e7) at revision `c84456b3f5add8b6398872821fd7dd37bc63f1e7`. From the TLAPlusSyntax root, pass the checkout directory to the development executable.

~~~sh
swift run -c release --package-path Tools/ExamplesCorpus ExamplesCorpus \
  --corpus .build/reference/Examples > .build/examples-corpus.jsonl
~~~

Each regular `.tla` file gets one JSON record in relative path order. The scanner skips symbolic links and `.git` directories. File diagnostics carry half-open UTF-8 byte ranges. The runner takes each file's earliest diagnostic by byte offset and records its code and the source token at or immediately after that offset. A strict rejection without a diagnostic has a separate `strictModuleRejected` entry.

The summary's `rankedFailures` groups those entries by diagnostic code and token. `rankedFailureFamilies` groups related blockers, such as operator parameters. `rankedFailureDetails` divides each family by the observed form, such as `CASE`, `LAMBDA`, `BY` or an indexed LET definition. Each ranking counts a file once and sorts by frequency. A first failure can hide later gaps in the same file.

The per-file record distinguishes diagnostic-free parsing, strict single-module acceptance, printer and token byte equality, token positions, and visitor traversal. The visitor's token order and expression visits are checked against the tree, including balanced callbacks. An edit requires all those checks to pass. The runner wraps the first eligible natural literal in parentheses. It can use a boolean or the bare reference that forms an operator definition's entire body when there is no eligible natural. It verifies that only those two characters were added, the previous occurrence ID is stale, and the edited module reparses strictly with the expected typed group. The summary distinguishes verified, failed, ineligible and unattempted edits.

Corpus findings appear in the report. Command, inventory and output errors exit with a failure status.

## Optional SANY

Pass absolute paths to Java and the reference JAR and enable SANY explicitly.

~~~sh
swift run -c release --package-path Tools/ExamplesCorpus ExamplesCorpus \
  --corpus .build/reference/Examples --sany \
  --java /absolute/path/to/java --jar "$PWD/.build/reference/tla2tools.jar" \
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

The fixture run produces three file records. Two are strict modules, one has a verified edit, and one strict module has no eligible edit. The remaining file retains its bytes and reports a missing module terminator. The edited fixture imports a sibling and can exercise the opt-in SANY path.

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

## Reference libraries

The hosted Examples check includes the genuine [TLAPS.tla source](https://github.com/tlaplus/tlapm/blob/3d9a552eaa963ed13473bdbe2313bc5dfdb31833/library/TLAPS.tla) from tlapm. It makes the module available to SANY. It does not invoke the TLAPM proof manager. To reproduce the hosted classpath, download and verify that file, then add the library directory to the SANY command above.

~~~sh
tlaps="$PWD/.build/reference/tlapm/library"
mkdir -p "$tlaps"
curl -fsSL https://raw.githubusercontent.com/tlaplus/tlapm/3d9a552eaa963ed13473bdbe2313bc5dfdb31833/library/TLAPS.tla -o "$tlaps/TLAPS.tla"
echo "168d7c1606062b35451f465c464f1d3cf609e4ca75b45f07c698cc748b2d1540  $tlaps/TLAPS.tla" | shasum -a 256 -c -
swift run -c release --package-path Tools/ExamplesCorpus ExamplesCorpus \
  --corpus .build/reference/Examples --sany --java "$JAVA_HOME/bin/java" \
  --jar "$PWD/.build/reference/tla2tools.jar" --tlaps-library "$tlaps" > .build/examples.jsonl
swift Tools/ExamplesCorpus/check.swift check .build/examples.jsonl
~~~

For separate dependency investigations, pass a trusted module directory or JAR with `--community-modules`. The search order is the tools JAR, optional community modules and optional TLAPS library. Enriched results record the ordered classpath. Keep the environment identical across each original/edit pair. A run without the pinned library can fall below the published baseline.
