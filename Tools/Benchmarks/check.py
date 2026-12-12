#!/usr/bin/env python3
"""Capture and compare Release benchmark evidence from the same machine.

Each timing is the median of per-process sample medians. Peak RSS is the
median of per-process peaks in bytes. At least three processes per executable
are required. The allowed increases are 20% for each timing (at least 1 µs
of slack for short phases) and 15% for each executable's peak RSS. Faster
or smaller results pass. The checker uses no absolute runtime targets.

Exit codes: 0 passes, 1 indicates regressions, 2 indicates invalid evidence.
"""

import argparse
import csv
from dataclasses import dataclass
import json
from pathlib import Path
import platform
import resource
from statistics import median
import subprocess
import sys


MIN_RUNS = 3
MIN_SYNTAX_SAMPLES = 3
TIME_TOLERANCE = 0.20
SHORT_PHASE_SLACK_NS = 1000
RSS_TOLERANCE = 0.15
PLATFORM_FIELDS = ("host", "system", "release", "architecture", "swift", "configuration")


class EvidenceError(ValueError):
    """Evidence is incomplete, inconsistent or incompatible."""


@dataclass(frozen=True)
class Suite:
    name: str
    header: tuple
    key_fields: tuple
    workloads: tuple
    timings: tuple
    counters: tuple


SUITES = (
    Suite(
        "SyntaxBenchmarks",
        ("workload", "size", "sample", "construction_ns", "traversal_ns", "parent_20_ns",
         "edit_ns", "printing_ns", "release_ns", "expressions", "tokens", "output_bytes"),
        ("workload", "size"),
        tuple((name, size) for name in ("nestedGroups", "wideDeclarations") for size in ("1000", "10000")),
        ("construction_ns", "traversal_ns", "parent_20_ns", "edit_ns", "printing_ns", "release_ns"),
        ("expressions", "tokens", "output_bytes"),
    ),
    Suite(
        "DocumentBenchmarks",
        ("modules", "definitions", "reused", "sample", "full_ns", "incremental_ns"),
        ("modules",),
        (("1",), ("10",), ("100",)),
        ("full_ns", "incremental_ns"),
        ("definitions", "reused"),
    ),
)
RSS_HEADER = ("benchmark", "run", "peak_rss_bytes")


@dataclass
class Evidence:
    platform: dict
    revision: str
    runs: int
    syntax_samples: int
    timings: dict
    counters: dict
    peak_rss: dict


def require(condition, message):
    if not condition:
        raise EvidenceError(message)


def integer(value, path, column, minimum=1):
    try:
        number = int(value)
    except (TypeError, ValueError):
        raise EvidenceError(f"{path}: invalid integer in {column}: {value!r}") from None
    require(number >= minimum, f"{path}: {column} must be at least {minimum}, got {number}")
    return number


def rows(path, header):
    with path.open(newline="", encoding="utf-8") as file:
        reader = csv.reader(file, strict=True)
        require(tuple(next(reader, [])) == header, f"{path}: unexpected CSV header")
        for line, row in enumerate(reader, 2):
            require(len(row) == len(header), f"{path}:{line}: incorrect number of columns")
            yield dict(zip(header, row))


def run_path(directory, suite, run):
    return directory / f"{suite.name}.{run:03d}.csv"


def suite_run(path, suite, sample_count):
    samples = {key: {} for key in suite.workloads}
    counters = {}
    for row in rows(path, suite.header):
        key = tuple(row[field] for field in suite.key_fields)
        require(key in samples, f"{path}: unexpected workload {'/'.join(key)}")
        number = integer(row["sample"], path, "sample")
        require(number <= sample_count and number not in samples[key],
                f"{path}: unexpected or repeated sample {number} for {'/'.join(key)}")
        counts = tuple(integer(row[column], path, column, minimum=int(column != "reused"))
                       for column in suite.counters)
        if suite.name == "DocumentBenchmarks":
            require(counts == (10000, int(key[0]) - 1), f"{path}: wrong definitions or reuse count for {key[0]} modules")
        require(counts == counters.setdefault(key, counts), f"{path}: changing workload counts for {'/'.join(key)}")
        samples[key][number] = [integer(row[column], path, column) for column in suite.timings]

    timings = {}
    for key, group in samples.items():
        label = "/".join((suite.name, *key))
        require(len(group) == sample_count, f"{path}: incomplete samples for {label}")
        for column, values in zip(suite.timings, zip(*group.values())):
            timings[f"{label}/{column}"] = median(values)
    return timings, counters


