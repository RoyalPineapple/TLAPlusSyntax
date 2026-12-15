#!/bin/bash
# Development check using the compiler's host SwiftSyntax libraries.
set -euo pipefail
cd "$(dirname "$0")/../.."
host="$(swiftc -print-target-info | python3 -c 'import json, sys; print(json.load(sys.stdin)["paths"]["runtimeResourcePath"] + "/host")')"
# After Release tests, reuse their built products. A standalone invocation
# builds the library products before compiling the external client.
case "$#" in
  0)
    swift build -c release
    bin="$(swift build -c release --show-bin-path)"
    ;;
  2)
    [[ "$1" == "--built-products" && -d "$2" ]] || { echo "Expected --built-products DIRECTORY" >&2; exit 2; }
    bin="$2"
    ;;
  *) echo "Usage: $0 [--built-products DIRECTORY]" >&2; exit 2 ;;
esac
# Swift Build emits a module directory and a single object per target.
# SwiftPM's native layout puts per-file objects beside a Modules directory.
targets=(TLAPlusSyntax TLAPlusDiagnostics TLAPlusParser TLAPlusParserDiagnostics TLAPlusBasicFormat TLAPlusSyntaxBuilder TLAPlusIDEUtils)
objects=()
if [[ -f "$bin/TLAPlusParser.o" ]]; then
  modules=$bin
  for target in "${targets[@]}"; do
    objects+=("$bin/$target.o")
  done
else
  modules="$bin/Modules"
  for target in "${targets[@]}"; do
    objects+=("$bin/$target.build/"*.swift.o)
  done
fi
# The C shims are a Clang module: its module map comes from the sources, its
# object from the build.
shims=Sources/_TLAPlusSyntaxCShims
if [[ -f "$bin/_TLAPlusSyntaxCShims.o" ]]; then
  objects+=("$bin/_TLAPlusSyntaxCShims.o")
else
  objects+=("$bin/_TLAPlusSyntaxCShims.build/"*.c.o)
fi
swiftc -swift-version 6 -I "$host" -L "$host" -Xlinker -rpath -Xlinker "$host" \
  -I "$modules" -Xcc -I -Xcc "$shims/include" "${objects[@]}" \
  Tools/Compatibility/SiblingImports.swift -o "$bin/SiblingImports"
"$bin/SiblingImports"
Tools/GuideClient/check.sh "$modules" "${objects[@]}"
