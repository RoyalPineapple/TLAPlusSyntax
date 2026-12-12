#!/usr/bin/env python3
"""Check PlusCal macros and selected corpus edits with the pinned reference tools."""

import argparse
from hashlib import sha256
import os
from pathlib import Path
import re
import shutil
import subprocess
from tempfile import TemporaryDirectory


FIXTURES = Path(__file__).resolve().parent
CORPUS_TOOLS = FIXTURES.parents[2] / "ExamplesCorpus"
JAR_DIGEST = "936a262061c914694dfd669a543be24573c45d5aa0ff20a8b96b23d01e050e88"
OUTSIDE_COMMENT = re.compile(rb'\(\*|\\\*[^\r\n]*|"(?:[^"\\\r\n]|\\[^\r\n])*"')
INSIDE_COMMENT = re.compile(rb"\(\*|\*\)|--(?:fair[ \t]+)?algorithm[ \t]+")
TRANSLATION_MARKER = re.compile(
    rb"^[ \t]*\\\*+[ \t]+(BEGIN|END)[ \t]+TRANSLATION\b[^\r\n]*", re.MULTILINE
)

CORPUS_CASES = {
    "Consensus": (
        "byzpaxos/Consensus.tla",
        "5b877e93b31c982e80b1443127bc2c50c090d7f8d729d468f3b42849315205bf",
        (b"when chosen = {};", b"when (chosen = {});"),
        (b"Next == /\\ chosen = {}", b"Next == /\\ (chosen = {})"),
    ),
    "AddTwo": (
        "LearnProofs/AddTwo.tla",
        "b8f26df9d64dee325c05245956f170eaa7aa5b61dc54f1354a139c1f7578103a",
        (b"x := x + 2\n", b"x := (x + 2)\n"),
        (b"x' = x + 2", b"x' = (x + 2)"),
    ),
    "FindHighest": (
        "LearnProofs/FindHighest.tla",
        "2236ae6e1547246c7539c96368ed8b2707243e2c215cbc48b981bc6896eee1bc",
        (b"i := i + 1;", b"i := (i + 1);"),
        (b"i' = i + 1", b"i' = (i + 1)"),
    ),
}


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def algorithm_comment(source):
    """Find the full outer block comment carrying the standalone directive."""
    cursor = 0
    algorithms = []
    while opening := OUTSIDE_COMMENT.search(source, cursor):
        cursor = opening.end()
        if opening[0] != b"(*":
            continue

        depth = 1
        markers = 0
        for token in INSIDE_COMMENT.finditer(source, cursor):
            if token[0] == b"(*":
                depth += 1
            elif token[0] == b"*)":
                depth -= 1
                if depth == 0:
                    cursor = token.end()
                    require(markers <= 1, "Multiple directives in the same PlusCal comment")
                    if markers:
                        algorithms.append((opening.start(), cursor))
                    break
            elif depth == 1:
                line_start = max(cursor, source.rfind(b"\n", cursor, token.start()) + 1)
                if not source[line_start:token.start()].strip(b" \t*"):
                    markers += 1
        else:
            raise RuntimeError("Unclosed outer block comment")

    require(len(algorithms) == 1, "Expected one PlusCal directive in a closed outer comment")
    return algorithms[0]


def translation_block(source, comment_end):
    markers = list(TRANSLATION_MARKER.finditer(source, comment_end))
    require([marker[1] for marker in markers] == [b"BEGIN", b"END"],
            "Expected one complete translation after the algorithm comment")
    begin, end = markers
    require(source[begin.end():end.start()].strip(), "Empty translation block")
    return source[begin.start():end.end()]


def run(java, directory, entry_point, *arguments):
    return subprocess.run(
        [java[0], f"-Djava.io.tmpdir={directory}", *java[1:], entry_point, *arguments],
        cwd=directory, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace", timeout=30,
    )


def verify_accepted(java, directory, name, source, expected_translation=()):
    directory.mkdir()
    copy = directory / name
    copy.write_bytes(source)
    translate = run(java, directory, "pcal.trans", "-nocfg", "-unixEOL", name)
    require(translate.returncode == 0 and "Translation completed." in translate.stdout
            and f"New file {name} written." in translate.stdout, translate.stdout)

    translated = copy.read_bytes()
    original_start, original_end = algorithm_comment(source)
    new_start, new_end = algorithm_comment(translated)
    require(translated[new_start:new_end] == source[original_start:original_end],
            f"{name} translation changed its physical algorithm comment")
    block = translation_block(translated, new_end)
    for fragment in expected_translation:
        require(fragment in block, f"{name} translation is missing {fragment!r}")

    sany = run(java, directory, "tla2sany.SANY", name)
    require(sany.returncode == 0
            and f"Semantic processing of module {copy.stem}" in sany.stdout.splitlines()
            and "Errors:" not in sany.stdout and "***Parse Error***" not in sany.stdout, sany.stdout)
    print(f"{directory.name} passed translation, comment preservation and SANY")
    return block


