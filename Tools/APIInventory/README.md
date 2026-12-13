# Public API inventory

Run the development tool from the candidate checkout with Swift 6 and
Python 3. Capture the output outside the checkout with the other release
evidence.

```sh
python3 Tools/APIInventory/inventory.py > /tmp/tlaplus-api-inventory.jsonl
```

Use `--package-path` to capture a separate candidate tree. SwiftPM builds
the package in Release once per invocation in an isolated temporary
directory. The tool uses [SwiftPM's symbol graph command](https://github.com/swiftlang/swift-package-manager/blob/swift-6.0.3-RELEASE/Sources/Commands/PackageCommands/DumpCommands.swift)
at public access. It requires a primary graph for every library product's
target and includes the graphs for extensions to types in other modules.
Build and extraction logs go to stderr. Raw symbol graph files and the
temporary build are removed after the run.

The first JSON line records the library products and their target modules,
the Swift version, Git HEAD when available, and a SHA-256 fingerprint of
the manifest, any alternate Swift manifests and lockfile, and the files
under `Sources/`. Capture a clean checkout when comparing release
candidates. Every following module section records the compiler's target
platform, graph and entry counts, then declaration and relationship rows.
The rows retain precise identifiers, signatures, availability, generic
constraints, conformances and other relationships that Swift emits. They
omit documentation, source locations and non-public declarations. Review
captures from the same Swift toolchain and platform.

Review the inventory alongside the test and interoperability evidence
for the same release candidate.
