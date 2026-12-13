# Syntax benchmarks

Run the external Swift package from the repository root.

```sh
swift run --package-path Tools/Benchmarks -c release SyntaxBenchmarks 3
```

The optional argument sets the number of samples per workload and defaults to three. The program emits CSV with one row per sample. Times are integer nanoseconds from the monotonic uptime clock. For comparisons, record the Swift version, operating system, architecture, and repository revision. Compare samples from the same configuration. The Swift executables emit measurements. The separate comparison script applies relative budgets.

| Workload | Size | Single edit |
|---|---|---|
| Nested groups | 1,000 or 10,000 nested parentheses around one literal | Replace the innermost `0` with `9`. |
| Wide declarations | 1,000 or 10,000 definitions with identical literal bodies | Replace only the middle definition's `0` with `9`. |

Each sample measures module construction through the typed builder, a full syntax visitor walk, 20 parent reads from an already positioned leaf, an edit by visitor-discovered occurrence ID, exact byte printing of the revised module, and synchronous release of both module roots. The original and revised roots stay alive until the release phase to include reclamation of their shared storage. The visitor retains only counts and the occurrence ID. Independent expected text, node counts, and stale-ID checks run outside the timed phases and fail the command if any sample produces the wrong result.

## Clean Release builds

Run this check on a quiet machine before a release or when investigating a reported slowdown. Fetch the baseline tag first and commit the candidate locally. The command builds trusted Git revisions. Uncommitted edits are excluded.

```sh
mkdir -p .build
python3 Tools/Benchmarks/build_time.py --baseline 0.1.0 --candidate HEAD \
  > .build/build-time.json 2> .build/build-time.log
```

By default the tool builds each revision three times on the same host, reversing the order on alternate pairs. Each build starts from a fresh archive with its own SwiftPM build directory. Timing covers `swift build -c release -j 4` for the root package. Archive extraction and cleanup are outside the measurement. System and toolchain caches can stay warm. Increase `--runs` for a noisy machine.

The budget allows a **20%** increase in median wall time, matching the relative timing allowance below. Exit code 0 is within budget, 1 indicates a regression and 2 means the comparison could not run. The JSON includes resolved revisions, toolchain, host, raw samples in nanoseconds and medians. Keep host names private when sharing results. CI exercises the comparison logic with fixtures. The six full builds run on demand.

