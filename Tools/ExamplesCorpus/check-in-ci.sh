#!/usr/bin/env bash
# Run from the repository root with the pinned Examples, JAR and library inputs.
set -euo pipefail

if [[ $# != 6 ]]; then
  echo "usage: $0 Examples /absolute/tla2tools.jar /absolute/java CommunityModules/modules /absolute/community /absolute/tlaps" >&2
  exit 2
fi

corpus=$1
jar=$2
java=$3
extra=$4
community=$5
tlaps=$6
tools=Tools/ExamplesCorpus
corpus_args=(--corpus "$corpus" --sany --community-modules "$community" --tlaps-library "$tlaps" --java "$java" --jar "$jar")

mkdir -p .build
swift build --package-path "$tools" -c release --jobs 2
bin=$(swift build --package-path "$tools" -c release --show-bin-path)
for product in ExamplesCorpus; do
  if [[ ! -f "$bin/$product" || ! -x "$bin/$product" ]]; then
    echo "Missing Release executable: $bin/$product" >&2
    exit 1
  fi
done

logs=$(mktemp -d)
trap 'rm -rf "$logs"' EXIT

examples_status=0
# `||` turns off `set -e` inside the group, so each step is chained with `&&`.
{
  "$bin/ExamplesCorpus" --jobs 3 "${corpus_args[@]}" > .build/examples.jsonl &&
    swift "$tools/check.swift" check .build/examples.jsonl | tee -a "$logs/examples.summary" &&
    swift "$tools/projects.swift" "$corpus" .build/examples.jsonl | tee -a "$logs/examples.summary"
} > "$logs/examples.log" 2>&1 || examples_status=$?

printf '\nStrict corpus structural edits (exit %s)\n' "$examples_status"
cat "$logs/examples.log"

if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
  for summary in "$logs/examples.summary"; do
    if [[ -f "$summary" ]]; then
      cat "$summary" >> "$GITHUB_STEP_SUMMARY"
    fi
  done
fi

if (( examples_status != 0 )); then
  exit 1
fi
