#!/usr/bin/env python3
"""Check PlusCal goto, label modifiers and pinned control-transfer edits."""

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


BAKERY_BOUNDARY = b"}\n\n    this ends the comment containing the PlusCal code"
DIJKSTRA_BOUNDARY = b" }\nNotes on the PlusCal version:"
BAKERY_FAIRNESS = (rb'WF_vars((pc[self] # "ncs") /\ p(self))',)
DIJKSTRA_EDIT = (b"if (k # self)", b"if ((k # self))")
DIJKSTRA_ACTION = (b"IF k # self", b"IF (k # self)")
DIJKSTRA_RETAINED = (
    b"CONSTANT defaultInitValue",
    rb"temp = [self \in Proc |-> defaultInitValue]",
    b"Li3d(self) == /\\ pc[self] = \"Li3d\"\n" b"              /\\ pc' = [pc EXCEPT ![self] = \"Li1\"]",
)
DIJKSTRA_TOOLBOX_DIGEST = "b0033a7059170cda363091b64da3e01ba78822ed348592a3c979575fb10dff6d"
CASES = {
    "Bakery": (
        "Bakery-Boulangerie/Bakery.tla", "3b2a3f370e5f0fde8660b3ef09932d579c9bd2ccd249a5ce2304007bf24da8d5",
        BAKERY_BOUNDARY, (b"if (num[i] > max)", b"if ((num[i] > max))"),
        (b"IF num[i] > max[self]", b"IF (num[i] > max[self])"), BAKERY_FAIRNESS,
    ),
    "Boulanger": (
        "Bakery-Boulangerie/Boulanger.tla", "e0f76da20c999aa23ed494d319119575f678ccd77f3c1e105eead18d3fe66fa0",
        BAKERY_BOUNDARY, (b"await ~ flag[nxt];", b"await (~ flag[nxt]);"),
        (b"~ flag[nxt'[self]]", b"(~ flag[nxt'[self]])"), BAKERY_FAIRNESS,
    ),
    "DijkstraMutex": (
        "dijkstra-mutex/DijkstraMutex.tla", "eacf4da395557f2291c7a09a7203af530ac3e4dff1ea178cb84270a9fc6661e1",
        DIJKSTRA_BOUNDARY, DIJKSTRA_EDIT, DIJKSTRA_ACTION, DIJKSTRA_RETAINED,
    ),
    "DijkstraMutex-LSpec": (
        "dijkstra-mutex/DijkstraMutex.toolbox/LSpec-model/DijkstraMutex.tla", DIJKSTRA_TOOLBOX_DIGEST,
        DIJKSTRA_BOUNDARY, DIJKSTRA_EDIT, DIJKSTRA_ACTION, DIJKSTRA_RETAINED,
    ),
    "DijkstraMutex-Safety": (
        "dijkstra-mutex/DijkstraMutex.toolbox/Safety-4-processors/DijkstraMutex.tla", DIJKSTRA_TOOLBOX_DIGEST,
        DIJKSTRA_BOUNDARY, DIJKSTRA_EDIT, DIJKSTRA_ACTION, DIJKSTRA_RETAINED,
    ),
}


