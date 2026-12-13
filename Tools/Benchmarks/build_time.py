#!/usr/bin/env python3
"""Compare clean Release build times for two trusted commits on this machine.

Write JSON evidence to stdout. Exit 0 within budget, 1 for a regression,
or 2 if a revision cannot be measured.
"""

import argparse
import json
from pathlib import Path
import platform
from statistics import median
import subprocess
import sys
from tempfile import TemporaryDirectory
from time import perf_counter_ns


ROOT = Path(__file__).resolve().parents[2]
BUILD = ["swift", "build", "-c", "release", "-j", "4"]
BUDGET_PERCENT = 20


def resolve(ref):
    return subprocess.check_output(
        ["git", "rev-parse", "--verify", "--end-of-options", ref + "^{commit}"],
        cwd=ROOT, text=True,
    ).strip()


def clean_build(revision):
    # Keep extraction and cleanup outside the timed interval. Each sample
    # gets its own package directory and SwiftPM build products.
    with TemporaryDirectory() as temporary:
        package = Path(temporary) / "TLAPlusSyntax"
        package.mkdir()
        archive = subprocess.check_output(["git", "archive", "--format=tar", revision], cwd=ROOT)
        subprocess.run(["tar", "-xf", "-"], cwd=package, input=archive, check=True)
        start = perf_counter_ns()
        subprocess.run(BUILD, cwd=package, stdout=sys.stderr, check=True)
        return perf_counter_ns() - start


def compare(baseline, candidate, runs):
    revisions = {"baseline": resolve(baseline), "candidate": resolve(candidate)}
    host = platform.uname()
    swift = subprocess.check_output(["swift", "--version"], text=True).strip()
    samples = {key: [] for key in revisions}
    for pair in range(runs):
        for key in (revisions if pair % 2 == 0 else reversed(revisions)):
            print(f"{key} {revisions[key]} build {pair + 1}/{runs}", file=sys.stderr, flush=True)
            samples[key].append(clean_build(revisions[key]))

    times = {key: median(values) for key, values in samples.items()}
    regression = times["candidate"] * 100 > times["baseline"] * (100 + BUDGET_PERCENT)
    return {
        "platform": {"host": host.node, "system": host.system, "release": host.release,
                     "architecture": host.machine, "swift": swift},
        "command": BUILD,
        "revisions": revisions,
        "samples_ns": samples,
        "median_ns": times,
        "budget_percent": BUDGET_PERCENT,
        "regression": regression,
    }


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--baseline", default="0.1.0")
    parser.add_argument("--candidate", default="HEAD")
    parser.add_argument("--runs", type=int, default=3, help="builds per revision (default and minimum 3)")
    args = parser.parse_args(argv)
    if args.runs < 3:
        parser.error("--runs must be at least 3")
    try:
        result = compare(args.baseline, args.candidate, args.runs)
    except (OSError, subprocess.SubprocessError) as error:
        print(f"Build timing failed: {error}", file=sys.stderr)
        return 2
    print(json.dumps(result, indent=2))
    return int(result["regression"])


if __name__ == "__main__":
    raise SystemExit(main())
