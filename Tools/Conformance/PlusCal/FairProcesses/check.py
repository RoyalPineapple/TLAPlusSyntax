#!/usr/bin/env python3
"""Check PlusCal fair processes, local bindings, assertions and pinned corpus edits."""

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
    "KVsnap": (
        "KeyValueStore",
        "c05c349c4b3f07e06781e2666e73f5ed6c1185d7cc6998c852a6eebd80894582",
        (rb"snapshotStore = [k \in Key |-> NoVal],", rb"snapshotStore = ([k \in Key |-> NoVal]),"),
        (rb"snapshotStore = [self \in TxId |-> [k \in Key |-> NoVal]]",
         rb"snapshotStore = [self \in TxId |-> ([k \in Key |-> NoVal])]"),
        (rb"\A self \in TxId : WF_vars(t(self))",),
    ),
    "ParReach": (
        "MisraReachability",
        "9d830d1f015a7ec320c4a93ea2af4287ee886caa09acbf1ca6434fa2d7ef9d3c",
        (rb"if (u \notin marked)", rb"if ((u \notin marked))"),
        (rb"IF u[self] \notin marked", rb"IF (u[self] \notin marked)"),
        (rb"\A self \in Procs : WF_vars(p(self))",),
    ),
    "EWD687aPlusCal": (
        "ewd687a",
        "77f4c63b86fec0dfc96811dfdce0e1f862a87dc429242701bafaa8bcb0fb272a",
        (b"when pendingAck(network, self);", b"when (pendingAck(network, self));"),
        (rb"/\ pendingAck(network, self)", rb"/\ (pendingAck(network, self))"),
        (rb"\A self \in Node : WF_vars(node(self))",),
    ),
    "EWD998PCal": (
        "ewd998",
        "d1622e16901edfa5b01d4e9c00779408b97483156d241c7b0f22515a1d81dc0d",
        (rb"variables active \in BOOLEAN,", rb"variables active \in (BOOLEAN),"),
        (rb"active \in [Node -> BOOLEAN]", rb"active \in [Node -> (BOOLEAN)]"),
        (rb"\A self \in Node : WF_vars(node(self))",),
    ),
    "Echo": (
        "echo",
        "1b2079afdb6b79e801411de95c846399d97589bc84cb651855b93989ca3a3b83",
        (rb"if (self # initiator /\ rcvd = 1)", rb"if ((self # initiator /\ rcvd = 1))"),
        (rb"IF self # initiator /\ rcvd'[self] = 1", rb"IF (self # initiator /\ rcvd'[self] = 1)"),
        (b'Assert((msg.kind = "m"),', rb"Assert((parent[self] \in nbrs[self]),"),
    ),
}
DEPENDENCIES = {
    "KVsnap": (
        ("Util.tla", "7ffa38a940992bec344fe7d033e9ac7acc85e0180aeacee59512a26807e14254"),
        ("ClientCentric.tla", "f3c6e377229e0aeeefbc50dcb4c39805c6aeae88e81376edd3f4765be456c1ba"),
    ),
    "ParReach": (
        ("Reachability.tla", "00d8f9751c26e8eb5fd542fa569b123ff6fb961e71325f4765887dc3b4d1dfae"),
        ("Reachable.tla", "4ebb3f079b1bb76361b0473b26b8c833dedf6b0437f422b7b02c4514dcf32a12"),
    ),
    "EWD998PCal": (
        ("EWD998.tla", "b51ba3587e0d1b88a38cc15cd667b7a50ccb72e7f5f79f7260c97e473f9392e8"),
        ("AsyncTerminationDetection.tla", "c1b15be68a73c6e5f69c5c09f2736870182a9b0765ad9860452240119911b030"),
    ),
    "Echo": (("Relation.tla", "396cfc86672145d54002f6052b0fcfcfc3802bc3294520b4d8add6d91e9504a5"),),
}
ECHO_MODEL = (
    ("MCEcho.tla", "505c7e02bec386dd24cd1b0f33e16cbc1b7fe02edda7dd63689ad4172d01c2ac"),
    ("MCEcho.cfg", "72a84107ba0b85a38578590f2e9d4456cbed88a3cfcd8b4276ca2036843556ef"),
)


def require_model_completion(java, directory, model, generated, distinct, depth):
    tlc = reference.run(java, directory, "tlc2.TLC", "-workers", "1", "-config", f"{model}.cfg", model)
    reference.require(tlc.returncode == 0 and "Model checking completed. No error has been found." in tlc.stdout
                      and f"{generated} states generated, {distinct} distinct states found, 0 states left on queue." in tlc.stdout
                      and f"The depth of the complete state graph search is {depth}." in tlc.stdout, tlc.stdout)
    print(f"{directory.name} passed {model} with {distinct} distinct states at depth {depth}")


