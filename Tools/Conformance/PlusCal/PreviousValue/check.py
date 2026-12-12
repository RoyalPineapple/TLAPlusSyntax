#!/usr/bin/env python3
"""Check PlusCal previous-value contexts and the exact ChangRoberts edit."""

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


SOURCE_DIGEST = "867fa5151013b9999f4f0337e813a48255840ff438a5d0498524ea313ed83937"
MODEL_FILES = {
    "MCChangRoberts.tla": "5005fd1f2e674a146399044de17c89c268c79b2bcc1f08297f878f2adad96614",
    "MCChangRoberts.cfg": "225c5006ca95dfb375285d06e1812ec82229f3a2acff9cb6942f0688a11a93ef",
}
ORIGINAL_RHS = rb"msgs[succ(self)] := @ \cup {Id[self]}"
EDITED_RHS = rb"msgs[succ(self)] := (@ \cup {Id[self]})"
ORIGINAL_ACTION = rb"msgs' = [msgs EXCEPT ![succ(self)] = @ \cup {Id[self]}]"
EDITED_ACTION = rb"msgs' = [msgs EXCEPT ![succ(self)] = (@ \cup {Id[self]})]"


def replace_once(data, before, after):
    reference.require(data.count(before) == 1, f"Expected one edit anchor {before!r}")
    return data.replace(before, after)


def check_contexts(java, scratch):
    fixture = CONTROLS / "PreviousValueContexts.tla"
    original = fixture.read_bytes()
    indexed_action = b"values' = [values EXCEPT ![1] = @ + 1]"
    reference.verify_accepted(java, scratch / "IndexedAssignment", fixture.name, original, (indexed_action,))
    nested_update = replace_once(original, b"seen := seen + 1", b"seen := [values EXCEPT ![1] = @ + 2][1]")
    reference.verify_accepted(java, scratch / "ExplicitExcept", fixture.name, nested_update,
                              (b"EXCEPT ![1] = @ + 2",))
    macro = replace_once(original, b"  {\n    Loop:", b"  macro Put(v) { values[1] := v }\n  {\n    Loop:")
    macro = replace_once(macro, b"values[1] := @ + 1;", b"Put(@ + 1);")
    reference.verify_accepted(java, scratch / "MacroExpansion", fixture.name, macro, (indexed_action,))

    invalid_contexts = (
        ("VariableInitializer", b"seen = 0", b"seen = @"),
        ("LoopCondition", b"while (seen < 1)", b"while (@ < 1)"),
        ("Assertion", b"assert values[1] >= 0", b"assert @ >= 0"),
        ("PlainAssignment", b"seen := seen + 1", b"seen := @ + 1"),
        ("AssignmentIndex", b"values[1] := @ + 1", b"values[@] := 1"),
        ("WithDomain", b"assert values[1] >= 0", b"with (v = @) { assert v >= 0 }"),
        ("StandaloneTLA", b"\n====\n", b"\nOutside == @\n====\n"),
    )
    for case, before, after in invalid_contexts:
        mutated = replace_once(original, before, after)
        directory = scratch / case
        directory.mkdir()
        copy = directory / fixture.name
        copy.write_bytes(mutated)
        translator = reference.run(java, directory, "pcal.trans", "-nocfg", "-unixEOL", fixture.name)
        reference.require(translator.returncode == 0 and "Translation completed." in translator.stdout
                          and f"New file {fixture.name} written." in translator.stdout, translator.stdout)
        translated = copy.read_bytes()
        old_start, old_end = reference.algorithm_comment(mutated)
        new_start, new_end = reference.algorithm_comment(translated)
        reference.require(translated[new_start:new_end] == mutated[old_start:old_end],
                          f"{case} translation changed its algorithm comment")
        reference.translation_block(translated, new_end)
        sany = reference.run(java, directory, "tla2sany.SANY", fixture.name)
        reference.require(f"Semantic processing of module {fixture.stem}" in sany.stdout.splitlines()
                          and "Errors:" in sany.stdout and "***Parse Error***" not in sany.stdout
                          and "@ used where its meaning is not defined." in sany.stdout, sany.stdout)
        print(f"{case} translated; SANY diagnosed an unbound @ (exit {sany.returncode})")
    reference.require(fixture.read_bytes() == original, f"{fixture.name} changed during reference checks")


