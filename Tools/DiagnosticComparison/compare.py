"""Compare first syntax errors without changing the existing acceptance checks."""
import base64
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
REVISION = "5e4bb0c6d36f18541dce9c5b22bc077b8445d5ff"
JAR_SHA256 = "0f70c7ee7842c626260664782c6076ec3eff86c3afa8b0cdb457b6d719f3bba0"

# The five audit inputs supplement the existing three Probes directories.
MODULES = {
    "MissingOperand": "X == (1 + )",
    "Precedence": r"Bad == SUBSET S \cup T",
    "ProofLevel": "THEOREM TRUE\n<1>1. TRUE OBVIOUS\n<3>2. QED OBVIOUS",
    "Junction": "X == /\\ x\n     /\\\n   y",
    "UTF16": "X == (* 😀 *)\t(1 + )",
}
CONTROLS = {"SANY/Bullets", "PlusCal/LetInStatement", "TLCConfig/Ordinary"}
LABELS = {"PlusCal/ReservedLabel", "PlusCal/LabelErrorName"}
RANGES = {"SANY/Precedence", "SANY/ProofLevel"}
LINES = {"TLCConfig/TwiceInit", "TLCConfig/DeadlockValue"}


def cases(work):
    for grammar in ("SANY", "TLCConfig", "PlusCal"):
        directory = HERE.parent / (grammar + "Comparison")
        paths = sorted((directory / "Probes").glob("*.cfg" if grammar == "TLCConfig" else "*.tla"))
        if grammar == "SANY":
            for name, body in MODULES.items():
                path = work / (name + ".tla")
                source = f"---- MODULE {name} ----\n{body}\n====\n"
                if name == "UTF16":
                    source = source.replace("\n", "\r\n")
                path.write_bytes(source.encode())
                paths.append(path)
        if grammar == "PlusCal":
            # pcal.trans reports a non-existent procedure after successful parsing.
            paths.append(directory / "PCalTests" / "bug-05-12-10.tla")
        yield grammar, paths


def byte_offset(source, line, column, grammar):
    """Native one-based coordinate to original UTF-8 bytes, before the character."""
    starts = [0] + [match.end() for match in re.finditer(rb"\r\n|\r|\n", source)]
    if not 1 <= line <= len(starts) or column < 1:
        raise ValueError(f"invalid line or column: {line}, {column}")
    start = starts[line - 1]
    content = source[start:starts[line] if line < len(starts) else len(source)].rstrip(b"\r\n")
    # trans.removeTabs expands tabs in UTF-16, then PcalCharReader counts
    # Unicode code points. SANY SimpleCharStream counts UTF-16 throughout.
    utf16 = visual = 0
    for char in content.decode():
        if visual + 1 == column:
            return start
        units = 8 - utf16 % 8 if char == "\t" else (2 if ord(char) > 0xFFFF else 1)
        utf16 += units
        visual += 1 if grammar == "PlusCal" and char != "\t" else units
        start += len(char.encode())
    if visual + 1 == column:
        return start
    raise ValueError(f"unmappable coordinate: {line}, {column}")


def reference(grammar, source, accepted, raw):
    row = dict(accepted=accepted, raw=raw)
    if accepted:
        return row
    if grammar == "SANY" and raw.startswith(("Lexical error at line ", "Lexical {error: EOF reached,")):
        message = raw.strip()
    elif grammar == "SANY":
        marker, _, detail = raw.partition("***Parse Error***")
        message = detail.partition("Residual stack trace follows:")[0].strip()
        if marker.strip() or not re.search(r'Encountered "|Precedence conflict between ops |bad level', message):
            raise ValueError(f"unknown SANY rejection: {raw}")
    elif grammar == "PlusCal":
        header, _, detail = raw.partition("Unrecoverable error:\n -- ")
        message = detail.strip().splitlines()[0] if detail.strip() else ""
        if not re.match(r"Missing labels? at |Expected |Statement follows |Duplicate labeling |"
                        r"`(?:either|return|while)' |Empty statement list|Cannot use |Label in |"
                        r"Macro |A label may not |Multiple definitions |return statement |"
                        r"Multiple assignment |Second assignment |Call of non-existent procedure ", message):
            raise ValueError(f"unknown pcal rejection: {raw}")
        row["translation"] = "Parsing completed." in header
    else:
        message = raw.strip().splitlines()[-1] if raw.strip() else ""
        if not (raw.startswith("TLC found an error in the configuration file") and
                message.startswith(("It was expecting ", "The keyword ", "escape sequences are not supported"))) \
                and not message.startswith('For input string: "'):
            raise ValueError(f"unknown ModelConfig rejection: {raw}")
    row["message"] = message
    # Never use the residual SANY stack as a substitute for the error location.
    coordinates = message if grammar == "SANY" else raw
    location = re.search(r"line (\d+)(?:, col(?:umn)? (\d+))?(?: to line (\d+), col (\d+))?", coordinates)
    if not location:
        return row
    line, column, end_line, end_column = [int(x) if x else None for x in location.groups()]
    row["line"] = line
    if column is None:
        return row
    row["column"] = column
    start = row["start"] = byte_offset(source, line, column, grammar)
    if end_column:
        row.update(end_line=end_line, end_column=end_column)
        end = byte_offset(source, end_line, end_column + 1, grammar)
    else:
        token = re.search(r'Encountered "([^"\\]+)" at line|Cannot use `([^\x27]+)\x27 as a label', message)
        if not token:
            return row
        token_bytes = (token[1] or token[2]).encode()
        if not source.startswith(token_bytes, start):
            raise ValueError(f"reported token does not match source: {message}")
        end = start + len(token_bytes)
    row.update(end=end, text=source[start:end].decode())
    return row


