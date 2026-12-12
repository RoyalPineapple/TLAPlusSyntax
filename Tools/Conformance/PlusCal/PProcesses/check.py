#!/usr/bin/env python3
"""Check P-style PlusCal processes and simultaneous assignments in both dialects."""

import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory


CONTROLS = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
sys.path.insert(0, str(CONTROLS.parent))
from FairLoops import check as pinned
from Macros import check as reference


CASES = (
    (
        "SlushProtocol/Slush.tla",
        "95303e105352d257abfd17feb6363948f728364a0aa47b043e43fd4118e3b16f",
        b"end algorithm;*)",
        (b"if Terminate then", b"if (Terminate) then"),
        (b"/\\ IF Terminate\n", b"/\\ IF (Terminate)\n"),
        (
            rb'ProcSet == (SlushQueryProcess) \cup (SlushLoopProcess) \cup {"ClientRequest"}',
            rb"loopVariant = [self \in SlushLoopProcess |-> 0]",
        ),
    ),
    (
        "DiningPhilosophers/DiningPhilosophers.tla",
        "2290c338922895e78990171ce5a5bfe80c9470bd5c9bb1ff8f58ed1563f6d4ff",
        b"end algorithm; *)",
        (b"if hungry then", b"if (hungry) then"),
        (b"/\\ IF hungry[self]\n", b"/\\ IF (hungry[self])\n"),
        (
            rb"hungry = [self \in 1..NP |-> TRUE]",
            rb"\A self \in 1..NP : WF_vars(Philosopher(self))",
            b"forks' = [forks EXCEPT ![LeftFork(self)].clean = FALSE,",
            b"![RightFork(self)].clean = FALSE]",
        ),
    ),
    (
        "MultiPaxos-SMR/MultiPaxos.tla",
        "80990b9d19381fd8d21290e5a5002727eff56f35f87d0b04eda3126c60dca9d6",
        b"end algorithm; *)",
        (b"await node[r].leader # r;", b"await (node[r].leader # r);"),
        (rb"THEN /\ \/ /\ node[self].leader # self", rb"THEN /\ \/ /\ (node[self].leader # self)"),
        (b"ProcSet == (Replicas)", rb"\/ /\ /\ node[self].leader # self"),
    ),
)
DINING_CONFIG_DIGEST = "9a96d81b6117e554a654f0eec209f9e768527bd2b2693350ae38d8140b73a8d5"


def replace_once(data, before, after):
    reference.require(data.count(before) == 1, f"Expected one anchor {before!r}")
    return data.replace(before, after)


def check_rejections(java, scratch, fixture, original, fragments, mutations):
    for case, before, after, phase, diagnostic in mutations:
        bad = replace_once(original, before, after)
        directory = scratch / case
        directory.mkdir()
        copy = directory / fixture.name
        copy.write_bytes(bad)
        rejected = reference.run(java, directory, "pcal.trans", "-nocfg", "-unixEOL", fixture.name)
        parsed = "Parsing completed." in rejected.stdout
        reference.require(rejected.returncode == 255 and diagnostic in rejected.stdout
                          and parsed == (phase == "semantic"), rejected.stdout)
        reference.require(copy.read_bytes() == bad and not reference.TRANSLATION_MARKER.search(bad),
                          f"{case} rejection changed its input or produced a translation")
        print(f"{case} received the expected {phase} diagnostic ({diagnostic})")
        reference.verify_accepted(java, scratch / f"{case}-repaired", fixture.name,
                                  replace_once(bad, after, before), fragments)
    reference.require(fixture.read_bytes() == original, f"{fixture.name} fixture changed")


def check_fixtures(java, scratch):
    processes = CONTROLS / "PProcessesAndParallel.tla"
    original = processes.read_bytes()
    fragments = (
        rb'ProcSet == (1..2) \cup {"observer"}',
        rb"work = [self \in 1..2 |-> 1]",
        rb"\A self \in 1..2 : WF_vars(Worker(self))",
        b"shared' = [shared EXCEPT ![1].field = y]",
        b"y' = shared[1].field",
        b"y' = work[self]",
    )
    reference.verify_accepted(java, scratch / processes.stem, processes.name, original, fragments)
    local = b"work = 1\nbegin"
    for name, ending in (("TerminalLocalComma", b"work = 1,\nbegin"),
                         ("TerminalLocalSemicolon", b"work = 1;\nbegin")):
        reference.verify_accepted(java, scratch / name, processes.name,
                                  replace_once(original, local, ending), fragments)
    check_rejections(java, scratch, processes, original, fragments, (
        ("MispairedProcessClose", b"end process;\n\nprocess Observer", b"end algorithm;\n\nprocess Observer",
         "syntax", 'Expected "process" but found "algorithm"'),
        ("MispairedEitherClose", b"end either;", b"end if;", "syntax", 'Expected "either" but found "if"'),
    ))

    parallel = CONTROLS / "CParallelAssignment.tla"
    original = parallel.read_bytes()
    fragments = (b"x' = [x EXCEPT ![1].field = y]", b"y' = x[1].field")
    reference.verify_accepted(java, scratch / parallel.stem, parallel.name, original, fragments)
    multi_index = replace_once(original, b"<<[field |-> 0]>>", rb"[i \in 1..1, j \in 2..2 |-> [field |-> 0]]")
    first = b"x[1].field := y"
    second = b"y := x[1].field"
    valid = first + b" || " + second + b";"
    multi_index = replace_once(multi_index, valid, b"x[1, 2].field := @ || y := x[1, 2].field;")
    reference.verify_accepted(java, scratch / "CParallelMultiIndexAt", parallel.name, multi_index,
                              (b"x' = [x EXCEPT ![1, 2].field = @]", b"y' = x[1, 2].field"))
    check_rejections(java, scratch, parallel, original, fragments, (
        ("DanglingParallelSeparator", valid, first + b" || ;", "syntax", "Bad assignment statement"),
        ("MissingParallelSeparator", valid, first + b" " + second + b";",
         "syntax", 'Expected ";" but found ":="'),
        ("RepeatedParallelSeparator", valid, first + b" || || " + second + b";",
         "semantic", "Assignment to undeclared variable ||"),
    ))


