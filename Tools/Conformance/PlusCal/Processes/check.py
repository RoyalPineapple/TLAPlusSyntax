#!/usr/bin/env python3
"""Check C-style PlusCal processes and two pinned TeachingConcurrency edits."""

import argparse
from hashlib import sha256
import os
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory


FIXTURES = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
sys.path.insert(0, str(FIXTURES.parent))
from Macros import check as reference


CASES = {
    "Simple": (
        "dd859866e8be0ee36b0005b0393becd788fe51aae7ebcd7deaa14c259a3c0bab",
        (b"a: x[self] := 1 ;", b"a: x[self] := (1) ;"),
        (b"x' = [x EXCEPT ![self] = 1]", b"x' = [x EXCEPT ![self] = (1)]"),
    ),
    "SimpleRegular": (
        "bf3872f04d71f7b80fcb55cecd07bf1b38fac3861fbb3452eb179c593c1bcdb5",
        (b"a1: x[self] := {0,1} ;", b"a1: x[self] := ({0,1}) ;"),
        (b"x' = [x EXCEPT ![self] = {0,1}]", b"x' = [x EXCEPT ![self] = ({0,1})]"),
    ),
}
SIMPLE_CONFIG_DIGEST = "95943595ab1f09d64d8ca3b99222cdc1b8c9ddb626da96a06d68ae5f89bdf751"


def check_fixture(java, scratch):
    fixture = FIXTURES / "ProcessForms.tla"
    original = fixture.read_bytes()
    binding = rb"Workers \in 1..2"
    reference.require(original.count(binding) == 1, "Process-set control anchor is ambiguous")
    reference.verify_accepted(java, scratch / "ProcessForms", fixture.name, original)

    directory = scratch / "EmptyProcessSet"
    directory.mkdir()
    copy = directory / fixture.name
    without_set = original.replace(binding, rb"Workers \in ")
    copy.write_bytes(without_set)
    rejected = reference.run(java, directory, "pcal.trans", "-nocfg", "-unixEOL", fixture.name)
    reference.require(rejected.returncode == 255 and "Empty process id" in rejected.stdout,
                      rejected.stdout)
    reference.require(copy.read_bytes() == without_set and not reference.TRANSLATION_MARKER.search(without_set),
                      "Empty process-set rejection changed its input or produced a translation")
    print("Empty process set received the expected PlusCal syntax diagnostic")

    directory = scratch / "UnresolvedProcessSet"
    directory.mkdir()
    copy = directory / fixture.name
    unresolved_set = original.replace(binding, rb"Workers \in MissingWorkers")
    copy.write_bytes(unresolved_set)
    translation = reference.run(java, directory, "pcal.trans", "-nocfg", "-unixEOL", fixture.name)
    reference.require(translation.returncode == 0 and "Translation completed." in translation.stdout,
                      translation.stdout)
    translated = copy.read_bytes()
    start, end = reference.algorithm_comment(unresolved_set)
    translated_start, translated_end = reference.algorithm_comment(translated)
    reference.require(unresolved_set[start:end] == translated[translated_start:translated_end],
                      "Unresolved process-set translation changed its algorithm comment")
    reference.translation_block(translated, translated_end)
    sany = reference.run(java, directory, "tla2sany.SANY", fixture.name)
    reference.require("Semantic errors:" in sany.stdout and "Unknown operator: `MissingWorkers'." in sany.stdout
                      and "***Parse Error***" not in sany.stdout, sany.stdout)
    print("Unresolved process set received the expected SANY semantic diagnostic")
    reference.require(fixture.read_bytes() == original, "ProcessForms fixture changed")


def check_simple_model(java, directory, config):
    (directory / "Simple.cfg").write_bytes(config)
    tlc = reference.run(java, directory, "tlc2.TLC", "-workers", "1", "-config", "Simple.cfg", "Simple")
    reference.require(tlc.returncode == 0 and "Model checking completed. No error has been found." in tlc.stdout
                      and "1842 states generated, 723 distinct states found, 0 states left on queue." in tlc.stdout
                      and "The depth of the complete state graph search is 11." in tlc.stdout, tlc.stdout)
    print(f"{directory.name} passed TLC with 723 distinct states at depth 11")


def check_corpus(java, scratch, corpus, edited_directory):
    source_directory = corpus / "specifications" / "TeachingConcurrency"
    config = (source_directory / "Simple.cfg").read_bytes()
    reference.require(sha256(config).hexdigest() == SIMPLE_CONFIG_DIGEST, "Expected the pinned Simple.cfg")
    for module, (digest, (before, after), (old_action, new_action)) in CASES.items():
        name = f"{module}.tla"
        source = source_directory / name
        edited = edited_directory / name
        original_bytes = source.read_bytes()
        edited_bytes = edited.read_bytes()
        reference.require(sha256(original_bytes).hexdigest() == digest, f"Expected the pinned Examples input at {source}")
        start, end = reference.algorithm_comment(original_bytes)
        comment = original_bytes[start:end]
        reference.require(comment.count(before) == 1, f"{source.name} edit is ambiguous")
        reference.require(edited_bytes == original_bytes[:start] + comment.replace(before, after) + original_bytes[end:],
                          f"{edited} must contain exactly the grouped expression and retain all other bytes")

        baseline = scratch / f"{module}-original"
        updated = scratch / f"{module}-edited"
        stale = reference.translation_block(original_bytes, end)
        reference.verify_accepted(java, baseline, name, original_bytes, (old_action,))
        refreshed = reference.verify_accepted(java, updated, name, edited_bytes, (new_action,))
        reference.require(refreshed != stale, f"{module} retained its stale translation")
        if module == "Simple":
            check_simple_model(java, baseline, config)
            check_simple_model(java, updated, config)
        reference.require(source.read_bytes() == original_bytes and edited.read_bytes() == edited_bytes,
                          f"{module} input bytes changed")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--jar", required=True, type=Path, help="Official v1.7.4 tla2tools.jar")
    parser.add_argument("--java", default="java", help="Java executable path or name on PATH")
    parser.add_argument("--corpus", required=True, type=Path, help="Pinned tlaplus/Examples checkout")
    parser.add_argument("--edited-directory", required=True, type=Path,
                        help="Directory with edited Simple.tla and SimpleRegular.tla copies")
    parser.add_argument("--tlaps-library", type=Path, help="TLAPS library, default tlapm/library beside the JAR")
    args = parser.parse_args()

    jar = args.jar.resolve()
    reference.require(sha256(jar.read_bytes()).hexdigest() == reference.JAR_DIGEST,
                      "Expected the official v1.7.4 tla2tools.jar")
    java = shutil.which(args.java)
    reference.require(java is not None, f"Java executable not found: {args.java}")
    executable = str(Path(java).resolve())
    tlaps = (args.tlaps_library or jar.parent / "tlapm/library").resolve()
    reference.verify_library(tlaps, "TLAPS.sha256")
    with TemporaryDirectory(prefix="pluscal-processes-") as temporary:
        scratch = Path(temporary)
        check_fixture([executable, "-cp", str(jar)], scratch)
        classpath = os.pathsep.join(map(str, (jar, tlaps)))
        check_corpus([executable, "-Xmx512m", "-cp", classpath], scratch, args.corpus, args.edited_directory)


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
        raise SystemExit(f"PlusCal process controls failed: {error}") from error