def compare(source, ref, swift):
    differences = []
    if ref.get("translation"):
        differences.append("translation-stage")
    if ref["accepted"] != swift["accepted"]:
        differences.append("downstream-only" if ref.get("translation") else "acceptance")
    elif not ref["accepted"]:
        if ref["message"] != swift["message"]:
            differences.append("message")
        if "start" not in ref or "start" not in swift:
            differences.append("limited-precision")
            if "line" in ref and "start" in swift:
                line = len(re.findall(rb"\r\n|\r|\n", source[:swift["start"]])) + 1
                if ref["line"] != line:
                    differences.append("location")
        elif ref["start"] != swift["start"]:
            differences.append("location")
        elif "end" not in ref or "end" not in swift:
            differences.append("limited-precision")
        elif ref["end"] != swift["end"]:
            differences.append("range")
    return differences


def require_cases(expected, actual):
    if sorted(expected) != sorted(actual):
        raise ValueError(f"missing, duplicate or unexpected cases: {set(expected) ^ set(actual)}")


def run(args, cwd=None):
    process = subprocess.run(args, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, check=True)
    return process.stdout.decode()


def pcal(jar, path, work):
    with tempfile.TemporaryDirectory(dir=work) as scratch:
        shutil.copyfile(path, Path(scratch) / path.name)
        command = ["java", "-cp", jar, "pcal.trans", "-nocfg", path.name]
        result = subprocess.run(command, cwd=scratch, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        raw = result.stdout.decode()
        if result.returncode == 0 and "Translation completed." in raw:
            return True, raw
        if result.returncode == 255 and "Unrecoverable error:" in raw:
            return False, raw
        raise RuntimeError(f"{path}: unexpected pcal exit {result.returncode}: {raw}")


def batch(jar, paths):
    output = run(["java", "-cp", jar, HERE / "Reference.java", *paths])
    rows = {}
    for line in output.splitlines():
        path, status, encoded = line.split("\t")
        if status not in ("true", "false") or Path(path) in rows:
            raise ValueError(f"bad reference record: {line}")
        rows[Path(path)] = (status == "true", base64.b64decode(encoded, validate=True).decode())
    require_cases(paths, rows)
    return rows


def records(jar, client, work):
    for grammar, paths in cases(work):
        swift = [json.loads(line) for line in run([client, grammar, *paths]).splitlines()]
        require_cases(paths, [Path(row["path"]) for row in swift])
        refs = batch(jar, paths) if grammar != "PlusCal" else {}
        for result in swift:
            path = Path(result.pop("path"))
            source = path.read_bytes()
            status, raw = pcal(jar, path, work) if grammar == "PlusCal" else refs[path]
            ref = reference(grammar, source, status, raw)
            yield dict(case=grammar + "/" + path.stem, grammar=grammar, revision=REVISION,
                       sha256=hashlib.sha256(source).hexdigest(), reference=ref, swift=result,
                       differences=compare(source, ref, result))


def gate(rows):
    by_name = {row["case"]: row for row in rows}
    if len(by_name) != len(rows):
        raise ValueError("duplicate diagnostic case ID")
    required = CONTROLS | LABELS | RANGES | LINES | {"SANY/" + name for name in MODULES}
    for name in sorted(required):
        row = by_name[name]
        expected = name in CONTROLS
        if any(row[side]["accepted"] != expected for side in ("reference", "swift")):
            raise ValueError(f"{name}: expected acceptance={expected}")
        differences = set(row["differences"])
        if (name in LABELS and differences) or (name in RANGES and differences - {"message"}):
            raise ValueError(f"{name}: {differences}")
        if name in {"SANY/MissingOperand", "SANY/UTF16"} and (
            row["reference"].get("text") != ")" or row["reference"]["start"] != row["swift"].get("start")
        ):
            raise ValueError(f"{name}: expected the closing parenthesis or an insertion immediately before it")
        if name in LINES and ("line" not in row["reference"] or "start" not in row["swift"] or "location" in differences):
            raise ValueError(f"{name}: wrong diagnostic line")


def main(jar, report, client):
    jar = Path(jar).resolve()
    if hashlib.sha256(jar.read_bytes()).hexdigest() != JAR_SHA256:
        raise ValueError("expected the pinned master snapshot")
    with tempfile.TemporaryDirectory() as work:
        rows = list(records(jar, client, Path(work)))
    with open(report, "w", encoding="utf-8") as output:
        print("case\tdifferences\treference start\tswift start")
        for row in rows:
            print(json.dumps(row, ensure_ascii=False), file=output)
            if row["differences"]:
                print(row["case"], ",".join(row["differences"]), row["reference"].get("start", "-"),
                      row["swift"].get("start", "-"), sep="\t")
    print(f"{len(rows)} inputs, {len([r for r in rows if r['differences']])} flagged for review")
    gate(rows)


if __name__ == "__main__":
    main(*sys.argv[1:])
