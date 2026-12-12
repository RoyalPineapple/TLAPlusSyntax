# TLA+ Examples corpus

Use the [pinned tlaplus/Examples checkout](https://github.com/tlaplus/Examples/tree/c84456b3f5add8b6398872821fd7dd37bc63f1e7) at revision `c84456b3f5add8b6398872821fd7dd37bc63f1e7`. From the TLAPlusSyntax root, pass the checkout directory to the development executable.

~~~sh
swift run -c release --package-path Tools/ExamplesCorpus ExamplesCorpus \
  --corpus .build/reference/Examples > .build/examples-corpus.jsonl
~~~

Each regular `.tla` file gets one JSON record in relative path order. The scanner skips symbolic links and `.git` directories. The final JSON record contains totals and first-failure counts sorted from most to least frequent. File diagnostics carry half-open UTF-8 byte ranges. For the failure ranking, the runner takes the earliest diagnostic by byte offset and records its code and the source token at or immediately after that offset. A strict rejection without a diagnostic has a separate `strictModuleRejected` entry.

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

For each verified edit, the runner copies regular sibling `.tla` files into a temporary directory, invokes `tla2sany.SANY` on the original bytes, then checks the exact edited bytes under the same module filename. The separate baseline status identifies files that need additional module dependencies or fail semantic checks before any edit. Each invocation has a 30-second limit. The runner uses SANY's parsing and semantic processing entry point and discards the temporary copy after the check.

## Self-test fixtures

~~~sh
swift test --package-path Tools/ExamplesCorpus
swift run --package-path Tools/ExamplesCorpus ExamplesCorpus \
  --corpus Tools/ExamplesCorpus/Tests/ExamplesCorpusTests/Fixtures
~~~

The fixture run produces three file records. Two are strict modules, one has a verified edit, and one strict module has no eligible edit. The remaining file retains its bytes and reports a missing module terminator. The edited fixture imports a sibling and can exercise the opt-in SANY path.

## Per-file regression check

The [Examples workflow](../../.github/workflows/examples.yml) checks out the pinned repository separately from the Swift package. It runs the SANY-enabled command above and reports the first blocking family for each failing path. A first failure can hide later gaps in the same file. Counts include model wrappers and Toolbox files as separate inputs.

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
