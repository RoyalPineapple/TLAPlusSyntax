"""Exercise the CI driver with fake Swift, corpus and reference tools."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory


ROOT = Path(__file__).resolve().parent
MOCK = r'''
import json
import os
from pathlib import Path
import sys

entry = Path(sys.argv[0]).name
args = sys.argv[1:]
if entry == "swift":
    if args[0] == "build":
        entry = "bin-path" if "--show-bin-path" in args else "build"
    else:
        entry = Path(args[0]).name
elif entry == "ExamplesCorpus":
    entry = "strict"

with Path(os.environ["FAKE_CALLS"]).open("a") as log:
    log.write(json.dumps([entry, args]) + "\n")
if entry == os.environ.get("FAKE_FAIL"):
    print(f"failing {entry}", file=sys.stderr)
    raise SystemExit(37)
if entry == "bin-path":
    print(os.environ["FAKE_BIN"])
else:
    print(entry)
'''


def scenario(failure="", omit=""):
    with TemporaryDirectory(prefix="fake-corpus-ci-") as temp:
        site = Path(temp)
        tool_dir = site / "Tools/ExamplesCorpus"
        tool_dir.mkdir(parents=True)
        shutil.copy2(ROOT / "check-in-ci.sh", tool_dir / "check-in-ci.sh")
        fake_bin = site / "fake"
        fake_bin.mkdir()
        for name in ("swift", "ExamplesCorpus"):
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
            GITHUB_STEP_SUMMARY=str(summary),
        )
        result = subprocess.run(
            ["bash", str(tool_dir / "check-in-ci.sh"),
             *(str(site / path) for path in ("corpus", "jar", "java", "extra", "community", "tlaps"))],
            cwd=site, env=environment, text=True, capture_output=True, timeout=45,
        )
        commands = [json.loads(line) for line in calls.read_text().splitlines()]
        names = [entry for entry, _ in commands]
        if failure or omit:
            assert result.returncode != 0, (failure, omit, result)
            if failure == "build" or omit:
                assert "strict" not in names
            if failure == "strict":
                assert "check.swift" not in names and "projects.swift" not in names, names
            if failure == "check.swift":
                assert "projects.swift" not in names, names
            print(f"failed closed: {failure or f'missing {omit}'}")
            return

        assert result.returncode == 0, result
        assert names.count("build") == 1 and names.count("bin-path") == 1
        assert all(names.count(name) == 1 for name in ("strict", "check.swift", "projects.swift")), names
        assert summary.read_text() == "check.swift\nprojects.swift\n"
        strict = next(args for name, args in commands if name == "strict")
        assert strict[strict.index("--jobs") + 1] == "3"
        print("strict corpus, checks and summaries ran")


scenario()
scenario("build")
scenario(omit="ExamplesCorpus")
scenario("strict")
scenario("check.swift")
scenario("projects.swift")
