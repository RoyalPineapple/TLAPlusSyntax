#!/usr/bin/env python3
"""Check P-style PlusCal bodies, terminators and three pinned corpus edits."""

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


QUEENS_DIGEST = "289aee93c983706e825f30bdf438747cc76049a09ee6db143ea65d0ec3fa81a8"
QUEENS_EDIT = (rb"with queens \in todo,", rb"with queens \in (todo),")
QUEENS_ACTION = (rb"\E queens \in todo:", rb"\E queens \in (todo):")
LCS_TEST = b"b[j % n] < b[(k + i + 1) % n]"
LCS_ACTION_PREFIX = b'L7 == /\\ pc = "L7"\n      /\\ IF '
CASES = {
    "QueensPluscal": (
        "N-Queens/QueensPluscal.tla", QUEENS_DIGEST, b"end algorithm\n*)", b"end algorithm",
        QUEENS_EDIT, QUEENS_ACTION, (b"LET nxtQ == Len(queens) + 1 IN",),
    ),
    "QueensPluscal-FourQueens": (
        "N-Queens/QueensPluscal.toolbox/FourQueens/QueensPluscal.tla",
        QUEENS_DIGEST, b"end algorithm\n*)", b"end algorithm",
        QUEENS_EDIT, QUEENS_ACTION, (b"LET nxtQ == Len(queens) + 1 IN",),
    ),
    "LeastCircularSubstring": (
        "LeastCircularSubstring/LeastCircularSubstring.tla",
        "a1f60ca5457e8a4ab51d8fc89c20b0cd5877f7cd286bf595ff234a2b35089567",
        b"end algorithm;\n\n**********", b"end algorithm;",
        (b"L7:     if " + LCS_TEST + b" then", b"L7:     if (" + LCS_TEST + b") then"),
        (LCS_ACTION_PREFIX + LCS_TEST, LCS_ACTION_PREFIX + b"(" + LCS_TEST + b")"),
        (b'L11 == /\\ pc = "L11"\n       /\\ IF ' + LCS_TEST,),
    ),
}
ZSEQUENCES_DIGEST = "e5178ca6bb66485b3f234c1758c810b106e9bc19f0aa86decc29e082e019ea20"
LCS_MODEL = (
    ("MCLeastCircularSubstring.tla", "e1c09a0132181bce2a37b5aed0849662b7d74e4304d9d5dab7fd0f3f9c80d838"),
    ("MCLeastCircularSubstringSmall.cfg", "1d0ff02c8d31ed7570008f369562f8445fd707d38d5ad36855fc368cae67d110"),
)
QUEENS_MODEL = (
    ("MC.tla", "f8b3417c12b3404f7abd2f83b78167e802bea08e1f44dbd084c42069250790fc"),
    ("MC.cfg", "028f334c5d1d568e4c8a2a1bb5608c8675fa98f30d2e51df52e6fe24a15b6866"),
)


def check_fixture(java, scratch):
    fixture = CONTROLS / "PStyleBodies.tla"
    original = fixture.read_bytes()
    fragments = (
        b"Limit == 3", b"IF x < Limit", b"LET step == 1 IN", rb"\E next \in {x + step}",
        b"IF next = 1", b"IF next = 2", b"y' = x'",
    )
    reference.verify_accepted(java, scratch / fixture.stem, fixture.name, original, fragments)
    header = b"{x + step} do"
    reference.require(original.count(header) == 1, "With-header mutation is ambiguous")
    for case, ending in (("TerminalWithComma", b"{x + step}, do"),
                         ("TerminalWithSemicolon", b"{x + step}; do")):
        reference.verify_accepted(java, scratch / case, fixture.name, original.replace(header, ending), fragments)

    mutations = (
        ("MissingWhileDo", b"while x < Limit do", b"while x < Limit", 'Expected "do" but found "with"'),
        ("MispairedWithClose", b"end with;", b"end while;", 'Expected "with" but found "while"'),
        ("MissingWithSiblingSeparator", b"end with;", b"end with", 'Expected ";" but found "y"'),
        ("MispairedAlgorithmClose", b"end algorithm", b"end Counter", 'Expected "algorithm" but found "Counter"'),
    )
    for case, before, after, diagnostic in mutations:
        reference.require(original.count(before) == 1, f"{case} mutation is ambiguous")
        bad = original.replace(before, after)
        directory = scratch / case
        directory.mkdir()
        copy = directory / fixture.name
        copy.write_bytes(bad)
        rejected = reference.run(java, directory, "pcal.trans", "-nocfg", "-unixEOL", fixture.name)
        reference.require(rejected.returncode == 255 and diagnostic in rejected.stdout, rejected.stdout)
        reference.require(copy.read_bytes() == bad and not reference.TRANSLATION_MARKER.search(bad),
                          f"{case} rejection changed its input or produced a translation")
        print(f"{case} received the expected diagnostic ({diagnostic})")
        reference.verify_accepted(java, scratch / f"{case}-repaired", fixture.name, original, fragments)
    reference.require(fixture.read_bytes() == original, f"{fixture.name} fixture changed")


