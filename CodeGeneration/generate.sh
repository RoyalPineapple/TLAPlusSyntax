#!/bin/sh
# Regenerate the `generated` folders under Sources, or with --check, generate
# into a scratch folder and fail if any generated file differs. The check
# plays the role of swift-syntax's `swift-syntax-dev-utils verify-source-code`.
set -eu
cd "$(dirname "$0")/.."
mode="${1:-}"
case "$mode" in
  "") exec swift run --package-path CodeGeneration generate-tlaplus-syntax ;;
  --check) ;;
  *) echo "usage: $0 [--check]" >&2; exit 2 ;;
esac
mkdir -p .build
scratch=$(mktemp -d .build/generate.XXXXXX)
trap 'rm -rf "$scratch"' EXIT
swift run --package-path CodeGeneration generate-tlaplus-syntax "$scratch"
status=0
for module in "$scratch"/*; do
  name=$(basename "$module")
  diff -ru "Sources/$name/generated" "$module/generated" || status=1
done
exit "$status"