def check_dining_model(java, directory, source):
    config = source.with_suffix(".cfg")
    (directory / config.name).write_bytes(pinned.read_pinned(config, DINING_CONFIG_DIGEST))
    tlc = reference.run(java, directory, "tlc2.TLC", "-workers", "1", "-config", config.name, source.stem)
    reference.require(tlc.returncode == 0 and "Model checking completed. No error has been found." in tlc.stdout
                      and "336 states generated, 67 distinct states found, 0 states left on queue." in tlc.stdout
                      and "The depth of the complete state graph search is 29." in tlc.stdout, tlc.stdout)
    print(f"{directory.name} passed TLC with 67 distinct states at depth 29")


def check_corpus(java, scratch, corpus, edited_directory):
    for relative, digest, boundary, (before, after), (old_action, new_action), retained in CASES:
        source = corpus / "specifications" / relative
        edited = edited_directory / source.name
        original = pinned.read_pinned(source, digest)
        updated = edited.read_bytes()
        start, end = reference.algorithm_comment(original)
        comment = original[start:end]
        reference.require(comment.count(boundary) == 1, f"{relative} algorithm end is ambiguous")
        algorithm_end = start + comment.index(boundary) + len(b"end algorithm;")
        algorithm = original[start:algorithm_end]
        expected = original[:start] + replace_once(algorithm, before, after) + original[algorithm_end:]
        reference.require(updated == expected,
                          f"{edited} must contain exactly the grouped expression and retain all other bytes")
        stale = reference.translation_block(original, end)

        for variant, data, action in (("original", original, old_action), ("edited", updated, new_action)):
            directory = scratch / f"{source.stem}-{variant}"
            translated = reference.verify_accepted(java, directory, source.name, data, (action, *retained))
            if variant == "edited":
                reference.require(translated != stale, f"{relative} retained its stale translation")
            if source.stem == "DiningPhilosophers":
                check_dining_model(java, directory, source)
        reference.require(source.read_bytes() == original and edited.read_bytes() == updated,
                          f"{relative} input bytes changed")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--java", default="java", help="Java executable path or name on PATH")
    parser.add_argument("--jar", required=True, type=Path, help="Official v1.7.4 tla2tools.jar")
    parser.add_argument("--corpus", required=True, type=Path, help="Pinned tlaplus/Examples checkout")
    parser.add_argument("--edited-directory", required=True, type=Path,
                        help="Flat directory containing edited Slush.tla, DiningPhilosophers.tla and MultiPaxos.tla")
    parser.add_argument("--tlaps-library", type=Path, help="TLAPS library, default tlapm/library beside the JAR")
    parser.add_argument("--community-modules", type=Path, help="CommunityModules, default community beside the JAR")
    parser.add_argument("--extra-library", required=True, type=Path,
                        help="Separate directory containing the pinned SequencesExtTheorems.tla")
    args = parser.parse_args()

    jar = args.jar.resolve()
    pinned.read_pinned(jar, reference.JAR_DIGEST)
    java = shutil.which(args.java)
    reference.require(java is not None, f"Java executable not found: {args.java}")
    executable = str(Path(java).resolve())
    tlaps = (args.tlaps_library or jar.parent / "tlapm/library").resolve()
    community = (args.community_modules or jar.parent / "community").resolve()
    reference.verify_library(tlaps, "TLAPS.sha256")
    reference.verify_library(community, "Community.sha256")
    with TemporaryDirectory(prefix="pluscal-p-processes-") as temporary:
        scratch = Path(temporary)
        extra = scratch / "extra-library"
        pinned.stage_extra_library(args.extra_library, extra)
        check_fixtures([executable, "-cp", str(jar)], scratch)
        classpath = os.pathsep.join(map(str, (jar, community, tlaps, extra)))
        check_corpus([executable, "-Xmx512m", "-cp", classpath], scratch, args.corpus, args.edited_directory)


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
        raise SystemExit(f"PlusCal P-style process controls failed: {error}") from error
