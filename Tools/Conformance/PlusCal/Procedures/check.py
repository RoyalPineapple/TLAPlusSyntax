#!/usr/bin/env python3
"""Verify C-style and P-style procedure declarations, calls and returns."""

import argparse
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


C_FRAGMENTS = (
    b"amount = 0",
    b"pair = <<0, 0>>",
    b"delta' = 1",
    b"amount' = 1 + 1",
    b"pair' = <<0, 1>>",
    b"value' = amount + pair[1] + delta",
    b'procedure |->  "Increment"',
    b"pc' = Head(stack).pc",
    b"stack' = Tail(stack)",
)
P_FRAGMENTS = (
    b"item = [value |-> 0]",
    b"bonus' = 1",
    b"item' = [value |-> 3]",
    b'procedure |->  "Leaf"',
    b"pc        |->  Head(stack).pc",
    rb"\o Tail(stack)",
    b'procedure |->  "Relay"',
    b'pc        |->  "Done"',
    b"pc' = Head(stack).pc",
    b"stack' = Tail(stack)",
)
C_CALL = b"call Increment(1 + 1, <<0, 1>>);"
C_IF = b"if (value = 3) { goto Done; }; else { assert FALSE; };"
P_MERGED_RETURN = b"call Leaf([value |-> 3]);\n  return;"
P_MERGED_GOTO = b"call Relay();\n  goto Done;"


def mutate(source, before, after):
    reference.require(source.count(before) == 1, f"Expected one anchor {before!r}")
    return source.replace(before, after)


def check_rejections(java, scratch, name, source, fragments, mutations):
    for case, before, after, phase, diagnostic in mutations:
        rejected_source = mutate(source, before, after)
        directory = scratch / case
        directory.mkdir()
        copy = directory / name
        copy.write_bytes(rejected_source)
        rejected = reference.run(java, directory, "pcal.trans", "-nocfg", "-unixEOL", name)
        parsed = "Parsing completed." in rejected.stdout
        reference.require(rejected.returncode == 255 and diagnostic in rejected.stdout
                          and parsed == (phase == "semantic"), rejected.stdout)
        reference.require(copy.read_bytes() == rejected_source
                          and not reference.TRANSLATION_MARKER.search(rejected_source),
                          f"{case} rejection changed its input or produced a translation")
        print(f"{case} received the expected {phase} diagnostic ({diagnostic})")
        repaired = mutate(rejected_source, after, before)
        reference.verify_accepted(java, scratch / f"{case}-repaired", name, repaired, fragments)


def check_c(java, scratch):
    fixture = CONTROLS / "CProcedureCall.tla"
    original = fixture.read_bytes()
    directory = scratch / fixture.stem
    fragments = (*C_FRAGMENTS, b'pc        |->  "After"', b"/\\ IF value = 3\n")
    reference.verify_accepted(java, directory, fixture.name, original, fragments)

    config = fixture.with_suffix(".cfg")
    configuration = config.read_bytes()
    (directory / config.name).write_bytes(configuration)
    tlc = reference.run(java, directory, "tlc2.TLC", "-workers", "1", "-config", config.name, fixture.stem)
    reference.require(tlc.returncode == 0 and "Model checking completed. No error has been found." in tlc.stdout
                      and "5 states generated, 4 distinct states found, 0 states left on queue." in tlc.stdout
                      and "The depth of the complete state graph search is 4." in tlc.stdout, tlc.stdout)
    print(f"{fixture.stem} passed TLC with 4 distinct states at depth 4")
    reference.require(config.read_bytes() == configuration, f"{config.name} fixture changed")

    reference.verify_accepted(java, scratch / "CElseWithoutSeparator", fixture.name,
                              mutate(original, b"}; else", b"} else"), fragments)
    trailing = mutate(original, C_CALL + b"\nAfter:\n  " + C_IF, C_CALL[:-1])
    reference.verify_accepted(java, scratch / "CFinalCallWithoutSeparator", fixture.name, trailing,
                              (*C_FRAGMENTS, b'pc        |->  "Done"'))

    check_rejections(java, scratch, fixture.name, original, fragments, (
        ("MembershipParameter", b"amount = 0", rb"amount \in {0}", "syntax", r'Expected "," but found "\in"'),
        ("ReturnWithValue", b"return;", b"return 1;", "syntax", 'Expected ";" but found "1"'),
        ("EmptyCallArgument", C_CALL, b"call Increment(1 + 1, <<0, 1>>,);",
         "syntax", "Empty argument in call statement"),
        ("WrongArity", C_CALL, b"call Increment(1 + 1);",
         "semantic", "Procedure Increment called with wrong number of arguments"),
        ("ReturnOutsideProcedure", C_IF, b"return;\n  \\* Outside the procedure.",
         "semantic", "statement not in procedure"),
    ))
    reference.require(fixture.read_bytes() == original, f"{fixture.name} fixture changed")


def check_p(java, scratch):
    fixture = CONTROLS / "PProcedureCall.tla"
    original = fixture.read_bytes()
    reference.verify_accepted(java, scratch / fixture.stem, fixture.name, original, P_FRAGMENTS)
    reference.verify_accepted(java, scratch / "PFinalCallWithoutSeparator", fixture.name,
                              mutate(original, P_MERGED_GOTO, b"call Relay()"), P_FRAGMENTS)
    check_rejections(java, scratch, fixture.name, original, P_FRAGMENTS, (
        ("MembershipLocal", b"bonus = 1", rb"bonus \in {1}", "syntax", r'Expected ";" but found "\in"'),
        ("MispairedProcedureClose", b"end procedure;", b"end process;",
         "syntax", 'Expected "procedure" but found "process"'),
        ("MissingCallReturnSeparator", P_MERGED_RETURN, b"call Leaf([value |-> 3])\n  return;",
         "syntax", "Missing `;' before"),
        ("MissingCallGotoSeparator", P_MERGED_GOTO, b"call Relay()\n  goto Done;", "syntax", "Missing `;' before"),
        ("UnknownProcedure", P_MERGED_GOTO, b"call Missing();\n  goto Done;",
         "semantic", "Call of non-existent procedure Missing"),
    ))
    reference.require(fixture.read_bytes() == original, f"{fixture.name} fixture changed")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--java", default="java", help="Java executable path or name on PATH")
    parser.add_argument("--jar", required=True, type=Path, help="Official v1.7.4 tla2tools.jar")
    args = parser.parse_args()
    jar = args.jar.resolve()
    pinned.read_pinned(jar, reference.JAR_DIGEST)
    java = shutil.which(args.java)
    reference.require(java is not None, f"Java executable not found: {args.java}")
    tools = [str(Path(java).resolve()), "-Xmx512m", "-cp", str(jar)]
    with TemporaryDirectory(prefix="pluscal-procedures-") as temporary:
        scratch = Path(temporary)
        check_c(tools, scratch)
        check_p(tools, scratch)


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
        raise SystemExit(f"PlusCal procedure controls failed: {error}") from error
