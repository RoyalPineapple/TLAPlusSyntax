#!/bin/sh
# Compare which PlusCal algorithms TLAPlusParser and its diagnostics accept
# with which ones the reference translator (pcal.trans) accepts, on the probes,
# the inputs of the retired 0.1 tests, the algorithms of TLC's model tests
# (test-model/pcal) and, when given, the algorithms in a checkout of
# tlaplus/Examples.
# Usage: Tools/PlusCalComparison/check.sh TLA2TOOLS_JAR [EXAMPLES_DIR]
# Each file is translated in its own scratch copy, so pcal.trans never
# rewrites the checked-in file. Differences must be listed in
# Probes.baseline, LegacyTests.baseline, PCalTests.baseline or
# Examples.baseline as `name<TAB>pcal-rejects` or
# `name<TAB>ours-rejects`. With BASELINE_SET set (v1.7.4 in the drift job),
# entries in `name.$BASELINE_SET.baseline` override those of `name.baseline`.
set -eu
# pcal.trans runs inside scratch folders, so the jar path must be absolute.
jar=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
examples=${2:-}
here=Tools/PlusCalComparison
cd "$(dirname "$0")/../.."
swift build -c release --package-path "$here" >/dev/null
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
status=0
compare() {
  name=$1; prefix=$2; shift 2
  "$here/.build/release/PlusCalAcceptance" "$@" > "$work/$name.ours"
  : > "$work/$name.pcal"
  n=0
  for file in "$@"; do
    n=$((n + 1))
    mkdir "$work/$name.$n.d"
    base=$(basename "$file")
    cp "$file" "$work/$name.$n.d/$base"
    if (cd "$work/$name.$n.d" && java -cp "$jar" pcal.trans -nocfg "$base" >/dev/null 2>&1); then
      printf '%s\tACCEPT\n' "$file" >> "$work/$name.pcal"
    else
      printf '%s\tREJECT\n' "$file" >> "$work/$name.pcal"
    fi
  done
  echo "== $name"
  extra=""
  if [ -n "${BASELINE_SET:-}" ] && [ -f "$here/$name.$BASELINE_SET.baseline" ]; then
    extra="$here/$name.$BASELINE_SET.baseline"
  fi
  python3 -I - "$work/$name.pcal" "$work/$name.ours" "$here/$name.baseline" "$prefix" $extra <<'PY' || status=1
import sys
def table(path, prefix=""):
    rows = {}
    with open(path, encoding="utf-8") as handle:
        for line in handle:
            line = line.rstrip("\n")
            if not line or line.startswith("#"):
                continue
            name, value = line.split("\t")
            rows[name[len(prefix):] if prefix and name.startswith(prefix) else name] = value
    return rows
prefix = sys.argv[4]
pcal, ours, expected = table(sys.argv[1], prefix), table(sys.argv[2], prefix), table(sys.argv[3])
if len(sys.argv) > 5:
    expected.update(table(sys.argv[5]))
failed = False
for name in sorted(pcal):
    got = {("ACCEPT", "ACCEPT"): "same", ("REJECT", "REJECT"): "same",
           ("REJECT", "ACCEPT"): "pcal-rejects", ("ACCEPT", "REJECT"): "ours-rejects"}.get((pcal[name], ours.get(name)), "missing")
    want = expected.get(name, "same")
    if got != want:
        failed = True
        print(f"DIFFERS: {name}: expected {want}, got {got}")
for name in sorted(set(expected) - set(pcal)):
    failed = True
    print(f"STALE BASELINE: {name}")
print(f"files: {len(pcal)}")
sys.exit(1 if failed else 0)
PY
}
compare Probes "$here/Probes/" "$here"/Probes/*.tla
compare LegacyTests "$here/LegacyTests/" "$here"/LegacyTests/*.tla
compare PCalTests "$here/PCalTests/" "$here"/PCalTests/*.tla
if [ -n "$examples" ]; then
  root=$(cd "$examples" && pwd)
  set --
  while IFS= read -r path; do
    if grep -q -e '--algorithm' -e '--fair' "$root/$path"; then set -- "$@" "$root/$path"; fi
  done <<LIST
$(git -C "$root" ls-files -- '*.tla')
LIST
  compare Examples "$root/" "$@"
fi
exit $status
