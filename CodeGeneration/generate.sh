#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
dest=Sources/TLAPlusSyntax/generated/SyntaxNodes.swift
mkdir -p .build
draft=$(mktemp .build/generate.XXXXXX)
trap 'rm -f "$draft" "$draft.formatted"' EXIT
swift CodeGeneration/Sources/generate-tlaplus-syntax/main.swift > "$draft"
swift format --configuration .swift-format - < "$draft" > "$draft.formatted"
case "${1:-}" in
  --check) diff -u "$dest" "$draft.formatted" ;;
  "") cp "$draft.formatted" "$dest" ;;
  *) echo "usage: $0 [--check]" >&2; exit 2 ;;
esac