def check_fixture(java, scratch):
    fixture = CONTROLS / "FairLocalAssert.tla"
    original = fixture.read_bytes()
    config = b"SPECIFICATION Spec\n"
    local_bindings = (rb"n = [self \in 1..2 |-> 0]", rb"choice \in [1..2 -> {1, 2}]")
    assertion = b"Assert((n[self] = 0),"
    weak_fairness = b"WF_vars(worker(self))"
    strong_fairness = b"SF_vars(worker(self))"
    directory = scratch / fixture.stem
    reference.verify_accepted(java, directory, fixture.name, original, (*local_bindings, assertion, weak_fairness))
    (directory / "FairLocalAssert.cfg").write_bytes(config)
    require_model_completion(java, directory, fixture.stem, 24, 16, 3)

    strong = original.replace(b"fair process", b"fair+ process")
    reference.verify_accepted(java, scratch / "StrongFairLocalAssert", fixture.name, strong,
                              (*local_bindings, assertion, strong_fairness))
    mutations = (
        ("EmptyAssert", b"assert(n = 0);", b"assert ;", "Empty expression in assert statement"),
        ("InvalidLocalInitializerOperator", b"variables n = 0,", b"variables n := 0,", 'Expected ";" but found ":="'),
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
        reference.verify_accepted(java, scratch / f"{case}-repaired", fixture.name, original,
                                  (*local_bindings, assertion, weak_fairness))

    false_assert = original.replace(b"assert(n = 0);", b"assert(FALSE);")
    directory = scratch / "FalseAssert"
    reference.verify_accepted(java, directory, fixture.name, false_assert, (b"Assert((FALSE),",))
    (directory / "FairLocalAssert.cfg").write_bytes(config)
    tlc = reference.run(java, directory, "tlc2.TLC", "-workers", "1", "-config", "FairLocalAssert.cfg", fixture.stem)
    reference.require(tlc.returncode == 14 and "The first argument of Assert evaluated to FALSE" in tlc.stdout
                      and "Failure of assertion at line 8, column 12." in tlc.stdout, tlc.stdout)
    print("FalseAssert received the expected named TLC assertion failure")
    reference.require(fixture.read_bytes() == original, f"{fixture.name} fixture changed")


def check_corpus_case(java, scratch, corpus, edited_directory, module):
    group, digest, (before, after), (old_action, new_action), retained_actions = CASES[module]
    source = corpus / "specifications" / group / f"{module}.tla"
    edited = edited_directory / source.name
    original = pinned.read_pinned(source, digest)
    updated = edited.read_bytes()
    start, end = reference.algorithm_comment(original)
    comment = original[start:end]
    reference.require(comment.count(before) == 1, f"{source.name} edit is ambiguous")
    reference.require(updated == original[:start] + comment.replace(before, after) + original[end:],
                      f"{edited} must contain exactly the grouped expression and retain all other bytes")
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
        if module == "Echo":
            for filename, model_digest in ECHO_MODEL:
                (directory / filename).write_bytes(pinned.read_pinned(source.with_name(filename), model_digest))
            require_model_completion(tools, directory, "MCEcho", 116, 75, 16)
    reference.require(source.read_bytes() == original and edited.read_bytes() == updated,
                      f"{module} input bytes changed")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--java", default="java", help="Java executable path or name on PATH")
    parser.add_argument("--jar", required=True, type=Path, help="Official v1.7.4 tla2tools.jar")
    parser.add_argument("--corpus", required=True, type=Path, help="Pinned tlaplus/Examples checkout")
    parser.add_argument("--edited-directory", required=True, type=Path,
                        help="Edited KVsnap.tla, ParReach.tla, EWD687aPlusCal.tla, EWD998PCal.tla and Echo.tla")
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
    with TemporaryDirectory(prefix="pluscal-fair-processes-") as temporary:
        scratch = Path(temporary)
        extra = scratch / "extra-library"
        pinned.stage_extra_library(args.extra_library, extra)
        check_fixture([executable, "-Xmx512m", "-cp", str(jar)], scratch)
        classpath = os.pathsep.join(map(str, (jar, community, tlaps, extra)))
        java_tools = [executable, "-Xmx512m", "-cp", classpath]
        for module in CASES:
            check_corpus_case(java_tools, scratch, args.corpus, args.edited_directory, module)


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
        raise SystemExit(f"PlusCal fair-process controls failed: {error}") from error
