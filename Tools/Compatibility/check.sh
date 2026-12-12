#!/bin/bash
# macOS development check using the compiler's host SwiftSyntax libraries.
set -eu
cd "$(dirname "$0")/../.."
host="$(dirname "$(xcrun --find swiftc)")/../lib/swift/host"
swift build -c release --target TLAPlusParser
bin="$(swift build -c release --show-bin-path)"
swiftc -I "$host" -L "$host" -Xlinker -rpath -Xlinker "$host" \
  -I "$bin/Modules" "$bin"/TLAPlus{Parser,Syntax}.build/*.swift.o \
  Tools/Compatibility/SiblingImports.swift -o "$bin/SiblingImports"
"$bin/SiblingImports"
