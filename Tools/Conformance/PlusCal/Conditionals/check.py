#!/usr/bin/env python3
"""Check PlusCal conditionals, grouped with bindings and pinned corpus edits."""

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
    "Reachable": (
        "MisraReachability",
        "4ebb3f079b1bb76361b0473b26b8c833dedf6b0437f422b7b02c4514dcf32a12",
        (rb"if (v \notin marked)", rb"if ((v \notin marked))"),
        (rb"IF v \notin marked", rb"IF (v \notin marked)"),
        (b"WF_vars(Next)",),
    ),
    "Barriers": (
        "barriers",
        "34883b1e21d7b3c3fb02e5343844fa29f8663f9e602da0b3fc3f50653abc68ee",
        (b"if (rdv = N)", b"if ((rdv = N))"),
        (b"IF rdv = N", b"IF (rdv = N)"),
        (b"IF rdv = 0", b"a4(self) =="),
    ),
    "Quicksort": (
        "LoopInvariance",
        "65c70e42eb28bef01e7754cffe66d87ac1d00b4cd27b107ce389da3f31ad7672",
        (b"if (Cardinality(I) = 1)", b"if ((Cardinality(I) = 1))"),
        (b"IF Cardinality(I) = 1", b"IF (Cardinality(I) = 1)"),
        (b"LET I1 == Min(I)..p IN", b"LET I2 == (p+1)..Max(I) IN", rb"\E newseq \in Partitions(I, p, seq)"),
    ),
    "BinarySearch": (
        "LoopInvariance",
        "fa56deb7c8d1cce2e5b9c4559ab7a1ced1fea5098edc46eb8d99c257e8eaecec",
        (b"if (mval = val)", b"if ((mval = val))"),
        (b"IF mval = val", b"IF (mval = val)"),
        (b"IF val < mval", rb"LET mid == (low + high) \div 2 IN", b"LET mval == seq[mid] IN"),
    ),
}
DEPENDENCIES = {
    "Reachable": ("Reachability.tla", "00d8f9751c26e8eb5fd542fa569b123ff6fb961e71325f4765887dc3b4d1dfae"),
    "Barriers": ("Barrier.tla", "e4a28b2900e3769602e700c3d474e5ac2147a1187ce80ef2f365a029abc5c220"),
}
MODELS = {
    "Barriers": (
        "Barriers", "de809a0a59aa9267c59705cbae0128a59f494fd2b1dc2bba105b2373e7671dee", None, 104515, 29279, 93,
    ),
    "Quicksort": (
        "MCQuicksort", "6d67c7f71645514928c26e204edfc3d56a7ccd529dd6f5e8b66254008c269dd7",
        "1c1cb71fcd1a1cef070cff835516a1db57ed572bee83ea680bf186c4f57b9286", 11223, 4548, 9,
    ),
    "BinarySearch": (
        "MCBinarySearch", "87ddb2c392f287e2d505890b54603147ecb899b826bbc124e5108a416b8ab6d6",
        "807264a6cb748cd4e36100c170f805840efe33ed39c7a0297d869250acb32cdb", 34383, 27953, 6,
    ),
}


def check_fixtures(java, scratch):
    positive = {
        "BracedConditional": (b"IF x = 0", b"IF x = 1", b"Start ==", b"Continue ==", b"Fallback ==", b"Again =="),
        "GroupedWithConditional": (b"LET step == 1 IN", b"LET step == 2 IN", rb"\E next \in {x + step}"),
    }
    for module, fragments in positive.items():
        fixture = CONTROLS / f"{module}.tla"
        original = fixture.read_bytes()
        reference.verify_accepted(java, scratch / module, fixture.name, original, fragments)
        reference.require(fixture.read_bytes() == original, f"{fixture.name} fixture changed")

    mutations = (
        ("EmptyIfTest", "BracedConditional", b"if (x = 0)", b"if ()", "Empty if test"),
        ("EmptyBracedThen", "BracedConditional", b"        Start: x := x + 1;\n", b"", "Empty statement list"),
        ("MissingGroupedBinding", "GroupedWithConditional", rb"next \in {x + step},)", rb"next \in ,)",
         "Empty with expression"),
        ("UnlabeledIfSuccessor", "BracedConditional", b"Again: if (x < 3)", b"if (x < 3)",
         "Missing label at the following location"),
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


def check_model(java, directory, source):
    model, config_digest, wrapper_digest, generated, distinct, depth = MODELS[source.stem]
    config = source.with_name(f"{model}.cfg")
    (directory / config.name).write_bytes(pinned.read_pinned(config, config_digest))
    if wrapper_digest is not None:
        wrapper = source.with_name(f"{model}.tla")
        (directory / wrapper.name).write_bytes(pinned.read_pinned(wrapper, wrapper_digest))
    tlc = reference.run(java, directory, "tlc2.TLC", "-workers", "1", "-config", config.name, model)
    reference.require(tlc.returncode == 0 and "Model checking completed. No error has been found." in tlc.stdout
                      and f"{generated} states generated, {distinct} distinct states found, 0 states left on queue." in tlc.stdout
                      and f"The depth of the complete state graph search is {depth}." in tlc.stdout, tlc.stdout)
    print(f"{directory.name} passed {model} with {distinct} distinct states at depth {depth}")


def check_corpus_case(java, scratch, corpus, edited_directory, module):
    group, digest, (before, after), (old_guard, new_guard), retained_actions = CASES[module]
    source = corpus / "specifications" / group / f"{module}.tla"
    edited = edited_directory / source.name
    original = pinned.read_pinned(source, digest)
    updated = edited.read_bytes()
    start, end = reference.algorithm_comment(original)
    comment = original[start:end]
    reference.require(comment.count(before) == 1, f"{source.name} edit is ambiguous")
    reference.require(updated == original[:start] + comment.replace(before, after) + original[end:],
                      f"{edited} must contain exactly the grouped condition and retain all other bytes")
    stale = reference.translation_block(original, end)

    if module in DEPENDENCIES:
        filename, dependency_digest = DEPENDENCIES[module]
        dependencies = scratch / f"{module}-dependencies"
        dependencies.mkdir()
        (dependencies / filename).write_bytes(pinned.read_pinned(source.with_name(filename), dependency_digest))
        java = [*java[:-1], os.pathsep.join((java[-1], str(dependencies)))]

    for variant, data, guard in (("original", original, old_guard), ("edited", updated, new_guard)):
        directory = scratch / f"{module}-{variant}"
        translated = reference.verify_accepted(java, directory, source.name, data, (guard, *retained_actions))
        if variant == "edited":
            reference.require(translated != stale, f"{module} retained its stale translation")
        if module in MODELS:
            check_model(java, directory, source)
    reference.require(source.read_bytes() == original and edited.read_bytes() == updated,
                      f"{module} input bytes changed")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--java", default="java", help="Java executable path or name on PATH")
    parser.add_argument("--jar", required=True, type=Path, help="Official v1.7.4 tla2tools.jar")
    parser.add_argument("--corpus", required=True, type=Path, help="Pinned tlaplus/Examples checkout")
    parser.add_argument("--edited-directory", required=True, type=Path,
                        help="Edited Reachable.tla, Barriers.tla, Quicksort.tla and BinarySearch.tla")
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
    with TemporaryDirectory(prefix="pluscal-conditionals-") as temporary:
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
        raise SystemExit(f"PlusCal conditional controls failed: {error}") from error
