#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build
draft=$(mktemp .build/generate.XXXXXX)
trap 'rm -f "$draft" "$draft.formatted"' EXIT
generate() {
  schema=$1
  dest=$2
  swift "CodeGeneration/Sources/$schema/main.swift" > "$draft"
  swift format --configuration .swift-format - < "$draft" > "$draft.formatted"
  case "$mode" in
    --check) diff -u "$dest" "$draft.formatted" ;;
    "") mkdir -p "$(dirname "$dest")"; cp "$draft.formatted" "$dest" ;;
    *) echo "usage: $0 [--check]" >&2; exit 2 ;;
  esac
}
mode="${1:-}"
generate generate-tlaplus-syntax Sources/TLAPlusSyntax/generated/SyntaxNodes.swift
generate generate-pluscal-syntax Sources/PlusCalSyntax/generated/StatementNodes.swift
generate generate-tlc-syntax Sources/TLCSyntax/generated/DirectiveNodes.swift
