#!/bin/sh
# Compare TLAPlusSyntax's trees with SANY's on the probes, the SANY grammar
# controls, the modules of the retired 0.1 tests, the TLA+ RFC syntax corpus,
# SANY's own syntax corpus and, when given, a checkout of tlaplus/Examples.
# Usage: Tools/SANYComparison/check.sh TLA2TOOLS_JAR BASELINE_SET [EXAMPLES_DIR]
# BASELINE_SET names the reference release the baselines were recorded with:
# master for the pinned tla2tools master snapshot (the reference), or v1.7.4.
set -eu
jar=$1
set_name=$2
examples=${3:-}
here=Tools/SANYComparison
cd "$(dirname "$0")/../.."
swift build -c release --package-path "$here" >/dev/null
spans="$here/.build/release/SyntaxSpans"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
status=0
compare() {
  name=$1; prefix=$2; shift 2
  java -cp "$jar" "$here/SANYSpans.java" "$@" > "$work/$name.sany"
  "$spans" "$@" > "$work/$name.ours"
  echo "== $name"
  python3 -I "$here/compare.py" "$work/$name.sany" "$work/$name.ours" \
    --strip-prefix "$prefix" --expect "$here/$name.$set_name.baseline" || status=1
}
compare Probes "$here/Probes/" "$here"/Probes/*.tla
compare Models Tools/SANYComparison/Models/ Tools/SANYComparison/Models/*.tla
compare LegacyTests "$here/LegacyTests/" "$here"/LegacyTests/*/*.tla
compare RFCCorpus "$here/RFCCorpus/" "$here"/RFCCorpus/*/*.tla
python3 -I "$here/extract-corpus.py" Tests/TLAPlusParserTest/Inputs/tla2sany-corpus "$work/corpus"
compare SyntaxCorpus "$work/corpus/" "$work"/corpus/*/Test.tla
if [ -n "$examples" ]; then
  root=$(cd "$examples" && pwd)
  set --
  while IFS= read -r path; do set -- "$@" "$root/$path"; done <<LIST
$(git -C "$root" ls-files -- '*.tla')
LIST
  compare Examples "$root/" "$@"
fi
exit $status
