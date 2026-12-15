#!/bin/sh
# Compare TLCSyntax's reading of .cfg files with TLC's own ModelConfig on the
# probes, the configuration files of TLC's own tests (TLCTests) and, when
# given, a checkout of tlaplus/Examples.
# Usage: Tools/TLCConfigComparison/check.sh TLA2TOOLS_JAR [EXAMPLES_DIR]
# The baselines were recorded with tla2tools master 5e4bb0c (snapshot 1.8.0-20261215.021118-145); v1.7.4
# predates ALIAS and POSTCONDITION, so it is not used here.
set -eu
jar=$1
examples=${2:-}
here=Tools/TLCConfigComparison
cd "$(dirname "$0")/../.."
swift build -c release --package-path "$here" >/dev/null
projection="$here/.build/release/ConfigProjection"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
status=0
compare() {
  name=$1; prefix=$2; shift 2
  java -cp "$jar" "$here/TLCConfigProjection.java" "$@" > "$work/$name.tlc"
  "$projection" "$@" > "$work/$name.ours"
  echo "== $name"
  python3 -I "$here/compare.py" "$work/$name.tlc" "$work/$name.ours" \
    --strip-prefix "$prefix" --expect "$here/$name.master.baseline" || status=1
}
compare Probes "$here/Probes/" "$here"/Probes/*.cfg
compare LegacyTests "$here/LegacyTests/" "$here"/LegacyTests/*.cfg
compare TLCTests "$here/TLCTests/" $(find "$here/TLCTests" -name '*.cfg' | sort)
if [ -n "$examples" ]; then
  root=$(cd "$examples" && pwd)
  set --
  while IFS= read -r path; do set -- "$@" "$root/$path"; done <<LIST
$(git -C "$root" ls-files -- '*.cfg')
LIST
  compare Examples "$root/" "$@"
fi
exit $status
