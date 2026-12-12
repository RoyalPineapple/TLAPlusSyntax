#!/usr/bin/env python3
"""Check PlusCal either/or clauses and exact edits to three byzpaxos algorithms."""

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
    "VoteProof": (
        "89f9ca0345801ed0834542c1332bc2b6bb3feb9a95da40d750793e8948d696da",
        b"}\n\nThe following is the TLA+ specification produced by the translation.",
        (rb"or     with (v \in Value) { VoteFor(b, v) }", rb"or     with (v \in (Value)) { VoteFor(b, v) }"),
        (rb"\E v \in Value:", rb"\E v \in (Value):"),
    ),
    "PConProof": (
        "c78bd085b8e5ec696034d8a259d6d00df1576cf6c553c2c0d89a78d3198fe659",
        b"}\n\nThe translator produces the following TLA+ specification of the algorithm.",
        (rb"or     with (S \in SUBSET Value) { Phase1c(S) }", rb"or     with (S \in (SUBSET Value)) { Phase1c(S) }"),
        (rb"\E S \in SUBSET Value:", rb"\E S \in (SUBSET Value):"),
    ),
    "BPConProof": (
        "daa731dcadf12a892415131881d82d5b23e56c53097e90b986a24b1408a2e3c6",
        b"}\n\nBelow is the TLA+ translation, as produced by the translator.",
        (rb"with (b \in Ballot) {either Phase1b(b)", rb"with (b \in (Ballot)) {either Phase1b(b)"),
        (rb"\E b \in Ballot:", rb"\E b \in (Ballot):"),
    ),
}
CONSENSUS_DIGEST = "5b877e93b31c982e80b1443127bc2c50c090d7f8d729d468f3b42849315205bf"
VOTE_CONFIG_DIGEST = "5b0d03e72f8141ae48d179ebba5b5a64867071941a324a0bb73f8a2283eafb7d"


def check_fixtures(java, scratch):
    positive = {
        "LabeledBracedChoice": (b"Left ==", b"Right ==", b"Join ==", b"y' = x'"),
        "MixedChoiceClauses": (b"x' = x + 1", b"x' = x + 2", rb"\E next \in {3, 4}", b"x' = x + 3", b"y' = x'"),
    }
    for module, fragments in positive.items():
        fixture = CONTROLS / f"{module}.tla"
        original = fixture.read_bytes()
        reference.verify_accepted(java, scratch / module, fixture.name, original, fragments)
        reference.require(fixture.read_bytes() == original, f"{fixture.name} fixture changed")

    mutations = (
        ("MissingOr", "MixedChoiceClauses",
         b"      or A();\n      or with (next \\in {3, 4}) { x := next }\n      or B();\n", b"",
         "`either' statement has no `or'"),
        ("EmptyBracedBranch", "MixedChoiceClauses", b"either { x := x + 1 };", b"either { };",
         "Empty statement list"),
        ("MissingFollowingSeparator", "MixedChoiceClauses", b"or B();", b"or B()", 'Expected ";" but found "y"'),
        ("UnlabeledChoiceSuccessor", "LabeledBracedChoice", b"Join: skip", b"skip",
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


def check_vote_model(java, directory, corpus):
    config = corpus / "VoteProof.cfg"
    (directory / config.name).write_bytes(pinned.read_pinned(config, VOTE_CONFIG_DIGEST))
    tlc = reference.run(java, directory, "tlc2.TLC", "-workers", "1", "-config", config.name, "VoteProof")
    reference.require(tlc.returncode == 0 and "Model checking completed. No error has been found." in tlc.stdout
                      and "318877 states generated, 6962 distinct states found, 0 states left on queue." in tlc.stdout
                      and "The depth of the complete state graph search is 14." in tlc.stdout, tlc.stdout)
    print(f"{directory.name} passed VoteProof with 6962 distinct states at depth 14")


def check_corpus(java, scratch, corpus, edited_directory):
    byzpaxos = corpus / "specifications" / "byzpaxos"
    dependencies = scratch / "dependencies"
    dependencies.mkdir()
    consensus = byzpaxos / "Consensus.tla"
    (dependencies / consensus.name).write_bytes(pinned.read_pinned(consensus, CONSENSUS_DIGEST))

    for variant in ("original", "edited"):
        classpath = [java[-1], str(dependencies)]
        for module, (digest, boundary, (before, after), (old_domain, new_domain)) in CASES.items():
            source = byzpaxos / f"{module}.tla"
            original = pinned.read_pinned(source, digest)
            start, end = reference.algorithm_comment(original)
            comment = original[start:end]
            reference.require(comment.count(boundary) == 1, f"{module} algorithm end is ambiguous")
            algorithm_end = start + comment.index(boundary) + 1
            data, domain = original, old_domain
            if variant == "edited":
                edited = edited_directory / source.name
                data, domain = edited.read_bytes(), new_domain
                algorithm = original[start:algorithm_end]
                reference.require(algorithm.count(before) == 1, f"{module} edit anchor is ambiguous")
                reference.require(data == original[:start] + algorithm.replace(before, after) + original[algorithm_end:],
                                  f"{edited} must contain exactly the grouped domain and retain all other bytes")

            directory = scratch / f"{module}-{variant}"
            tools = [*java[:-1], os.pathsep.join(classpath)]
            translation = reference.verify_accepted(tools, directory, source.name, data, (domain,))
            if variant == "edited":
                reference.require(translation != reference.translation_block(original, end),
                                  f"{module} retained its stale translation")
                reference.require(edited.read_bytes() == data, f"{edited} input changed")
            if module == "VoteProof":
                check_vote_model(tools, directory, byzpaxos)
            reference.require(source.read_bytes() == original, f"{source} input changed")
            classpath.append(str(directory))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--java", default="java", help="Java executable path or name on PATH")
    parser.add_argument("--jar", required=True, type=Path, help="Official v1.7.4 tla2tools.jar")
    parser.add_argument("--corpus", required=True, type=Path, help="Pinned tlaplus/Examples checkout")
    parser.add_argument("--edited-directory", required=True, type=Path,
                        help="Edited BPConProof.tla, PConProof.tla and VoteProof.tla")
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
    with TemporaryDirectory(prefix="pluscal-choices-") as temporary:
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
        raise SystemExit(f"PlusCal choice controls failed: {error}") from error
