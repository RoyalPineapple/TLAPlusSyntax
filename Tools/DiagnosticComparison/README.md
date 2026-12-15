# First-error comparison

Run from the root with Java 21, the pinned master JAR, Python 3 and Swift 6.

```sh
Tools/DiagnosticComparison/check.sh .build/reference/tla2tools-master.jar .build/reference/diagnostics.jsonl
```

This supplements the acceptance, bracketing and configuration checks. It runs
each comparison tool's Probes directory, five additional SANY inputs in
`compare.py`, and one pcal.trans failure after parsing. SANY's parser and
ModelConfig run directly. pcal.trans runs on a private copy of each file.
The harness checks the JAR digest and never starts the TLC model checker.

The table lists differences for review. Each JSON line records a case ID,
source SHA-256, pinned tool revision, raw reference output, first diagnostic
and Swift diagnostic ID. The reference line and column are one-based.
`start` and `end` are zero-based, half-open UTF-8 byte offsets into the
original file, including the module prefix before a PlusCal algorithm.

- **acceptance** means the parsers disagree on rejection.
- **message** compares the extracted text literally, including operator names.
- **location** compares start bytes, or line numbers when only a line exists.
- **range** means the same start has a different end. An insertion before
  a token is distinct from highlighting the token.
- **limited-precision** means the reference or Swift lacks a full range.
  Missing coordinates stay absent. A line match does not imply a token match.
- **translation-stage** marks pcal.trans errors after successful parsing.
  **downstream-only** identifies those where Swift accepted the algorithm.

The gate checks three accepted controls, the five malformed SANY modules,
two reserved labels and two configuration errors. Reserved labels require
matching messages and ranges. Proof and precedence cases require the same
range. Missing operands require the correct anchor. Configuration errors
require the same line. The junction case checks rejection. The wider table
is informational. A missing result, process failure or unknown rejection
format stops the harness instead of becoming a parser difference.
