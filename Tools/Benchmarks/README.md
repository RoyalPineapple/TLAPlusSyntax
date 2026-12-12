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
After a warm-up, the benchmark alternates the order of full and incremental
parses and checks both byte streams and the exact reuse count. The timings
include edit validation and skip output verification.

| Outer modules | Modules reused | Full parse | Incremental parse |
|---:|---:|---:|---:|
| 1 | 0 | 32.83 ms | 32.83 ms |
| 10 | 9 | 32.80 ms | 3.34 ms |
| 100 | 99 | 33.21 ms | 0.56 ms |

These are medians of five local macOS Release samples using the parser
at `f21cdf7`. The edit in a single module leaves no sibling to reuse.
These synthetic timings do not predict performance on the Examples corpus.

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
