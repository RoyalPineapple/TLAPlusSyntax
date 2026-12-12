# Document corpus probe

Run the probe from the repository root.

```sh
swift run --package-path Tools/ExamplesCorpus DocumentCorpus --self-check
swift run --package-path Tools/ExamplesCorpus DocumentCorpus .build/reference/Examples \
  > .build/document.jsonl
```

The probe calls `Parser.parseDocument(source:)` on every `.tla` file in the pinned Examples checkout. Output is deterministic JSONL with one `documentFile` row per relative path and a final `documentSummary` row. Each file row includes diagnostics, top-level module names, the ordered top-level item kinds and byte spans, and the number of exterior text chunks. Nested module names appear under their enclosing top-level item. Byte offsets are UTF-8 positions in the original file.

`typedDocuments` counts files with at least one typed top-level module, intact document layout, no diagnostics, and no recovery nodes or missing tokens. `multipleModules` and `withExtramodularText` count typed items exposed even when a file contains diagnostics. Their `typed*` counterparts count only complete document reads. Summary fidelity fields count files that pass each check. Those checks compare printed and token bytes to the input, verify absolute offsets and one direct EOF, and compare visitor order and expression enter/leave balance to source-accurate traversal. A syntax diagnostic remains coverage data. Read errors or fidelity failures make the probe exit unsuccessfully after writing the summary.

The corpus command measures only document reads. The existing Examples corpus tool continues to measure strict single-module reads, structural edits, and optional SANY validation. The self-check includes a strict compatibility assertion as well as native controls for opaque invalid bytes, sibling and nested modules, recoverable and abandoned bodies, and a document containing only exterior text.

Use `swift Tools/ExamplesCorpus/check-documents.swift check .build/document.jsonl` to verify the inventory against Examples.tsv and each protected sequence of outer module names against Documents.tsv. After reviewing gains, use `record` in place of `check`. The recorder refuses missing files, duplicate paths and regressions.

## Edits across document boundaries

Run `swift run -c release --package-path Tools/ExamplesCorpus ExamplesCorpus --document-edits --corpus .build/reference/Examples`. For paired validation add the same [SANY options](README.md) as the strict run. CI compares the result to [DocumentEdits.tsv](DocumentEdits.tsv). Each row lists the verdict for the first module, the number of verified edits and the path.

This check skips files accepted by the strict reader. It appends a typed separator to each outer module independently, starting from the original each time. It checks the exact insertion, unchanged declarations, exterior and sibling bytes, shifted positions, and the reparsed tree. A missing dependency on the original stops the SANY pair. For a multi-module file, SANY receives the original file and the edit to the first module only. The native check exercises every sibling.
