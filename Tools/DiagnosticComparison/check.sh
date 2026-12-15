#!/bin/sh
# Usage: check.sh MASTER_JAR REPORT.jsonl
set -eu
here=$(cd "$(dirname "$0")" && pwd)
package="$here/../SANYComparison"
python3 -IB -m unittest discover -s "$here" -p test_compare.py
swift build -c release --package-path "$package" --product SyntaxDiagnostics >/dev/null
python3 -I "$here/compare.py" "$1" "$2" "$package/.build/release/SyntaxDiagnostics"
