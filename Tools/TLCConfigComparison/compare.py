#!/usr/bin/env python3
"""Compare TLC's reading of .cfg files with TLCSyntax's, file by file.

Inputs are the outputs of TLCConfigProjection.java and ConfigProjection.
TLC normalizes set values (sorted, duplicates removed) when it prints them, so
both sides' set literals are canonicalized the same way before comparing.

Usage: compare.py TLC_PROJECTION OUR_PROJECTION [--strip-prefix P] [--expect B] [--write-baseline B]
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
            else:
                files[current].append(line)
    return files


def split_top(text):
    parts, depth, start, quoted = [], 0, 0, False
    for index, char in enumerate(text):
        if char == '"' and (index == 0 or text[index - 1] != "\\"):
            quoted = not quoted
        elif not quoted and char in "{(<":
            depth += 1
        elif not quoted and char in "})>":
            depth -= 1
        elif not quoted and char == "," and depth == 0:
            parts.append(text[start:index])
            start = index + 1
    parts.append(text[start:])
    return parts


def canonical(value):
    if value.startswith("{") and value.endswith("}"):
        inner = value[1:-1]
        elements = sorted({canonical(part) for part in split_top(inner)}) if inner else []
        return "{" + ",".join(elements) + "}"
    return value


def normalize(lines):
    if lines is None:
        return None
    result = []
    for line in lines:
        head, sep, value = line.rpartition(" ")
        result.append(head + sep + canonical(value))
    return sorted(result)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("tlc")
    parser.add_argument("ours")
    parser.add_argument("--strip-prefix", default="")
    parser.add_argument("--expect")
    parser.add_argument("--write-baseline")
    args = parser.parse_args()
    tlc, ours = read(args.tlc), read(args.ours)

    results = {}
    for path in sorted(set(tlc) | set(ours)):
        name = path[len(args.strip_prefix):] if path.startswith(args.strip_prefix) else path
        left, right = normalize(tlc.get(path)), normalize(ours.get(path))
        if path not in tlc or path not in ours:
            results[name] = ("missing", None, None)
        elif left == right:
            results[name] = ("same", None, None)
        elif left is None:
            results[name] = ("tlc-rejects", None, None)
        elif right is None:
            results[name] = ("ours-rejects", None, None)
        else:
            results[name] = ("different", left, right)

    if args.write_baseline:
        with open(args.write_baseline, "w", encoding="utf-8") as handle:
            for name, (result, _, _) in results.items():
                if result != "same":
                    handle.write(f"{name}\t{result}\n")

    expected = {}
    if args.expect:
        with open(args.expect, encoding="utf-8") as handle:
            for line in handle:
                if line.strip() and not line.startswith("#"):
                    name, result = line.rstrip("\n").split("\t")
                    expected[name] = result

    counts, failures = {}, 0
    for name, (result, left, right) in results.items():
        counts[result] = counts.get(result, 0) + 1
        want = expected.get(name, "same")
        if result != want:
            failures += 1
            print(f"DIFFERS: {name}: expected {want}, got {result}")
            if left is not None:
                for line in sorted(set(left) ^ set(right)):
                    print(f"    {'tlc ' if line in left else 'ours'} {line}")
    print(f"files: {len(results)}  " + "  ".join(f"{k}: {v}" for k, v in sorted(counts.items())))
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
