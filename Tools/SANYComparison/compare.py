#!/usr/bin/env python3
"""Compare SANY's syntax tree with TLAPlusSyntax's tree, file by file.

Both inputs are the outputs of SANYSpans.java and SyntaxSpans. The trees use
different node kinds, so the check is on bracketing only: two spans cross when
they overlap and neither contains the other. A different precedence, junction
or scope decision always produces a crossing; extra or missing grouping nodes
do not. The check also requires both parsers to accept or reject each file.

Usage: compare.py SANY_SPANS OUR_SPANS [--expect BASELINE] [--write-baseline BASELINE]
Exit status 1 when a file differs from the baseline (or, with no baseline, at all).
"""
import argparse
import sys


def read(path):
    files, current = {}, None
    with open(path, encoding="utf-8") as handle:
        for line in handle:
            line = line.rstrip("\n")
            if line.startswith("FILE "):
                current = line[5:]
                files[current] = []
            elif line == "REJECT":
                files[current] = None
            elif line.startswith("N "):
                _, kind, bl, bc, el, ec = line.split(" ")
                files[current].append(((int(bl), int(bc)), (int(el), int(ec)), kind))
    return files


def crossings(sany, ours):
    """Pairs (SANY span, our span) that cross. Uses one sweep over both trees."""
    spans = [(s, e, k, "sany") for s, e, k in sany] + [(s, e, k, "ours") for s, e, k in ours]
    spans.sort(key=lambda span: (span[0], (-span[1][0], -span[1][1])))
    stack, found = [], []
    for span in spans:
        while stack and stack[-1][1] < span[0]:
            stack.pop()
        # Every open span ends at or after this start. One that ends before this
        # span's end crosses it; report the innermost pair from different trees.
        for open_span in reversed(stack):
            if open_span[1] >= span[1]:
                break
            if open_span[3] != span[3]:
                found.append((open_span, span))
                break
        stack.append(span)
    return found


def describe(span):
    (bl, bc), (el, ec), kind, tree = span
    return f"{tree} {kind} {bl}:{bc}-{el}:{ec}"


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("sany")
    parser.add_argument("ours")
    parser.add_argument("--expect", help="baseline of known differences, one 'path<TAB>result' per line")
    parser.add_argument("--write-baseline")
    parser.add_argument("--strip-prefix", default="")
    args = parser.parse_args()

    sany, ours = read(args.sany), read(args.ours)
    results = {}
    for path in sorted(set(sany) | set(ours)):
        name = path[len(args.strip_prefix):] if path.startswith(args.strip_prefix) else path
        left, right = sany.get(path, "missing"), ours.get(path, "missing")
        if left == "missing" or right == "missing":
            results[name] = ("missing", [])
        elif left is None and right is None:
            results[name] = ("same", [])
        elif left is None:
            results[name] = ("sany-rejects", [])
        elif right is None:
            results[name] = ("ours-rejects", [])
        else:
            found = crossings(left, right)
            results[name] = (f"crossings={len(found)}" if found else "same", found)

    if args.write_baseline:
        with open(args.write_baseline, "w", encoding="utf-8") as handle:
            for name, (result, _) in results.items():
                if result != "same":
                    handle.write(f"{name}\t{result}\n")

    expected = {}
    if args.expect:
        with open(args.expect, encoding="utf-8") as handle:
            for line in handle:
                if line.strip() and not line.startswith("#"):
                    name, result = line.rstrip("\n").split("\t")
                    expected[name] = result

    counts, regressions, fixed = {}, [], []
    for name, (result, found) in results.items():
        bucket = result.split("=")[0]
        counts[bucket] = counts.get(bucket, 0) + 1
        want = expected.get(name, "same")
        if result != want:
            (fixed if result == "same" else regressions).append((name, want, result, found))

    print(f"files: {len(results)}  " + "  ".join(f"{k}: {v}" for k, v in sorted(counts.items())))
    for name, want, result, found in fixed:
        print(f"now matches SANY (remove from baseline): {name} (was {want})")
    for name, want, result, found in regressions:
        print(f"DIFFERS: {name}: expected {want}, got {result}")
        for a, b in found[:5]:
            print(f"    {describe(a)}  crosses  {describe(b)}")
    return 1 if regressions or fixed else 0


if __name__ == "__main__":
    sys.exit(main())