def check_model(java, directory, source, alias):
    if alias == "QueensPluscal-FourQueens":
        for filename, digest in QUEENS_MODEL:
            (directory / filename).write_bytes(pinned.read_pinned(source.with_name(filename), digest))
        tlc = reference.run(java, directory, "tlc2.TLC", "-workers", "1", "-config", "MC.cfg", "MC")
        reference.require(tlc.returncode == 12 and "Invariant NoSolutions is violated." in tlc.stdout, tlc.stdout)
        print(f"{directory.name} produced the expected FourQueens NoSolutions violation")
    if alias == "LeastCircularSubstring":
        for filename, digest in LCS_MODEL:
            (directory / filename).write_bytes(pinned.read_pinned(source.with_name(filename), digest))
        tlc = reference.run(java, directory, "tlc2.TLC", "-workers", "1", "-config",
                            "MCLeastCircularSubstringSmall.cfg", "MCLeastCircularSubstring")
        reference.require(tlc.returncode == 0 and "Model checking completed. No error has been found." in tlc.stdout
                          and "8681 states generated, 8554 distinct states found, 0 states left on queue." in tlc.stdout
                          and "The depth of the complete state graph search is 95." in tlc.stdout, tlc.stdout)
        print(f"{directory.name} passed TLC with 8554 distinct states at depth 95")


def check_corpus(java, scratch, corpus, edited_directory):
    for alias, (relative, digest, boundary, terminator, (before, after), (old_action, new_action), retained) in CASES.items():
        source = corpus / "specifications" / relative
        edited = edited_directory / f"{alias}.tla"
        original = pinned.read_pinned(source, digest)
        updated = edited.read_bytes()
        start, end = reference.algorithm_comment(original)
        comment = original[start:end]
        reference.require(comment.count(boundary) == 1, f"{relative} algorithm end is ambiguous")
        algorithm_end = start + comment.index(boundary) + len(terminator)
        algorithm = original[start:algorithm_end]
        reference.require(algorithm.count(before) == 1, f"{relative} edit anchor is ambiguous")
        reference.require(updated == original[:start] + algorithm.replace(before, after) + original[algorithm_end:],
                          f"{edited} must contain exactly the grouped expression and retain all other bytes")
        stale = reference.translation_block(original, end)

        tools = java
        if alias == "LeastCircularSubstring":
            dependencies = scratch / "LeastCircularSubstring-dependencies"
            dependencies.mkdir()
            module = source.with_name("ZSequences.tla")
            (dependencies / module.name).write_bytes(pinned.read_pinned(module, ZSEQUENCES_DIGEST))
            jar, libraries = java[-1].split(os.pathsep, 1)
            tools = [*java[:-1], os.pathsep.join((jar, str(dependencies), libraries))]

        for variant, data, action in (("original", original, old_action), ("edited", updated, new_action)):
            directory = scratch / f"{alias}-{variant}"
            translated = reference.verify_accepted(tools, directory, source.name, data, (action, *retained))
            if variant == "edited":
                reference.require(translated != stale, f"{relative} retained its stale translation")
            check_model(tools, directory, source, alias)
        reference.require(source.read_bytes() == original and edited.read_bytes() == updated,
                          f"{relative} input bytes changed")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--java", default="java", help="Java executable path or name on PATH")
    parser.add_argument("--jar", required=True, type=Path, help="Official v1.7.4 tla2tools.jar")
    parser.add_argument("--corpus", required=True, type=Path, help="Pinned tlaplus/Examples checkout")
    parser.add_argument("--edited-directory", required=True, type=Path,
                        help="Edited QueensPluscal.tla, QueensPluscal-FourQueens.tla and LeastCircularSubstring.tla")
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
    with TemporaryDirectory(prefix="pluscal-p-style-") as temporary:
        scratch = Path(temporary)
        extra = scratch / "extra-library"
        pinned.stage_extra_library(args.extra_library, extra)
        check_fixture([executable, "-cp", str(jar)], scratch)
        classpath = os.pathsep.join(map(str, (jar, community, tlaps, extra)))
        check_corpus([executable, "-Xmx512m", "-cp", classpath], scratch, args.corpus, args.edited_directory)


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
        raise SystemExit(f"PlusCal P-style controls failed: {error}") from error
