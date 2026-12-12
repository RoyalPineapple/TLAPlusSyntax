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
for product in ExamplesCorpus DocumentCorpus PlusCalCorpus PlusCalSequenceControl; do
  if [[ ! -f "$bin/$product" || ! -x "$bin/$product" ]]; then
    echo "Missing Release executable: $bin/$product" >&2
    exit 1
  fi
done

logs=$(mktemp -d)
trap 'rm -rf "$logs"' EXIT

# Independent validations share read-only inputs. Neither lane invokes SwiftPM.
(
  "$bin/ExamplesCorpus" --jobs 3 "${corpus_args[@]}" > .build/examples.jsonl
  swift "$tools/check.swift" check .build/examples.jsonl | tee -a "$logs/examples.summary"
  swift "$tools/projects.swift" "$corpus" .build/examples.jsonl | tee -a "$logs/examples.summary"
) > "$logs/examples.log" 2>&1 &
examples_pid=$!

(
  "$bin/ExamplesCorpus" --document-edits "${corpus_args[@]}" > .build/document-edits.tsv
  diff -u "$tools/DocumentEdits.tsv" .build/document-edits.tsv

  "$bin/DocumentCorpus" --self-check
  "$bin/DocumentCorpus" "$corpus" > .build/documents.jsonl
  swift "$tools/check-documents.swift" check .build/documents.jsonl | tee -a "$logs/documents.summary"

  "$bin/PlusCalCorpus" "$corpus" "$tools/Examples.tsv" "$tools/CompleteAlgorithms.txt" > .build/pluscal.jsonl
  tail -1 .build/pluscal.jsonl
  swift Tools/Conformance/PlusCal/check-examples.swift "$jar" --java "$java" --corpus "$corpus"
  "$tools/check-pluscal-edits.sh" "$corpus" "$jar" "$java" "$extra" "$community" "$tlaps" "$bin/PlusCalSequenceControl"
) > "$logs/documents-and-pluscal.log" 2>&1 &
documents_pid=$!

examples_status=0
documents_status=0
wait "$examples_pid" || examples_status=$?
wait "$documents_pid" || documents_status=$?

printf '\nStrict corpus structural edits (exit %s)\n' "$examples_status"
cat "$logs/examples.log"
printf '\nDocument boundaries and PlusCal controls (exit %s)\n' "$documents_status"
cat "$logs/documents-and-pluscal.log"

if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
  for summary in "$logs/examples.summary" "$logs/documents.summary"; do
    if [[ -f "$summary" ]]; then
      cat "$summary" >> "$GITHUB_STEP_SUMMARY"
    fi
  done
fi

if (( examples_status != 0 || documents_status != 0 )); then
  exit 1
fi
