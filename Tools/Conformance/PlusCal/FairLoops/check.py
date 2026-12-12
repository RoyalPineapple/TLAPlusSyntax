#!/usr/bin/env python3
"""Check exact PlusCal edits to a fair algorithm and labeled process loops."""

import argparse
from hashlib import sha256
import os
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory


CONTROLS = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
sys.path.insert(0, str(CONTROLS.parent))
from Macros import check as reference


CASES = {
    "SumSequence": (
        "LoopInvariance",
        "aad92f983376e998d9bb628b7d8804ef3aff27d598e0f0be098138a2c134d296",
        (b"n := n+1", b"n := (n+1)"),
        ((b"n' = n+1", b"WF_vars(Next)"), (b"n' = (n+1)", b"WF_vars(Next)")),
    ),
    "Lock": (
        "locks_auxiliary_vars",
        "f10562642cb5d9cb6a3d3912d93917fa692a97ab9a879fa3b3f2c7989098765f",
        (b"await l = 1;", b"await (l = 1);"),
        ((rb'/\ pc[self] = "l1"' + b"\n            /\\ lock = 1",), (rb"/\ (lock = 1)",)),
    ),
    "Peterson": (
        "locks_auxiliary_vars",
        "0cad3a0a34bdf495606aa0b3a27d58d2a6568b4d1a4fe4bdc4b45d723a90cba7",
        (rb"await ~c[Other(self)] \/ turn = self;", rb"await (~c[Other(self)] \/ turn = self);"),
        ((rb"/\ ~c[Other(self)] \/ turn = self",), (rb"/\ (~c[Other(self)] \/ turn = self)",)),
    ),
}
MODELS = {
    "Lock": ("1fa7fbd2d3841eb52c2e787ae8cef56d734ec5b69d73382f0005bdf2e80c2c98", 21, 12, 5),
    "Peterson": ("59b3e1aee1c1bb778175d5a3dbe968934228c58e9b757f2ee29d142cad63c055", 77, 42, 11),
}


def read_pinned(path, digest):
    source = path.read_bytes()
    reference.require(sha256(source).hexdigest() == digest, f"Unexpected bytes at {path}")
    return source


def stage_extra_library(source, destination):
    destination.mkdir()
    for line in (CONTROLS / "ExtraLibrary.sha256").read_text(encoding="ascii").splitlines():
        expected, name = line.split()
        (destination / name).write_bytes(read_pinned(source / name, expected))


def check_model(java, directory, source):
    config = source.with_suffix(".cfg")
    digest, generated, distinct, depth = MODELS[source.stem]
    (directory / config.name).write_bytes(read_pinned(config, digest))
    tlc = reference.run(java, directory, "tlc2.TLC", "-workers", "1", "-config", config.name, source.stem)
    reference.require(tlc.returncode == 0 and "Model checking completed. No error has been found." in tlc.stdout
                      and f"{generated} states generated, {distinct} distinct states found, 0 states left on queue." in tlc.stdout
                      and f"The depth of the complete state graph search is {depth}." in tlc.stdout, tlc.stdout)
    print(f"{directory.name} passed TLC with {distinct} distinct states at depth {depth}")


def check_case(java, scratch, corpus, edited_directory, module):
    group, digest, (before, after), (old_action, new_action) = CASES[module]
    source = corpus / "specifications" / group / f"{module}.tla"
    edited = edited_directory / source.name
    original = read_pinned(source, digest)
    start, end = reference.algorithm_comment(original)
    comment = original[start:end]
    stale = reference.translation_block(original, end)
    variants = [("original", original, old_action)]
    edited_bytes = edited.read_bytes()
    reference.require(comment.count(before) == 1, f"{source.name} edit is ambiguous")
    reference.require(edited_bytes == original[:start] + comment.replace(before, after) + original[end:],
                      f"{edited} must contain exactly the grouped expression and retain all other bytes")
    variants.append(("edited", edited_bytes, new_action))

    for variant, data, fragments in variants:
        directory = scratch / f"{module}-{variant}"
        tools = java
        if module == "Peterson":
            lock_directory = scratch / f"Lock-{variant}"
            tools = [*java[:-1], os.pathsep.join((java[-1], str(lock_directory)))]
        translated = reference.verify_accepted(tools, directory, source.name, data, fragments)
        if variant == "edited":
            reference.require(translated != stale, f"{module} retained its stale translation")
            reference.require(edited.read_bytes() == data, f"{edited} input changed")
        if module in MODELS:
            check_model(tools, directory, source)
    reference.require(source.read_bytes() == original, f"{source} input changed")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--java", default="java", help="Java executable path or name on PATH")
    parser.add_argument("--jar", required=True, type=Path, help="Official v1.7.4 tla2tools.jar")
    parser.add_argument("--corpus", required=True, type=Path, help="Pinned tlaplus/Examples checkout")
    parser.add_argument("--edited-directory", required=True, type=Path,
                        help="Edited SumSequence.tla, Lock.tla and Peterson.tla")
    parser.add_argument("--extra-library", required=True, type=Path,
                        help="Separate directory containing the pinned SequencesExtTheorems.tla")
    parser.add_argument("--tlaps-library", type=Path, help="TLAPS library, default tlapm/library beside the JAR")
    parser.add_argument("--community-modules", type=Path, help="CommunityModules, default community beside the JAR")
    args = parser.parse_args()

    jar = args.jar.resolve()
    read_pinned(jar, reference.JAR_DIGEST)
    java = shutil.which(args.java)
    reference.require(java is not None, f"Java executable not found: {args.java}")
    executable = str(Path(java).resolve())
    tlaps = (args.tlaps_library or jar.parent / "tlapm/library").resolve()
    community = (args.community_modules or jar.parent / "community").resolve()
    reference.verify_library(tlaps, "TLAPS.sha256")
    reference.verify_library(community, "Community.sha256")
    with TemporaryDirectory(prefix="pluscal-fair-loops-") as temporary:
        scratch = Path(temporary)
        extra = scratch / "extra-library"
        stage_extra_library(args.extra_library, extra)
        classpath = os.pathsep.join(map(str, (jar, community, tlaps, extra)))
        java_tools = [executable, "-Xmx512m", "-cp", classpath]
        for module in CASES:
            check_case(java_tools, scratch, args.corpus, args.edited_directory, module)


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
        raise SystemExit(f"PlusCal fair-loop controls failed: {error}") from error
