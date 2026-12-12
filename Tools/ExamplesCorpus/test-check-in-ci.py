"""Exercise the CI driver with fake Swift, corpus and reference tools."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory


ROOT = Path(__file__).resolve().parent
CONTROLS = [
    "Macros", "Processes", "FairLoops", "Conditionals", "Choices", "FairProcesses",
    "PreviousValue", "ControlTransfer", "StatementBodies", "PStyle", "PProcesses",
]
MOCK = r'''
import json
import os
from pathlib import Path
import sys
import time

entry = Path(sys.argv[0]).name
args = sys.argv[1:]
if entry == "swift":
    if args[0] == "build":
        entry = "bin-path" if "--show-bin-path" in args else "build"
    else:
        entry = Path(args[0]).name
elif entry == "ExamplesCorpus":
    entry = "edits" if "--document-edits" in args else "strict"
elif entry == "DocumentCorpus":
    entry = "self-check" if args == ["--self-check"] else "documents"
elif entry == "python3":
    entry = Path(args[0]).parent.name
    edits = (args[args.index("--edited-directory") + 1] if "--edited-directory" in args
             else Path(args[args.index("--edited") + 1]).parent)
    assert len(list(Path(edits).glob("*.tla"))) == 35

with Path(os.environ["FAKE_CALLS"]).open("a") as log:
    log.write(json.dumps([entry, args]) + "\n")
if entry == os.environ.get("FAKE_FAIL"):
    print(f"failing {entry}", file=sys.stderr)
    raise SystemExit(37)
if entry in {"strict", "edits"} and os.environ.get("FAKE_BARRIER") == "1":
    directory = Path(os.environ["FAKE_BIN"])
    (directory / f"{entry}.ready").touch()
    peer = directory / ("strict.ready" if entry == "edits" else "edits.ready")
    deadline = time.monotonic() + 4
    while not peer.exists() and time.monotonic() < deadline:
        time.sleep(0.01)
    assert peer.exists(), "The other lane did not overlap."

if entry == "bin-path":
    print(os.environ["FAKE_BIN"])
elif entry == "edits":
    print("different" if os.environ.get("FAKE_FAIL") == "diff" else "document verdict")
elif entry == "PlusCalSequenceControl":
    Path(args[1]).write_text(f"Edited {args[0]}\n")
else:
    print(entry)
'''


def scenario(failure="", standalone=False, omit=""):
    with TemporaryDirectory(prefix="fake-corpus-ci-") as temp:
        site = Path(temp)
        tool_dir = site / "Tools/ExamplesCorpus"
        tool_dir.mkdir(parents=True)
        for script in ("check-in-ci.sh", "check-pluscal-edits.sh"):
            shutil.copy2(ROOT / script, tool_dir / script)
        (tool_dir / "DocumentEdits.tsv").write_text("document verdict\n")
        fake_bin = site / "fake"
        fake_bin.mkdir()
        for name in ("swift", "python3", "ExamplesCorpus", "DocumentCorpus", "PlusCalCorpus", "PlusCalSequenceControl"):
            if name == omit:
                continue
            program = fake_bin / name
            program.write_text(f"#!{sys.executable}\n" + MOCK)
            program.chmod(0o700)

        calls = site / "calls.jsonl"
        summary = site / "summary.txt"
        environment = dict(
            os.environ, PATH=f"{fake_bin}{os.pathsep}{os.environ['PATH']}",
            FAKE_BIN=str(fake_bin), FAKE_CALLS=str(calls), FAKE_FAIL=failure,
            FAKE_BARRIER=str(int(not failure and not standalone)), GITHUB_STEP_SUMMARY=str(summary),
        )
        script = tool_dir / ("check-pluscal-edits.sh" if standalone else "check-in-ci.sh")
        result = subprocess.run(
            ["bash", str(script), *(str(site / path) for path in ("corpus", "jar", "java", "extra", "community", "tlaps"))],
            cwd=site, env=environment, text=True, capture_output=True, timeout=45,
        )
        commands = [json.loads(line) for line in calls.read_text().splitlines()]
        names = [entry for entry, _ in commands]
        if failure or omit:
            assert result.returncode != 0, (failure, omit, result)
            if failure == "build" or omit:
                assert "strict" not in names and "edits" not in names
            else:
                assert "strict" in names and "edits" in names
                assert "exit 0" in result.stdout, result.stdout
                assert "exit 1" in result.stdout or "exit 37" in result.stdout, result.stdout
                if failure == "check.swift":
                    assert "projects.swift" not in names and "PProcesses" in names
                if failure == "diff":
                    assert "self-check" not in names and "projects.swift" in names
                if failure == "Macros":
                    assert "PProcesses" not in names and "projects.swift" in names
            print(f"failed closed: {failure or f'missing {omit}'}")
            return

        assert result.returncode == 0, result
        assert names.count("build") == 1 and names.count("bin-path") == 1
        assert "--product" in commands[0][1] if standalone else "--product" not in commands[0][1]
        assert names.count("PlusCalSequenceControl") == 35, names
        assert [name for name in names if name in CONTROLS] == CONTROLS
        if not standalone:
            assert all(names.count(name) == 1 for name in (
                "strict", "edits", "self-check", "documents", "PlusCalCorpus",
                "check.swift", "projects.swift", "check-documents.swift", "check-examples.swift",
            )), names
            assert summary.read_text() == "check.swift\nprojects.swift\ncheck-documents.swift\n"
            strict = next(args for name, args in commands if name == "strict")
            assert strict[strict.index("--jobs") + 1] == "3"
            assert all("--jobs" not in args for name, args in commands if name == "edits")
            print("both parallel lanes ran; all 35 edits, 11 reference checks and summaries retained")
        else:
            print("standalone PlusCal path retained its build and all controls")


scenario()
scenario(standalone=True)
scenario("build")
scenario(omit="PlusCalCorpus")
scenario("strict")
scenario("check.swift")
scenario("diff")
scenario("Macros")
