#!/usr/bin/env python3
"""Check bare PlusCal statement bodies and three pinned corpus edits."""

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


CASES = {
    "TLCMC": (
        "TLC", "5d553b7066376e909a093c6f5c0f881d5d37c4907a19f5d5738a465ec2ab4294",
        b"}\n **********",
        (rb"if (state \in ViolationStates)", rb"if ((state \in ViolationStates))"),
        (rb"IF state' \in ViolationStates", rb"IF (state' \in ViolationStates)"),
        (rb"IF succ \in ViolationStates", b"Assert(C = SeqToSet(S),"),
    ),
    "Sailfish": (
        "dag-consensus", "8230344952934bf6b4c8dfdb7b66b421877d4cc16056657d02b35ad18551588b",
        b"}*)",
        (b"if (r > 2)", b"if ((r > 2))"),
        (b"IF r > 2", b"IF (r > 2)"),
        (b"LET votesForLeader ==", b"IF IsQuorum({Node(pv) : pv \\in votesForLeader})"),
    ),
    "2PCwithBTM": (
        "transaction_commit", "ea518313d91f44080ddd8a062439e24be52c6851173952558436124f35227198",
        b"}\n .'",
        (b"F1: if (TMMAYFAIL)", b"F1: if ((TMMAYFAIL))"),
        (b'F1 == /\\ pc[0] = "F1"\n      /\\ IF TMMAYFAIL', b'F1 == /\\ pc[0] = "F1"\n      /\\ IF (TMMAYFAIL)'),
        (b'F2 == /\\ pc[0] = "F2"\n      /\\ IF TMMAYFAIL',),
    ),
}
DEPENDENCIES = {
    "TLCMC": (("MCReachability.tla", "b2fa7632b3b92cc29fb60760ea1a3078d7a9dabd2a4eaf3baca2641096e05bf2"),),
    "Sailfish": (
        ("BlockDag.tla", "6d581d7e2abf65fbe2adca591fdf999e2868210b1b2d740f46d6e4cb6a723a29"),
        ("Digraph.tla", "d89e6b7ffb1f25e288bdfef9b80c2259493ae5381929a10b8bb4a949b0db6be5"),
        ("Utils.tla", "b38f43403c4d5cfd4b733613935e9ac92149c26d055d44b77f0b9c81c6644a1e"),
    ),
}
TRANSACTION_CONFIG_DIGEST = "3da95f63bdd374311f671f5cda8c0504517fa910811f7491ac9c96482c3a55d7"


def check_fixtures(java, scratch):
    nested_if = (
        b"IF x = 0\n                         THEN /\\ IF y = 0\n                                    THEN /\\ x' = 1"
        b"\n                                    ELSE /\\ x' = 2\n                         ELSE /\\ x' = 3"
    )
    nested_with = (b"LET step == 1 IN", rb"\E next \in {x + step}", b"IF next < 3")
    positive = {
        "BareIfElse": (nested_if, b"y' = x'"),
        "NestedBareWith": (*nested_with, b"y' = x'"),
    }
    for module, fragments in positive.items():
        fixture = CONTROLS / f"{module}.tla"
        original = fixture.read_bytes()
        reference.verify_accepted(java, scratch / module, fixture.name, original, fragments)
        reference.require(fixture.read_bytes() == original, f"{fixture.name} fixture changed")

    fixture = CONTROLS / "NestedBareWith.tla"
    original = fixture.read_bytes()
    ending = b"else x := 3;\n      y := x;\n"
    reference.require(original.count(ending) == 1, "Final-semicolon mutation is ambiguous")
    no_terminator = original.replace(ending, b"else x := 3\n")
    reference.verify_accepted(java, scratch / "NoFinalSemicolon", fixture.name, no_terminator, nested_with)

    mutations = (
        ("BareIfMissingTest", "BareIfElse", b"if (x = 0)", b"if ()", "Empty if test"),
        ("MissingSeparatorBeforeSibling", "NestedBareWith", b"else x := 3;", b"else x := 3",
         'Expected ";" but found ":="'),
        ("SemicolonAfterWithHeader", "NestedBareWith", b"with (step = 1,)\n", b"with (step = 1,);\n",
         'Expected ":=" but found "with"'),
        ("WithLabeledBody", "NestedBareWith", b"if (next < 3)", b"Inside: if (next < 3)",
         "Label in `with' statement"),
    )
    for case, module, before, after, diagnostic in mutations:
        fixture = CONTROLS / f"{module}.tla"
        original = fixture.read_bytes()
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
        reference.verify_accepted(java, scratch / f"{case}-repaired", fixture.name, original, positive[module])
        reference.require(fixture.read_bytes() == original, f"{fixture.name} fixture changed")