def check_model(java, directory, model_files):
    for name, data in model_files.items():
        (directory / name).write_bytes(data)
    tlc = reference.run(java, directory, "tlc2.TLC", "-workers", "1", "-config", "MCChangRoberts.cfg", "MCChangRoberts")
    reference.require(tlc.returncode == 0 and "Model checking completed. No error has been found." in tlc.stdout
                      and "227 states generated, 137 distinct states found, 0 states left on queue." in tlc.stdout
                      and "The depth of the complete state graph search is 10." in tlc.stdout, tlc.stdout)
    print(f"{directory.name} passed MCChangRoberts with 137 distinct states at depth 10")


def check_chang_roberts(java, scratch, corpus, edited_directory):
    directory = corpus / "specifications" / "chang_roberts"
    source = directory / "ChangRoberts.tla"
    edit = edited_directory / source.name
    original = pinned.read_pinned(source, SOURCE_DIGEST)
    changed = edit.read_bytes()
    model_files = {name: pinned.read_pinned(directory / name, digest) for name, digest in MODEL_FILES.items()}
    start, end = reference.algorithm_comment(original)
    expected = original[:start] + replace_once(original[start:end], ORIGINAL_RHS, EDITED_RHS) + original[end:]
    reference.require(changed == expected, f"{edit} must group only the previous-value assignment RHS")
    stale = reference.translation_block(original, end)
    for variant, data, action in (("original", original, ORIGINAL_ACTION), ("edited", changed, EDITED_ACTION)):
        target = scratch / f"ChangRoberts-{variant}"
        block = reference.verify_accepted(java, target, source.name, data,
                                          (action, rb"EXCEPT ![self] = @ \ {id}", b"WF_vars(node(self))"))
        if variant == "edited":
            reference.require(block != stale and ORIGINAL_ACTION not in block,
                              "ChangRoberts retained the original translation for the edited assignment")
        check_model(java, target, model_files)
    reference.require(source.read_bytes() == original and edit.read_bytes() == changed,
                      "The corpus or edited ChangRoberts input changed during reference checks")
    for name, data in model_files.items():
        reference.require((directory / name).read_bytes() == data, f"{name} changed during reference checks")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--java", default="java", help="Java executable path or name on PATH")
    parser.add_argument("--jar", required=True, type=Path, help="Official v1.7.4 tla2tools.jar")
    parser.add_argument("--corpus", required=True, type=Path, help="Pinned tlaplus/Examples checkout")
    parser.add_argument("--edited-directory", required=True, type=Path, help="Directory with edited ChangRoberts.tla")
    parser.add_argument("--tlaps-library", type=Path, help="Optional TLAPS library")
    parser.add_argument("--community-modules", type=Path, help="Optional CommunityModules library")
    parser.add_argument("--extra-library", type=Path, help="Optional directory containing the pinned SequencesExtTheorems.tla")
    args = parser.parse_args()

    jar = args.jar.resolve()
    pinned.read_pinned(jar, reference.JAR_DIGEST)
    java = shutil.which(args.java)
    reference.require(java is not None, f"Java executable not found: {args.java}")
    classpath = [jar]
    for library, manifest in ((args.tlaps_library, "TLAPS.sha256"), (args.community_modules, "Community.sha256")):
        if library is not None:
            directory = library.resolve()
            reference.verify_library(directory, manifest)
            classpath.append(directory)
    with TemporaryDirectory(prefix="pluscal-previous-value-") as temporary:
        scratch = Path(temporary)
        if args.extra_library is not None:
            extra = scratch / "extra-library"
            pinned.stage_extra_library(args.extra_library, extra)
            classpath.append(extra)
        tools = [str(Path(java).resolve()), "-Xmx512m", "-cp", os.pathsep.join(map(str, classpath))]
        check_contexts(tools, scratch)
        check_chang_roberts(tools, scratch, args.corpus, args.edited_directory)


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
        raise SystemExit(f"PlusCal previous-value controls failed: {error}") from error
