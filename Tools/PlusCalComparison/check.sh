#!/bin/sh
# Compare which PlusCal algorithms PlusCalParser accepts with which ones the
# reference translator (pcal.trans) accepts.
# Usage: Tools/PlusCalComparison/check.sh TLA2TOOLS_JAR
# Each probe is translated in its own scratch copy, so pcal.trans never
# rewrites the checked-in file. Differences must be listed in
# Probes.baseline as `name<TAB>pcal-rejects` or `name<TAB>ours-rejects`.
set -eu
jar=$1
here=Tools/PlusCalComparison
cd "$(dirname "$0")/../.."
swift build -c release --package-path "$here" >/dev/null
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
"$here/.build/release/PlusCalAcceptance" "$here"/Probes/*.tla > "$work/ours"
: > "$work/pcal"
for probe in "$here"/Probes/*.tla; do
  name=$(basename "$probe")
  mkdir "$work/$name.d"
  cp "$probe" "$work/$name.d/$name"
  if java -cp "$jar" pcal.trans -nocfg "$work/$name.d/$name" >/dev/null 2>&1; then
    printf '%s\tACCEPT\n' "$name" >> "$work/pcal"
  else
    printf '%s\tREJECT\n' "$name" >> "$work/pcal"
  fi
done
python3 -I - "$work/pcal" "$work/ours" "$here/Probes.baseline" <<'PY'
import os, sys
def table(path, strip=False):
    rows = {}
    with open(path, encoding="utf-8") as handle:
        for line in handle:
            line = line.rstrip("\n")
            if not line or line.startswith("#"):
                continue
            name, value = line.split("\t")
            rows[os.path.basename(name) if strip else name] = value
    return rows
pcal, ours, expected = table(sys.argv[1]), table(sys.argv[2], True), table(sys.argv[3])
failed = False
for name in sorted(pcal):
    got = {("ACCEPT", "ACCEPT"): "same", ("REJECT", "REJECT"): "same",
           ("REJECT", "ACCEPT"): "pcal-rejects", ("ACCEPT", "REJECT"): "ours-rejects"}[(pcal[name], ours.get(name, "MISSING"))] if name in ours else "missing"
    want = expected.get(name, "same")
    if got != want:
        failed = True
        print(f"DIFFERS: {name}: expected {want}, got {got}")
print(f"files: {len(pcal)}")
sys.exit(1 if failed else 0)
PY
