#!/bin/bash
# macOS development check using the compiler's host SwiftSyntax libraries.
set -eu
cd "$(dirname "$0")/../.."
host="$(dirname "$(xcrun --find swiftc)")/../lib/swift/host"
swift build -c release --target TLAPlusParser
bin="$(swift build -c release --show-bin-path)"
# Swift Build emits a module directory and a single object per target.
# SwiftPM's native layout puts per-file objects beside a Modules directory.
if [[ -f "$bin/TLAPlusParser.o" && -f "$bin/TLAPlusSyntax.o" ]]; then
  modules=$bin
  objects=("$bin/TLAPlusParser.o" "$bin/TLAPlusSyntax.o")
else
  modules="$bin/Modules"
  objects=("$bin"/TLAPlus{Parser,Syntax}.build/*.swift.o)
fi
swiftc -I "$host" -L "$host" -Xlinker -rpath -Xlinker "$host" \
  -I "$modules" "${objects[@]}" \
  Tools/Compatibility/SiblingImports.swift -o "$bin/SiblingImports"
"$bin/SiblingImports"