The [0.1.0 release](https://github.com/RoyalPineapple/TLAPlusSyntax/releases/tag/0.1.0) recorded 85.5 s for a clean Release build and 57.1 s for 0.0.8 on one arm64 Mac with Swift 6.4.2. These single observations motivated the budget. Use a fresh paired comparison for a decision. If the budget is exceeded, repeat under quiet conditions, then profile the slower build before changing the implementation. Keep the original result and record any accepted cost with the release evidence.

### Investigating parser build time

In 0.1.0, passing a different closure for each expression boundary caused Swift 6.4.2 to specialize the entire expression loop repeatedly. Most of the extra time went into the Swift optimizer's release-hoisting passes. The parser now passes the stopping rule as a value. Keep the rule shared between the current token and lookahead, and mask the caller's boundary inside nested groups.

If build time regresses, collect a separate compiler profile on each revision. For example, from a clean checkout with a Swift toolchain that supports SIL pass timing, run

```sh
profile=$(mktemp -d)
mkdir "$profile/stats"
swift build -c release -j 4 --target TLAPlusSyntax --scratch-path "$profile/build"
bin=$(swift build -c release --scratch-path "$profile/build" --show-bin-path)
find Sources/TLAPlusParser -name '*.swift' | sort > "$profile/sources"
swiftc -swift-version 6 -package-name tlaplussyntax -I "$bin" -I "$bin/Modules" \
  -parse-as-library -module-name TLAPlusParser -O -whole-module-optimization \
  -emit-sil -o "$profile/parser.sil" @"$profile/sources" \
  -stats-output-dir "$profile/stats" -Xllvm -sil-print-pass-time \
  -Xllvm -sil-min-pass-time=3 > "$profile/passes.log" 2>&1
grep 'parseSequenceExpression' "$profile/passes.log" | swift demangle
```

Compare the parser frontend's SIL optimization time in the statistics files. Look for repeated expensive passes on specializations of the same function. The log threshold is in milliseconds. Use uninstrumented builds for the budget comparison and check parsing throughput separately.

## Positioned parent measurements

Medians of three Release samples on arm64 macOS 27.3 with Apple Swift 6.4.2.
The baseline used the root walk at `1de1612` with the same timing probe.
The second run used parent references, single-path occurrence lookup and
upward replacement. The parent phase excludes locating the leaf.

| 10,000 elements | Parent reads before / after | Edit before / after | Traversal before / after |
|---|---:|---:|---:|
| Nested groups | 61.66 ms / 833 ns | 8.75 ms / 3.47 ms | 26.41 ms / 32.11 ms |
| Wide declarations | 7.12 ms / 834 ns | 7.65 ms / 7.77 ms | 18.78 ms / 22.29 ms |

Caching parent data removes the repeated root walk. Allocating and retaining
parent links also increases the cost of full traversal. These local samples
do not establish portable timing or memory budgets.

## Incremental module documents

Run `swift run --package-path Tools/Benchmarks -c release DocumentBenchmarks`.
One digit is inserted into a declaration in the middle module. Each input
contains 10,000 definitions distributed evenly across the outer modules.
The benchmark alternates the order of full and incremental parses. The
warm-up verifies the selected integer edit in its module. Each pair must
match the expected bytes and agree on diagnostics, node kinds, child order,
UTF-8 ranges, token presence, spelling and trivia. The reuse callback must
report exactly the unchanged outer-module occurrences in source order.

The timers include parse transition validation and callback recording.
Tree comparison runs outside the timers. The process peak RSS includes
verification, so compare peak memory using the same verification on both
revisions. The no-argument CSV schema is unchanged.

| Outer modules | Modules reused | Full parse | Incremental parse |
|---:|---:|---:|---:|
| 1 | 0 | 32.83 ms | 32.83 ms |
| 10 | 9 | 32.80 ms | 3.34 ms |
| 100 | 99 | 33.21 ms | 0.56 ms |

These are medians of five local macOS Release samples using the parser
at `f21cdf7`, before the positioned tree check. The edit in a single
module leaves no sibling to reuse.
These synthetic timings do not predict performance on the Examples corpus.

## Incremental declarations within one module

```sh
swift run --package-path Tools/Benchmarks -c release DocumentBenchmarks --declarations 5
```

This mode changes an integer in the first, middle or last of 10,000 operator
definitions in one generated module. It seeds the prior parse once, warms
each workload, and rotates the order of full parsing, module-only reuse, and
opt-in declaration reuse. Each timed parse is checked against an independent
clean parse for bytes, diagnostics, tree shape, token trivia and positions.
Expected declaration callback counts are 9,999, 4,999 and 0 respectively.

The optional sample count defaults to five. This mode has its own CSV and
leaves the checker’s no-argument document benchmark unchanged. The prior
parse and transition setup are outside timing, as in the pinned [SwiftParser
incremental benchmark](https://github.com/swiftlang/swift-syntax/blob/51d9b4a7d007e6e63c95ab1ce9e34c3cced6ffee/SwiftParserCLI/Sources/swift-parser-cli/Commands/PerformanceTest.swift#L38-L70).

## Large module assembly and editing

```sh
swift run --package-path Tools/Benchmarks -c release ModuleBenchmarks 3
swift run --package-path Tools/Benchmarks -c release ModuleBenchmarks 3 /path/to/module.tla
```

The first command exercises 120 nested groups and modules with 1,000 and
10,000 definitions. The wide inputs use CRLF, two ordered imports and no
final newline. The second command reads and measures one complete module
from disk. The sample count defaults to three, with one warm-up per input.

CSV times cover byte parsing, a source-accurate visitor walk, typed assembly
using the parsed frame and declaration layouts, insertion of one typed
definition, and printing. The edit targets the middle declaration by
occurrence when it is an operator definition on a new line. Otherwise the
edit appends a definition before the footer. The inserted definition starts
with one LF. All existing bytes, including the footer trivia, stay in place.

Every sample checks the original and reassembled bytes, the exact inserted
byte range, the edited module's strict reparse and its token, expression and
declaration counts. Synthetic workloads have independent expected counts.
A supplied file must pass strict parsing under the current parser nesting
limit. Use `SyntaxBenchmarks` to measure deeper typed construction. The
separate parse and visitor phases follow the pinned SwiftSyntax
[parsing](https://github.com/swiftlang/swift-syntax/blob/51d9b4a7d007e6e63c95ab1ce9e34c3cced6ffee/Tests/PerformanceTest/ParsingPerformanceTests.swift)
and [visitor](https://github.com/swiftlang/swift-syntax/blob/51d9b4a7d007e6e63c95ab1ce9e34c3cced6ffee/Tests/PerformanceTest/VisitorPerformanceTests.swift)
controls.

### Positioned declaration traversal and signature editing

```sh
swift run --package-path Tools/Benchmarks -c release ModuleBenchmarks --positioned-declarations 3
```

This mode generates 1,000 or 10,000 mixed function and theorem declarations,
with a three-member constant declaration in the middle. It measures parsing,
typed traversal of function bindings and theorem proof positions, a checked
signature edit, and exact printing. The checked edit changes one higher-order
signature from arity one to two and includes the API's module validation.

The mode has its own CSV and skips its first sample as a warm-up. It checks
parent occurrences, counts, independently expected bytes with preserved
separator comments, stale IDs, and a strict reparse outside the timed phases.

### Typed module and declaration-list visitation

```sh
swift run --package-path Tools/Benchmarks -c release ModuleBenchmarks --module-visitor 5
swift run --package-path Tools/Benchmarks -c release ModuleBenchmarks --module-visitor 5 /path/to/module.tla
```

The synthetic inputs contain 20, 60 or 120 nested modules, or one module
with 10,000 definitions. Each sample visits the same parsed input from a
typed `ModuleSyntax` and a type-erased `Syntax` root. The timed phase includes
typed callbacks. The erased variant also includes the initial validating cast.
Each sample checks token, member and balanced module and list counts.

For a same-machine comparison, run the existing `ModuleBenchmarks 5
/path/to/module.tla` in both revisions and compare its `traversal_ns` column
for the same file. Use the same binary configuration and include medians after
warm-up. The new mode has its own CSV. The existing output and checker keep
their schema.

Build separately from the measured process when collecting peak resident
memory. Use a fresh build directory to record clean client build time on each
host, and record the Swift version, architecture and revision with the CSV.

```sh
swift build --package-path Tools/Benchmarks -c release --product ModuleBenchmarks
module_benchmark_bin=$(swift build --package-path Tools/Benchmarks -c release --show-bin-path)/ModuleBenchmarks

# macOS
/usr/bin/time -l "$module_benchmark_bin" 3 /path/to/module.tla
# Ubuntu with GNU time
/usr/bin/time -v "$module_benchmark_bin" 3 /path/to/module.tla
```

The process peak includes parsing, reassembly, editing and all verification.
Report local observations alongside the input byte and node counts.

## Retained document heap on macOS

```sh
swift build --package-path Tools/Benchmarks -c release --product DocumentBenchmarks
document_benchmark_bin="$(swift build --package-path Tools/Benchmarks -c release --show-bin-path)/DocumentBenchmarks"
"$document_benchmark_bin" --retained-memory 5

generated_module=/absolute/path/to/generated-module.tla
retained_dir=$(mktemp -d)
for run in 1 2 3 4 5; do
  "$document_benchmark_bin" --retained-memory 5 "$generated_module" > "$retained_dir/run-$run.csv"
done
```

Each process checks documents with 1,000 and 10,000 definitions spread over
four modules. A supplied generated file adds a real workload to the same
run. Before taking samples, the benchmark verifies exact input bytes, clean
diagnostics and positioned module and declaration counts. Synthetic counts
have independent expected values. The first lifetime sample for each input
warms up the parser and is omitted from the CSV.

On macOS, `malloc_zone_statistics(NULL, ...)` sums the registered malloc
zones. This benchmark records the `size_in_use` field at three points
while the input byte buffer stays alive. The held reading follows the
parse and its autorelease pool drain. The after reading follows return from
the function that alone held the syntax document. A weak reference checks
that the benchmark's holder has been released. The readings include other
live process allocations and allocator rounding. Runtime caches and other
process activity can affect the residual. Peak RSS separately measures the
resident pages reached during the process. [Apple allocator implementation](https://github.com/apple-oss-distributions/libmalloc/blob/main/src/malloc.c#L3339-L3357)

The CSV reports raw before, held and after bytes. It also reports signed
held minus before, held minus after, and after minus before deltas. Compare
per-workload medians and the observed residuals across fresh processes on
the same OS, architecture, toolchain and allocator configuration. There
are no pass/fail thresholds for resource measurements. This mode reports
an explicit unsupported error on other platforms. Existing benchmark
modes and the peak RSS checker retain their current schemas.

Run the same lifetime measurement around fresh typed syntax construction.

```sh
swift build --package-path Tools/Benchmarks -c release --product SyntaxBenchmarks
syntax_benchmark_bin="$(swift build --package-path Tools/Benchmarks -c release --show-bin-path)/SyntaxBenchmarks"
"$syntax_benchmark_bin" --retained-memory 5
```

This mode uses the existing nested-parentheses and wide-declaration
workloads at 1,000 and 10,000 elements. A preflight checks independently
expected output bytes, token counts and expression counts. It releases that
fixture before the measured samples. Each sample constructs and releases
one typed module. Run fresh processes as above to compare medians.

## Same-machine regression budgets

Build the two revisions in separate directories. In each checkout, run the
following commands with a different unused output directory in `$out`.
Use the same Swift toolchain, hardware, OS and build configuration.

```sh
swift build -c release --package-path Tools/Benchmarks
bin=$(swift build -c release --package-path Tools/Benchmarks --show-bin-path)
python3 Tools/Benchmarks/check.py capture "$out" --revision "$(git rev-parse HEAD)" \
  --syntax "$bin/SyntaxBenchmarks" --document "$bin/DocumentBenchmarks"
```

For a revision predating the checker, pass its two binary paths and commit
to the current script. Keep the input directories outside the checkout.
Run `python3 Tools/Benchmarks/check.py compare "$before" "$after"`.
Run the checker tests with `python3 -B -m unittest discover -s Tools/Benchmarks`.

The defaults compare five fresh processes per executable, using the median
of their per-phase medians and the median of peak resident bytes. These
initial budgets allow a 20% increase per timing with a minimum allowance
of 1 microsecond, and 15% for peak RSS. The checker returns 1 for regressions
and 2 for invalid evidence. Shared hosted runners are unsuitable for these
comparisons. The pinned SwiftSyntax performance harness measures instruction
counts on macOS. Elapsed time needs more allowance for scheduler noise.

The arm64 macOS comparison of `e266208` with `973a9f0` passed all 32 budgets.
For 10,000 elements, traversal increased 0.5% for nested groups and 15.2%
for wide declarations. Median peak RSS increased 2.5% for syntax and 0.7%
for documents. The wide traversal change warrants investigation. These
measurements cover the visitor changes after the parent reference baseline.
They do not supersede the earlier comparison against `1de1612`.

## TLC configuration construction and reparse

```sh
swift run --package-path Tools/Benchmarks -c release ConfigurationBenchmarks 3
```

Each workload warms up once before printing CSV samples. The executable
measures typed construction, exact printing, reparsing and traversal for a
128-level set and sets with 1,000 or 10,000 elements. The optional argument
sets the sample count and defaults to three. Every sample checks bytes,
directive order, integer order and set depth against independent expectations.

Before timing, the executable constructs and prints 129- and 1,024-level
sets. The parser must retain those bytes and the following invariant directive
while reporting its current nesting limit. A separate grammar control checks
that the builder rejects a set as an override target and that the parser
retains the invalid source, a missing target and the following directive.
Control status is written to stderr. Measurements have no pass/fail timing
threshold.
