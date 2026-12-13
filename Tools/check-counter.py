#!/usr/bin/env python3
"""Check the external Swift client using the official v1.7.4 TLA+ tools."""
import argparse
from hashlib import sha256
import json
from pathlib import Path
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
JAR_DIGEST = "936a262061c914694dfd669a543be24573c45d5aa0ff20a8b96b23d01e050e88"


def require(condition, reason):
    if not condition:
        raise RuntimeError(reason)


def run(directory, label, cmd, expected=0, *, timeout=120):
    p = subprocess.run(cmd, cwd=directory, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=timeout)
    (directory / (label + ".log")).write_bytes(p.stdout)
    (directory / (label + ".json")).write_text(json.dumps({"command": cmd, "exit": p.returncode}))
    require(p.returncode == expected, f"{label} exited {p.returncode}, expected {expected} in {directory}")
    return p.stdout.decode()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("jar", type=Path)
    parser.add_argument("--java", default="java")
    args = parser.parse_args()
    jar = args.jar.resolve()
    require(sha256(jar.read_bytes()).hexdigest() == JAR_DIGEST, "Expected official v1.7.4 tla2tools.jar")
    (ROOT / ".build").mkdir(exist_ok=True)
    evidence = Path(tempfile.mkdtemp(prefix="counter-", dir=ROOT / ".build"))
    print(f"Inputs and logs: {evidence}", flush=True)
    java = [args.java, "-Xmx512m", "-XX:+UseParallelGC", "-cp", str(jar)]
    run(evidence, "java", [args.java, "-version"])
    run(evidence, "swift", ["swift", "--version"])
    package = ["swift", "build", "--package-path", str(ROOT / "Examples/Counter"), "-c", "release"]
    run(evidence, "build", package, timeout=300)
    exe = str(Path(run(evidence, "bin", package + ["--show-bin-path"]).splitlines()[-1]) / "Counter")
    original = run(evidence, "baseline-output", [exe])
    edited = run(evidence, "edited-output", [exe, "--change-guard"])
    require(original.count("count < 3") == 1 and edited == original.replace("count < 3", "count < 4"),
            "The guard must be the sole edit")
    reader_package = ["swift", "build", "--package-path", str(ROOT / "Examples/Reader"), "-c", "release"]
    run(evidence, "reader-build", reader_package, timeout=300)
    reader = Path(run(evidence, "reader-bin", reader_package + ["--show-bin-path"]).splitlines()[-1]) / "Reader"
    reader_input = evidence / "baseline-output.log"
    outputs = [evidence / mode / "Counter.tla" for mode in ("reader", "reader-mutation")]
    for path in outputs:
        path.parent.mkdir()
    run(evidence, "reader-output", list(map(str, [reader, reader_input, *outputs])))
    for mode, source, status, message, states in [
        ("baseline", original, 0, "Model checking completed. No error has been found.", 4),
        ("mutation", edited, 12, "Error: Invariant TypeOK is violated.", 5),
        ("deadlock", original, 11, "Error: Deadlock reached.", 4),
        ("reader", original, 0, "Model checking completed. No error has been found.", 4),
        ("reader-mutation", edited, 12, "Error: Invariant TypeOK is violated.", 5),
    ]:
        directory = evidence / mode
        model = directory / "Counter.tla"
        if model in outputs:
            require(model.read_bytes() == source.encode(), f"Unexpected reader output in {model}")
        else:
            directory.mkdir()
            model.write_text(source)
        cfg = "INIT Init\nNEXT Next\nINVARIANT TypeOK\nCHECK_DEADLOCK "
        cfg += "TRUE\n" if mode == "deadlock" else "FALSE\n"
        (directory / "Counter.cfg").write_text(cfg)
        files = [jar, model, directory / "Counter.cfg", Path(exe)]
        if model in outputs:
            files.extend([reader, reader_input])
        (directory / "inputs.json").write_text(json.dumps({
            str(f): sha256(f.read_bytes()).hexdigest() for f in files
        }, indent=2))
        sany = run(directory, "sany", java + ["tla2sany.SANY", "Counter.tla"])
        require("Semantic processing of module Counter" in sany and "error" not in sany.lower(), sany)
        tlc = run(directory, "tlc", java + ["tlc2.TLC", "-workers", "1", "-config", "Counter.cfg", "Counter"], status)
        require(message in tlc and f"{states} distinct states found, 0 states left on queue" in tlc, tlc)
        if status:
            trace = re.findall(r"^count = (\d+)$", tlc, re.MULTILINE)
            require(trace == list(map(str, range(states))), tlc)
        print(f"{mode}: {states} states. {message}")

    abstract = run(evidence, "abstract", [exe, "--abstract"])
    concrete = run(evidence, "concrete", [exe, "--concrete"])
    shifted = run(evidence, "shifted", [exe, "--shifted"])
    binding = "WITH n <- count"
    require(concrete.count(binding) == 1 and shifted == concrete.replace(binding, binding + " + 1"),
            "The substitution must be the sole edit")
    run(evidence, "read-refinement", [str(reader), "--refinement", str(evidence / "abstract.log"),
                                     str(evidence / "concrete.log"), str(evidence)])
    for mode, source, status in [("refinement", concrete, 0), ("bad-substitution", shifted, 13),
                                 ("reader-refinement", concrete, 0), ("reader-shifted", shifted, 13)]:
        directory = evidence / mode
        if mode.startswith("reader-"):
            require((directory / "AbstractCounter.tla").read_bytes() == abstract.encode(), "Abstract module changed")
            require((directory / "ConcreteCounter.tla").read_bytes() == source.encode(), "Incorrect substitution edit")
        else:
            directory.mkdir()
            (directory / "AbstractCounter.tla").write_text(abstract)
            (directory / "ConcreteCounter.tla").write_text(source)
        (directory / "ConcreteCounter.cfg").write_text("SPECIFICATION Spec\nPROPERTY Refines\nCHECK_DEADLOCK FALSE\n")
        files = [jar, Path(exe), *directory.glob("*.tla"), directory / "ConcreteCounter.cfg"]
        if mode.startswith("reader-"):
            files.extend([reader, evidence / "abstract.log", evidence / "concrete.log"])
        (directory / "inputs.json").write_text(json.dumps({
            str(f): sha256(f.read_bytes()).hexdigest() for f in files
        }, indent=2))
        sany = run(directory, "sany", java + ["tla2sany.SANY", "ConcreteCounter.tla"])
        for module in ("AbstractCounter", "ConcreteCounter"):
            require("Semantic processing of module " + module in sany and "error" not in sany.lower(), sany)
        tlc = run(directory, "tlc", java + ["tlc2.TLC", "-workers", "1", "-config",
                                           "ConcreteCounter.cfg", "ConcreteCounter"], status)
        if status:
            require("Error: Property Init is violated by the initial state" in tlc and "count = 0" in tlc, tlc)
        else:
            require("Model checking completed. No error has been found." in tlc
                    and "4 distinct states found, 0 states left on queue" in tlc, tlc)
        print(f"{mode}: " + ("initial property violation" if status else "four states, refinement holds"))



if __name__ == "__main__":
    main()
