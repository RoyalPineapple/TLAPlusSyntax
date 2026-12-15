"""Write each test input of SANY's syntax corpus to DEST/<file>-<nn>/Test.tla.

The corpus is tlaplus's test/tla2sany/corpus, vendored at
Tests/TLAPlusParserTest/Inputs/tla2sany-corpus. Headers and separators are
read with the regular expressions of SyntaxCorpusFileParser.java.
"""
import pathlib
import re
import sys

HEADER = re.compile(r"^===+\|\|\|\r?\n(.*?(?=\r?\n===+\|\|\|))\r?\n===+\|\|\|\r?\n", re.M | re.S)
SEPARATOR = re.compile(r"^---+\|\|\|\r?\n", re.M)


def main(corpus, dest):
    dest = pathlib.Path(dest)
    for path in sorted(pathlib.Path(corpus).rglob("*.txt")):
        text = path.read_text(encoding="utf-8")
        separators = list(SEPARATOR.finditer(text))
        for index, header in enumerate(HEADER.finditer(text)):
            source = text[header.end():separators[index].start()]
            case = dest / f"{path.stem}-{index + 1:02d}"
            case.mkdir(parents=True)
            (case / "Test.tla").write_text(source, encoding="utf-8")


if __name__ == "__main__":
    main(*sys.argv[1:])
