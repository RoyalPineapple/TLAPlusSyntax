# PlusCal definition block controls

Run the official v1.7.4 translator on a disposable copy. The JAR SHA-256 is `936a262061c914694dfd669a543be24573c45d5aa0ff20a8b96b23d01e050e88`. From the repository root, select the fixture and run SANY after successful translation. [Official v1.7.4 release](https://github.com/tlaplus/tlaplus/releases/tag/v1.7.4)

```sh
jar="$PWD/.build/reference/tla2tools.jar"
fixture="DefineBlockSingle.tla"
scratch="$(mktemp -d)"
cp "Tools/Conformance/PlusCal/DefinitionBlocks/$fixture" "$scratch/"
(
  cd "$scratch" &&
  java -cp "$jar" pcal.trans -nocfg -unixEOL "$fixture" </dev/null &&
  java -cp "$jar" tla2sany.SANY "$fixture"
)
```

| Fixture | Case | Verified outcome |
|---|---|---|
| `DefineBlockSingle` | A nullary definition followed by the sequential body, with no trailing semicolon. | Translation and SANY pass. |
| `DefineBlockOperators` | Three definitions include adjacent same-line definitions, nested set and tuple delimiters, and a two-parameter conditional operator. Only the block has a trailing semicolon. | Translation and SANY pass. |
| `DefineBlockEmpty` | Empty `define { }` followed by the sequential body. | Translation and SANY pass. |
| `DefineBlockMissingOpen` | The opening brace is absent after `define`. | PlusCal syntax rejection. The translator reports `Expected "{" but found "Bound"` at line 7, column 5, and exits 255. |
| `DefineBlockMissingValue` | `Bound ==` has no right-hand expression. | Translation succeeds. SANY reports a parse error expecting an expression or instance and exits 255. |
| `DefineBlockUnknownName` | The right-hand expression references `MissingBound`. | Translation succeeds. SANY reaches semantic processing and names `MissingBound` in an unknown-operator error. The process exits 0. |

Successful translations report `Translation completed.`, preserve the algorithm comment byte for byte and write exactly one complete translation block. The rejected missing-brace copy retains its original bytes. Each negative also has a passing repair on a fresh copy. Insert the opening brace, insert `3` for the missing right-hand expression, or replace `MissingBound` with `3`, respectively.

Check SANY's diagnostics as well as its exit status. The release translator tokenizes the `define` contents and puts them into the generated module. SANY checks the resulting TLA+ definitions. The PlusCal manual gives the operator definition forms and allows adjacent definitions to share a line. [Release translator source](https://github.com/tlaplus/tlaplus/blob/v1.7.4/tlatools/org.lamport.tlatools/src/pcal/ParseAlgorithm.java#L318-L335), [C-syntax manual, §§3.6 and 5.11](https://lamport.azurewebsites.net/tla/c-manual.pdf)

See the [corpus findings](Findings.md) for all nine definition-first cases. Native Swift validation is **UNRUN** here.
