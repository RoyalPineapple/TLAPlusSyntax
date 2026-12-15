#!/usr/bin/env bash
# Run from the repository root with the pinned Examples, JAR and library inputs.
set -euo pipefail

if [[ $# != 6 && $# != 7 ]]; then
  echo "usage: $0 Examples tla2tools.jar java CommunityModules/modules community tlaps [prebuilt-PlusCalSequenceControl]" >&2
  exit 2
fi
corpus=$1
jar=$2
java=$3
extra=$4
community=$5
tlaps=$6
edits=$(mktemp -d)
trap 'rm -rf "$edits"' EXIT

if [[ $# == 7 ]]; then
  control=$7
else
  swift build --package-path Tools/ExamplesCorpus -c release --product PlusCalSequenceControl
  bin=$(swift build --package-path Tools/ExamplesCorpus -c release --show-bin-path)
  control="$bin/PlusCalSequenceControl"
fi
if [[ ! -f "$control" || ! -x "$control" ]]; then
  echo "Missing PlusCalSequenceControl executable: $control" >&2
  exit 1
fi
# KeyValueStore/KVsnap is left out: SANY master rejects its `SUBSET Key \ { {} }`
# (see Tools/PlusCalComparison/Examples.baseline).
for path in LearnProofs/AddTwo LearnProofs/FindHighest byzpaxos/Consensus \
    TeachingConcurrency/Simple TeachingConcurrency/SimpleRegular \
    LoopInvariance/SumSequence locks_auxiliary_vars/Lock locks_auxiliary_vars/Peterson \
    MisraReachability/Reachable barriers/Barriers LoopInvariance/Quicksort LoopInvariance/BinarySearch \
    byzpaxos/BPConProof byzpaxos/PConProof byzpaxos/VoteProof \
    MisraReachability/ParReach echo/Echo ewd687a/EWD687aPlusCal ewd998/EWD998PCal \
    SlushProtocol/Slush DiningPhilosophers/DiningPhilosophers MultiPaxos-SMR/MultiPaxos \
    N-Queens/QueensPluscal LeastCircularSubstring/LeastCircularSubstring \
    TLC/TLCMC dag-consensus/Sailfish transaction_commit/2PCwithBTM \
    chang_roberts/ChangRoberts Bakery-Boulangerie/Bakery Bakery-Boulangerie/Boulanger \
    dijkstra-mutex/DijkstraMutex; do
  "$control" "$corpus/specifications/$path.tla" "$edits/$(basename "$path").tla"
done

snapshots="$corpus/specifications/dijkstra-mutex/DijkstraMutex.toolbox"
"$control" "$snapshots/LSpec-model/DijkstraMutex.tla" "$edits/DijkstraMutex-LSpec.tla"
"$control" "$snapshots/Safety-4-processors/DijkstraMutex.tla" "$edits/DijkstraMutex-Safety.tla"

"$control" "$corpus/specifications/N-Queens/QueensPluscal.toolbox/FourQueens/QueensPluscal.tla" "$edits/QueensPluscal-FourQueens.tla"

args=(--jar "$jar" --java "$java" --corpus "$corpus" --tlaps-library "$tlaps")
controls=Tools/Conformance/PlusCal
python3 "$controls/Macros/check.py" "${args[@]}" --community-modules "$community" --edited "$edits/Consensus.tla" --edited-learn-proofs "$edits"
python3 "$controls/Processes/check.py" "${args[@]}" --edited-directory "$edits"
python3 "$controls/FairLoops/check.py" "${args[@]}" --edited-directory "$edits" --community-modules "$community" --extra-library "$extra"
python3 "$controls/Conditionals/check.py" "${args[@]}" --edited-directory "$edits" --community-modules "$community" --extra-library "$extra"
python3 "$controls/Choices/check.py" "${args[@]}" --edited-directory "$edits" --community-modules "$community" --extra-library "$extra"
python3 "$controls/FairProcesses/check.py" "${args[@]}" --edited-directory "$edits" --community-modules "$community" --extra-library "$extra"
python3 "$controls/PreviousValue/check.py" "${args[@]}" --edited-directory "$edits" --community-modules "$community" --extra-library "$extra"
python3 "$controls/ControlTransfer/check.py" "${args[@]}" --edited-directory "$edits" --community-modules "$community" --extra-library "$extra"
python3 "$controls/StatementBodies/check.py" "${args[@]}" --edited-directory "$edits" --community-modules "$community" --extra-library "$extra"
python3 "$controls/PStyle/check.py" "${args[@]}" --edited-directory "$edits" --community-modules "$community" --extra-library "$extra"
python3 "$controls/PProcesses/check.py" "${args[@]}" --edited-directory "$edits" --community-modules "$community" --extra-library "$extra"