def check_fixtures(java, scratch):
    positive = {
        "MacroDeclarations": (b"x' = <<x + 1, 0>>[1]", b"y' = x'"),
        "MacroGuardsAndWith": (b"x < 2", b"x < 3", b"1 > 0", b"step == 1", rb"\E next \in {x + step}"),
    }
    for fixture, fragments in positive.items():
        source = FIXTURES / f"{fixture}.tla"
        original = source.read_bytes()
        verify_accepted(java, scratch / fixture, source.name, original, fragments)
        require(source.read_bytes() == original, f"{source.name} fixture changed")

    negative = {
        "MacroMissingParameterComma": (
            b"target value", b"target, value", 'Expected "," but found "value"',
        ),
        "MacroCallMissingArgument": (b"Put(x, )", b"Put(x, 1)", "Empty argument in call statement"),
        "MacroWrongArity": (b"Put(x)", b"Put(x, 1)", "Macro Put called with wrong number of arguments"),
        "MacroWithMissingExpression": (
            rb"next \in )", rb"next \in {target + n})", "Empty with expression",
        ),
    }
    for fixture, (broken, repaired, diagnostic) in negative.items():
        source = FIXTURES / f"{fixture}.tla"
        original = source.read_bytes()
        directory = scratch / fixture
        directory.mkdir()
        copy = directory / source.name
        copy.write_bytes(original)
        translate = run(java, directory, "pcal.trans", "-nocfg", "-unixEOL", source.name)
        require(translate.returncode == 255 and diagnostic in translate.stdout, translate.stdout)
        require(copy.read_bytes() == original and not TRANSLATION_MARKER.search(original),
                f"{fixture} rejection changed its input or produced a translation")
        print(f"{fixture} received the expected diagnostic ({diagnostic})")
        require(original.count(broken) == 1, f"{fixture} repair is ambiguous")
        verify_accepted(java, scratch / f"{fixture}-repaired", source.name, original.replace(broken, repaired))
        require(source.read_bytes() == original, f"{source.name} fixture changed")


def check_corpus_case(java, scratch, corpus, module, edited=None):
    relative, digest, (before, after), (old_action, new_action) = CORPUS_CASES[module]
    source = corpus / "specifications" / relative
    original = source.read_bytes()
    require(sha256(original).hexdigest() == digest, f"Expected the pinned Examples input at {source}")
    start, end = algorithm_comment(original)
    stale = translation_block(original, end)
    if edited is not None:
        edited_bytes = edited.read_bytes()
        comment = original[start:end]
        require(comment.count(before) == 1, f"{source.name} edit is ambiguous")
        require(edited_bytes == original[:start] + comment.replace(before, after) + original[end:],
                f"{edited} must contain exactly the grouped expression and retain all other bytes")

    verify_accepted(java, scratch / f"{module}-original", source.name, original, (old_action,))
    if edited is not None:
        refreshed = verify_accepted(java, scratch / f"{module}-edited", source.name, edited_bytes, (new_action,))
        require(refreshed != stale, f"{module} retained its stale translation after retranslation")
        require(edited.read_bytes() == edited_bytes, f"{edited} input changed")
    if module == "Consensus":
        config = source.with_suffix(".cfg").read_bytes()
        require(sha256(config).hexdigest() == "b565780a83d15ee93ae45529170484cefe56d948318b25389c68b5442fd0a34c",
                "Expected the pinned Consensus.cfg")
        for variant in (["original", "edited"] if edited is not None else ["original"]):
            directory = scratch / f"{module}-{variant}"
            (directory / "Consensus.cfg").write_bytes(config)
            tlc = run(java, directory, "tlc2.TLC", "-workers", "1", "-cleanup", "Consensus")
            require(tlc.returncode == 0 and "Model checking completed. No error has been found." in tlc.stdout
                    and "4 states generated, 4 distinct states found, 0 states left on queue." in tlc.stdout,
                    tlc.stdout)
            print(f"{module}-{variant} passed the supplied TLC model with four distinct states")
    require(source.read_bytes() == original, f"{source} input changed")


def verify_library(directory, manifest):
    for line in (CORPUS_TOOLS / manifest).read_text(encoding="ascii").splitlines():
        expected, file = line.split()
        module = directory / file
        require(sha256(module.read_bytes()).hexdigest() == expected, f"Unexpected library bytes at {module}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--jar", required=True, type=Path, help="Official v1.7.4 tla2tools.jar")
    parser.add_argument("--java", default="java", help="Java executable path or name on PATH")
    parser.add_argument("--corpus", type=Path, help="Pinned tlaplus/Examples checkout")
    parser.add_argument("--edited", type=Path, help="Edited Consensus.tla copy with stale translation")
    parser.add_argument("--edited-learn-proofs", type=Path, metavar="DIRECTORY",
                        help="Directory with edited AddTwo.tla and FindHighest.tla copies")
    parser.add_argument("--tlaps-library", type=Path, help="TLAPS library, default tlapm/library beside the JAR")
    parser.add_argument("--community-modules", type=Path, help="CommunityModules, default community beside the JAR")
    args = parser.parse_args()
    if args.corpus is None and (args.edited is not None or args.edited_learn_proofs is not None):
        parser.error("--edited and --edited-learn-proofs require --corpus")

    jar = args.jar.resolve()
    require(sha256(jar.read_bytes()).hexdigest() == JAR_DIGEST, "Expected the official v1.7.4 tla2tools.jar")
    java = shutil.which(args.java)
    require(java is not None, f"Java executable not found: {args.java}")
    executable = str(Path(java).resolve())
    with TemporaryDirectory(prefix="pluscal-macros-") as temporary:
        scratch = Path(temporary)
        check_fixtures([executable, "-cp", str(jar)], scratch)
        if args.corpus is not None:
            community = (args.community_modules or jar.parent / "community").resolve()
            tlaps = (args.tlaps_library or jar.parent / "tlapm/library").resolve()
            verify_library(community, "Community.sha256")
            verify_library(tlaps, "TLAPS.sha256")
            classpath = os.pathsep.join(map(str, (jar, community, tlaps)))
            java_tools = [executable, "-cp", classpath]
            check_corpus_case(java_tools, scratch, args.corpus, "Consensus", args.edited)
            if args.edited_learn_proofs is not None:
                for module in ("AddTwo", "FindHighest"):
                    edited = args.edited_learn_proofs / f"{module}.tla"
                    check_corpus_case(java_tools, scratch, args.corpus, module, edited)


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
        raise SystemExit(f"PlusCal macro controls failed: {error}") from error