def read_evidence(directory):
    metadata = directory / "metadata.json"
    info = json.loads(metadata.read_text(encoding="utf-8"))
    require(isinstance(info, dict) and info.get("schema") == 1, f"{metadata}: unsupported evidence schema")
    environment = info.get("platform")
    require(isinstance(environment, dict)
            and all(isinstance(environment.get(key), str) and environment[key] for key in PLATFORM_FIELDS)
            and environment["system"] in {"Darwin", "Linux"} and environment["configuration"] == "release",
            f"{metadata}: expected host, OS, architecture, toolchain and Release configuration")
    revision = info.get("revision")
    require(isinstance(revision, str) and revision.strip(), f"{metadata}: missing repository revision")
    runs = info.get("runs")
    require(type(runs) is int and runs >= MIN_RUNS, f"{metadata}: expected at least {MIN_RUNS} runs")
    syntax_samples = info.get("syntax_samples")
    require(type(syntax_samples) is int and syntax_samples >= MIN_SYNTAX_SAMPLES,
            f"{metadata}: expected at least {MIN_SYNTAX_SAMPLES} SyntaxBenchmarks samples per run")

    timings = {}
    counters = {}
    peaks = {suite.name: {} for suite in SUITES}
    for suite, sample_count in zip(SUITES, (syntax_samples, 5)):
        expected = [run_path(directory, suite, run) for run in range(1, runs + 1)]
        actual = set(directory.glob(f"{suite.name}.*.csv"))
        missing = [path.name for path in expected if path not in actual]
        extra = actual.difference(expected)
        require(not missing, f"{directory}: missing CSV run(s): {', '.join(missing)}")
        require(not extra, f"{directory}: unexpected CSV run(s): {', '.join(sorted(path.name for path in extra))}")
        for path in expected:
            run_timings, run_counters = suite_run(path, suite, sample_count)
            require(run_counters == counters.setdefault(suite.name, run_counters),
                    f"{path}: workload counts changed across runs")
            for label, value in run_timings.items():
                timings.setdefault(label, []).append(value)

    rss = directory / "rss.csv"
    for row in rows(rss, RSS_HEADER):
        name = row["benchmark"]
        require(name in peaks, f"{rss}: unexpected benchmark {name!r}")
        run = integer(row["run"], rss, "run")
        require(run <= runs and run not in peaks[name], f"{rss}: unexpected or repeated run {run} for {name}")
        peaks[name][run] = integer(row["peak_rss_bytes"], rss, "peak_rss_bytes")
    for name, samples in peaks.items():
        require(len(samples) == runs, f"{rss}: missing peak RSS run(s) for {name}")

    return Evidence(environment, revision, runs, syntax_samples,
                    {key: median(samples) for key, samples in timings.items()}, counters,
                    {name: median(samples.values()) for name, samples in peaks.items()})


def capture(args):
    require(args.runs >= MIN_RUNS, f"capture requires at least {MIN_RUNS} runs")
    require(args.syntax_samples >= MIN_SYNTAX_SAMPLES,
            f"capture requires at least {MIN_SYNTAX_SAMPLES} SyntaxBenchmarks samples per run")
    require(args.revision.strip(), "capture requires a repository revision")
    host = platform.uname()
    require(host.system in {"Darwin", "Linux"}, f"unsupported peak RSS units on {host.system}")
    swift_version = subprocess.check_output([args.swift, "--version"], text=True).strip()
    require(swift_version, "swift --version returned no version")
    syntax = args.syntax.resolve(strict=True)
    document = args.document.resolve(strict=True)
    directory = args.directory
    directory.mkdir(parents=True)
    info = {
        "schema": 1,
        "revision": args.revision,
        "platform": dict(zip(PLATFORM_FIELDS, (host.node, host.system, host.release, host.machine, swift_version, "release"))),
        "runs": args.runs,
        "syntax_samples": args.syntax_samples,
    }

    with (directory / "rss.csv").open("w", newline="", encoding="utf-8") as file:
        writer = csv.writer(file)
        writer.writerow(RSS_HEADER)
        for run in range(1, args.runs + 1):
            commands = ([str(syntax), str(args.syntax_samples)], [str(document)])
            for suite, command in zip(SUITES, commands):
                path = run_path(directory, suite, run)
                result = subprocess.run(
                    [sys.executable, str(Path(__file__).resolve()), "_measure", str(path), *command],
                    text=True, capture_output=True,
                )
                require(result.returncode == 0, f"{suite.name} run {run} failed: {result.stderr.strip()}")
                peak = integer(result.stdout.strip(), path, "peak_rss_bytes")
                writer.writerow((suite.name, run, peak))

    (directory / "metadata.json").write_text(json.dumps(info, indent=2) + "\n", encoding="utf-8")
    read_evidence(directory)
    print(f"Captured {len(SUITES) * args.runs} processes at {args.revision} in {directory}")
    return 0


