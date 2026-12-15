#!/bin/bash
# Called by Tools/Compatibility/check.sh with the same modules and objects.
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Compile the published examples together so the regression cases below use
# the guide's actual RaiseBound implementation.
awk '
  /^## Guide$/ { guide = 1; next }
  guide && /^## / { exit }
  guide && /^```swift$/ { snippet = 1; next }
  /^```$/ { snippet = 0 }
  snippet { print }
' README.md > "$work/main.swift"
cat Tools/GuideClient/RewriteChecks.swift >> "$work/main.swift"
swiftc -swift-version 6 -warnings-as-errors -I "$1" -Xcc -I -Xcc Sources/_TLAPlusSyntaxCShims/include \
  "${@:2}" "$work/main.swift" -o "$work/guide"
"$work/guide"
