"""Capture the public Swift symbol graphs for one release candidate."""

import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile


def encode(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":"))


def swift_output(package, *arguments):
    return subprocess.check_output(["swift", *arguments], cwd=package)


def fingerprint(package):
    files = [
        package / "Package.swift",
        *package.glob("Package@swift-*.swift"),
        *(path for path in (package / "Sources").rglob("*") if path.is_file()),
    ]
    if (package / "Package.resolved").is_file():
        files.append(package / "Package.resolved")
    digest = hashlib.sha256()
    for path in sorted(files):
        digest.update(path.relative_to(package).as_posix().encode("utf-8") + b"\0")
        digest.update(hashlib.sha256(path.read_bytes()).digest())
    return digest.hexdigest()


def revision(package):
    if (package / ".git").exists():
        return subprocess.check_output(
            ["git", "rev-parse", "--verify", "HEAD"], cwd=package, text=True
        ).strip()
    return None


def symbol_record(symbol):
    if symbol["accessLevel"] not in ("public", "open"):
        raise ValueError(f"Unexpected access level in public graph: {symbol['accessLevel']}")

    return {
        "record": "symbol",
        "id": symbol["identifier"]["precise"],
        "path": symbol["pathComponents"],
        "kind": symbol["kind"]["identifier"],
        "access": symbol["accessLevel"],
        "declaration": "".join(fragment["spelling"] for fragment in symbol.get("declarationFragments", [])),
        **{key: symbol[key] for key in ("availability", "swiftGenerics", "swiftExtension") if key in symbol},
    }


def module_records(directory, module):
    primary = directory / f"{module}.symbols.json"
    if not primary.is_file():
        raise ValueError(f"SwiftPM did not emit a primary symbol graph for {module}")
    paths = [primary, *sorted(directory.glob(f"{module}@*.symbols.json"))]
    symbols = set()
    relationships = set()
    for path in paths:
        graph = json.loads(path.read_bytes())
        if graph["module"]["name"] != module:
            raise ValueError(f"Unexpected module in {path.name}")
        if path == primary:
            platform = graph["module"]["platform"]
            generator = graph["metadata"]["generator"]
        symbols.update(encode(symbol_record(symbol)) for symbol in graph["symbols"])
        relationships.update(
            encode({"record": "relationship", **relationship}) for relationship in graph["relationships"]
        )
    yield encode({
        "record": "module",
        "name": module,
        "platform": platform,
        "generator": generator,
        "graphs": len(paths),
        "symbols": len(symbols),
        "relationships": len(relationships),
    })
    yield from sorted(symbols)
    yield from sorted(relationships)


def inventory(package):
    source = fingerprint(package)
    head = revision(package)
    version = swift_output(package, "--version").decode("utf-8").strip()

    with tempfile.TemporaryDirectory(prefix="tlaplus-api-inventory-") as directory:
        scratch = Path(directory)
        command = ["package", "--scratch-path", str(scratch)]
        manifest = json.loads(swift_output(package, *command, "dump-package"))
        products = sorted(
            (
                {"name": product["name"], "targets": sorted(product["targets"])}
                for product in manifest["products"]
                if "library" in product["type"]
            ),
            key=lambda product: product["name"],
        )
        modules = sorted({target for product in products for target in product["targets"]})
        if not modules:
            raise ValueError("The package manifest lists no library targets")

        subprocess.run(
            ["swift", *command, "--configuration", "release", "dump-symbol-graph",
             "--minimum-access-level", "public", "--skip-inherited-docs", "--omit-extension-block-symbols"],
            check=True,
            cwd=package,
            stdout=sys.stderr,
        )
        destinations = [path for path in scratch.glob("*/symbolgraph") if path.is_dir()]
        if len(destinations) != 1:
            raise ValueError(f"Expected one SwiftPM symbolgraph output directory, found {len(destinations)}")
        rows = [encode({
            "record": "inventory",
            "format": 1,
            "package": manifest["name"],
            "products": products,
            "revision": head,
            "sourceSHA256": source,
            "swiftVersion": version,
            "configuration": "release",
        })]
        for module in modules:
            rows.extend(module_records(destinations[0], module))

    if source != fingerprint(package) or head != revision(package):
        raise ValueError("Candidate sources or Git revision changed during capture")
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--package-path", type=Path, default=Path(__file__).resolve().parents[2])
    args = parser.parse_args()
    try:
        rows = inventory(args.package_path.resolve())
    except (OSError, ValueError, KeyError, TypeError, subprocess.CalledProcessError) as error:
        parser.exit(1, f"API inventory failed: {error}\n")
    sys.stdout.buffer.write(("\n".join(rows) + "\n").encode("utf-8"))


if __name__ == "__main__":
    main()