def check_transaction_model(java, directory, source):
    config = source.with_suffix(".cfg")
    (directory / config.name).write_bytes(pinned.read_pinned(config, TRANSACTION_CONFIG_DIGEST))
    tlc = reference.run(java, directory, "tlc2.TLC", "-workers", "1", "-config", config.name, source.stem)
    reference.require(tlc.returncode == 0 and "Model checking completed. No error has been found." in tlc.stdout
                      and "5841 states generated, 1245 distinct states found, 0 states left on queue." in tlc.stdout
                      and "The depth of the complete state graph search is 15." in tlc.stdout, tlc.stdout)
    print(f"{directory.name} passed TLC with 1245 distinct states at depth 15")


def check_corpus_case(java, scratch, corpus, edited_directory, module):
    group, digest, boundary, (before, after), (old_action, new_action), retained_actions = CASES[module]
    source = corpus / "specifications" / group / f"{module}.tla"
    edited = edited_directory / source.name
    original = pinned.read_pinned(source, digest)
    updated = edited.read_bytes()
    start, end = reference.algorithm_comment(original)
    comment = original[start:end]
    reference.require(comment.count(boundary) == 1, f"{source.name} algorithm end is ambiguous")
    algorithm_end = start + comment.index(boundary) + 1
    algorithm = original[start:algorithm_end]
    reference.require(algorithm.count(before) == 1, f"{source.name} edit anchor is ambiguous")
    reference.require(updated == original[:start] + algorithm.replace(before, after) + original[algorithm_end:],
                      f"{edited} must contain exactly the grouped condition and retain all other bytes")
    stale = reference.translation_block(original, end)

    tools = java
    if module in DEPENDENCIES:
        dependencies = scratch / f"{module}-dependencies"
        dependencies.mkdir()
        for filename, dependency_digest in DEPENDENCIES[module]:
            data = pinned.read_pinned(source.with_name(filename), dependency_digest)
            (dependencies / filename).write_bytes(data)
        jar, libraries = java[-1].split(os.pathsep, 1)
        tools = [*java[:-1], os.pathsep.join((jar, str(dependencies), libraries))]

    for variant, data, action in (("original", original, old_action), ("edited", updated, new_action)):
        directory = scratch / f"{module}-{variant}"
        translated = reference.verify_accepted(tools, directory, source.name, data, (action, *retained_actions))
        if variant == "edited":
            reference.require(translated != stale, f"{module} retained its stale translation")
        if module == "2PCwithBTM":
            check_transaction_model(tools, directory, source)
    reference.require(source.read_bytes() == original and edited.read_bytes() == updated,
                      f"{module} input bytes changed")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--java", default="java", help="Java executable path or name on PATH")
    parser.add_argument("--jar", required=True, type=Path, help="Official v1.7.4 tla2tools.jar")
    parser.add_argument("--corpus", required=True, type=Path, help="Pinned tlaplus/Examples checkout")
    parser.add_argument("--edited-directory", required=True, type=Path,
                        help="Edited TLCMC.tla, Sailfish.tla and 2PCwithBTM.tla")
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
    with TemporaryDirectory(prefix="pluscal-statement-bodies-") as temporary:
        scratch = Path(temporary)
        extra = scratch / "extra-library"
        pinned.stage_extra_library(args.extra_library, extra)
        check_fixtures([executable, "-cp", str(jar)], scratch)
        classpath = os.pathsep.join(map(str, (jar, community, tlaps, extra)))
        java_tools = [executable, "-Xmx512m", "-cp", classpath]
        for module in CASES:
            check_corpus_case(java_tools, scratch, args.corpus, args.edited_directory, module)


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
        raise SystemExit(f"PlusCal statement-body controls failed: {error}") from error