def check_fixture(java, scratch):
    fixture = CONTROLS / "DefaultLocalAndGoto.tla"
    original = fixture.read_bytes()
    config = b"SPECIFICATION Spec\nCONSTANT defaultInitValue = 99\nINVARIANT Allowed\n"
    fragments = (
        b"CONSTANT defaultInitValue", b"temp = defaultInitValue",
        rb'WF_vars((pc[1] # "Start") /\ worker)', b"SF_vars(Finish)",
        b'pc\' = [pc EXCEPT ![1] = "Finish"]',
    )
    directory = scratch / fixture.stem
    reference.verify_accepted(java, directory, fixture.name, original, fragments)
    (directory / "DefaultLocalAndGoto.cfg").write_bytes(config)
    tlc = reference.run(java, directory, "tlc2.TLC", "-workers", "1", "-config", "DefaultLocalAndGoto.cfg", fixture.stem)
    reference.require(tlc.returncode == 0 and "Model checking completed. No error has been found." in tlc.stdout
                      and "5 states generated, 4 distinct states found, 0 states left on queue." in tlc.stdout, tlc.stdout)
    print("DefaultLocalAndGoto passed TLC with four distinct states")

    mutations = (
        ("MissingGotoSeparator", b"goto Finish;", b"goto Finish", 'Expected ";" but found "Unreachable"', False),
        ("UnlabeledGotoSuccessor", b"Unreachable: x := 2;", b"x := 2;",
         "Missing label at the following location", False),
        ("UnknownGotoTarget", b"goto Finish;", b"goto Missing;", "goto to non-existent label `Missing'", True),
    )
    for case, before, after, diagnostic, parses in mutations:
        reference.require(original.count(before) == 1, f"{case} mutation is ambiguous")
        bad = original.replace(before, after)
        directory = scratch / case
        directory.mkdir()
        copy = directory / fixture.name
        copy.write_bytes(bad)
        rejected = reference.run(java, directory, "pcal.trans", "-nocfg", "-unixEOL", fixture.name)
        reference.require(rejected.returncode == 255 and diagnostic in rejected.stdout
                          and ("Parsing completed." in rejected.stdout) == parses, rejected.stdout)
        reference.require(copy.read_bytes() == bad and not reference.TRANSLATION_MARKER.search(bad),
                          f"{case} rejection changed its input or produced a translation")
        print(f"{case} received the expected diagnostic ({diagnostic})")
        reference.verify_accepted(java, scratch / f"{case}-repaired", fixture.name, original, fragments)

    bad_jump = original.replace(b"goto Finish;", b"goto Unreachable;")
    directory = scratch / "ReachableBadAssignment"
    reference.verify_accepted(java, directory, fixture.name, bad_jump,
                              (b'pc\' = [pc EXCEPT ![1] = "Unreachable"]',))
    (directory / "DefaultLocalAndGoto.cfg").write_bytes(config)
    tlc = reference.run(java, directory, "tlc2.TLC", "-workers", "1", "-config", "DefaultLocalAndGoto.cfg", fixture.stem)
    reference.require(tlc.returncode == 12 and "Invariant Allowed is violated." in tlc.stdout
                      and any(line.endswith("x = 2") for line in tlc.stdout.splitlines()), tlc.stdout)
    print("ReachableBadAssignment received the expected TLC invariant violation at x = 2")
    reference.require(fixture.read_bytes() == original, f"{fixture.name} fixture changed")


def check_corpus(java, scratch, corpus, edited_directory):
    for alias, (relative, digest, boundary, (before, after), (old_action, new_action), retained_actions) in CASES.items():
        source = corpus / "specifications" / relative
        edited = edited_directory / f"{alias}.tla"
        original = pinned.read_pinned(source, digest)
        updated = edited.read_bytes()
        start, end = reference.algorithm_comment(original)
        comment = original[start:end]
        reference.require(comment.count(boundary) == 1, f"{relative} algorithm end is ambiguous")
        algorithm_end = start + comment.index(boundary) + boundary.index(b"}") + 1
        algorithm = original[start:algorithm_end]
        reference.require(algorithm.count(before) == 1, f"{relative} edit anchor is ambiguous")
        reference.require(updated == original[:start] + algorithm.replace(before, after) + original[algorithm_end:],
                          f"{edited} must contain exactly the grouped expression and retain all other bytes")
        stale = reference.translation_block(original, end)
        for variant, data, action in (("original", original, old_action), ("edited", updated, new_action)):
            directory = scratch / f"{alias}-{variant}"
            translated = reference.verify_accepted(java, directory, source.name, data, (action, *retained_actions))
            if variant == "edited":
                reference.require(translated != stale, f"{relative} retained its stale translation")
        reference.require(source.read_bytes() == original and edited.read_bytes() == updated,
                          f"{relative} input bytes changed")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--java", default="java", help="Java executable path or name on PATH")
    parser.add_argument("--jar", required=True, type=Path, help="Official v1.7.4 tla2tools.jar")
    parser.add_argument("--corpus", required=True, type=Path, help="Pinned tlaplus/Examples checkout")
    parser.add_argument("--edited-directory", required=True, type=Path,
                        help="Edited Bakery, Boulanger, DijkstraMutex, DijkstraMutex-LSpec and DijkstraMutex-Safety files")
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
    with TemporaryDirectory(prefix="pluscal-control-transfer-") as temporary:
        scratch = Path(temporary)
        extra = scratch / "extra-library"
        pinned.stage_extra_library(args.extra_library, extra)
        check_fixture([executable, "-Xmx512m", "-cp", str(jar)], scratch)
        classpath = os.pathsep.join(map(str, (jar, community, tlaps, extra)))
        check_corpus([executable, "-Xmx512m", "-cp", classpath], scratch, args.corpus, args.edited_directory)


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
        raise SystemExit(f"PlusCal control-transfer controls failed: {error}") from error