def measure(path, command):
    # One benchmark child in this worker, so cumulative child rusage contains
    # no earlier benchmark's high-water RSS.
    with Path(path).open("wb") as file:
        subprocess.run(command, stdin=subprocess.DEVNULL, stdout=file, check=True)
    peak = resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss
    # macOS returns bytes. Linux returns KiB.
    print(peak if sys.platform == "darwin" else peak * 1024)
    return 0


def compare(baseline, candidate):
    before = read_evidence(baseline)
    after = read_evidence(candidate)
    for field in PLATFORM_FIELDS:
        require(before.platform[field] == after.platform[field],
                f"incompatible {field}: {before.platform[field]!r} vs {after.platform[field]!r}")
    require((before.runs, before.syntax_samples) == (after.runs, after.syntax_samples),
            "incompatible run or sample counts")
    require(before.counters == after.counters, "workload counters differ between baseline and candidate")

    print(f"Baseline {before.revision}  Candidate {after.revision}  Runs per suite {before.runs}")
    print(f"Timing allowance {TIME_TOLERANCE:.0%} (minimum {SHORT_PHASE_SLACK_NS} ns). "
          f"Peak RSS allowance {RSS_TOLERANCE:.0%}.")
    rows = []
    for label, value in before.timings.items():
        allowance = max(value * TIME_TOLERANCE, SHORT_PHASE_SLACK_NS)
        rows.append((label, value, after.timings[label], allowance, "ns"))
    for name, value in before.peak_rss.items():
        rows.append((f"{name}/peak_rss", value, after.peak_rss[name], value * RSS_TOLERANCE, "bytes"))

    failures = 0
    for label, old, new, allowed, unit in rows:
        regression = new - old > allowed
        failures += regression
        status = "REGRESSION" if regression else "ok"
        print(f"{status:10} {label:55} {old:,.1f} -> {new:,.1f} {unit} ({(new - old) / old:+.1%})")
    print(f"{failures} regression(s) across {len(rows)} metrics")
    return int(failures > 0)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    collect = commands.add_parser("capture", help="run existing Release executables and save evidence in a new directory")
    collect.add_argument("directory", type=Path)
    collect.add_argument("--syntax", type=Path, required=True, help="prebuilt SyntaxBenchmarks binary")
    collect.add_argument("--document", type=Path, required=True, help="prebuilt DocumentBenchmarks binary")
    collect.add_argument("--revision", required=True, help="revision used to build the binaries")
    collect.add_argument("--swift", default="swift", help="Swift toolchain executable used to build the binaries")
    collect.add_argument("--runs", type=int, default=5, help="processes per benchmark (default: 5, minimum: 3)")
    collect.add_argument("--syntax-samples", type=int, default=5, help="samples per syntax workload per process (default: 5)")
    inspect = commands.add_parser("compare", help="check for regressions between two matching captures")
    inspect.add_argument("baseline", type=Path)
    inspect.add_argument("candidate", type=Path)
    try:
        if argv is None and sys.argv[1:2] == ["_measure"]:
            return measure(sys.argv[2], sys.argv[3:])
        args = parser.parse_args(argv)
        if args.command == "capture":
            return capture(args)
        return compare(args.baseline, args.candidate)
    except (EvidenceError, OSError, subprocess.SubprocessError, csv.Error, UnicodeError, json.JSONDecodeError) as error:
        print(f"Benchmarks: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
