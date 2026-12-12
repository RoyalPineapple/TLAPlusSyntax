# Syntax benchmarks

Run the external Swift package from the repository root.

```sh
swift run --package-path Tools/Benchmarks -c release SyntaxBenchmarks 3
```

The optional argument sets the number of samples per workload and defaults to three. The program emits CSV with one row per sample. Times are integer nanoseconds from the monotonic uptime clock. For comparisons, record the Swift version, operating system, architecture, and repository revision. Compare samples from the same configuration. The client uses no timing thresholds.

| Workload | Size | Single edit |
|---|---|---|
| Nested groups | 1,000 or 10,000 nested parentheses around one literal | Replace the innermost `0` with `9`. |
| Wide declarations | 1,000 or 10,000 definitions with identical literal bodies | Replace only the middle definition's `0` with `9`. |

Each sample measures module construction through the typed builder, a full syntax visitor walk, an edit by visitor-discovered occurrence ID, exact byte printing of the revised module, and synchronous release of both module roots. The original and revised roots stay alive until the release phase to include reclamation of their shared storage. The visitor retains only counts and the occurrence ID. Independent expected text, node counts, and stale-ID checks run outside the timed phases and fail the command if any sample produces the wrong result.
