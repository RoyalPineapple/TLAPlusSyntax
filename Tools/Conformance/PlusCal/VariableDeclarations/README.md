# PlusCal variable declaration controls

Run the [official v1.7.4 translator](https://github.com/tlaplus/tlaplus/releases/tag/v1.7.4) on a disposable copy of each fixture. The JAR SHA-256 is `936a262061c914694dfd669a543be24573c45d5aa0ff20a8b96b23d01e050e88`. From the repository root, copy the named fixture into a scratch directory. Run the SANY command after a successful translation.

```sh
jar="$PWD/.build/reference/tla2tools.jar"
fixture="VariableListComma.tla"
scratch="$(mktemp -d)"
cp "Tools/Conformance/PlusCal/VariableDeclarations/$fixture" "$scratch/"
(
  cd "$scratch" &&
  java -cp "$jar" pcal.trans -nocfg -unixEOL "$fixture" </dev/null &&
  java -cp "$jar" tla2sany.SANY "$fixture"
)
```

| Fixture | Declaration case | Observed result |
|---|---|---|
| `VariableListComma` | Three `=` bindings. The comma in `<<1, 2>>` belongs to the middle initializer. | Translated and passed SANY. |
| `MixedVariableSeparators` | Singular `variable` with both comma and semicolon separators. | Translated and passed SANY. |
| `VariableListMembership` | A membership initializer (`\in`) followed by `=`. | Translated and passed SANY. |
| `VariableListBeforeDefine` | A `define` block follows the final binding without a separator. | Translated and passed SANY. |
| `VariableDeclarationUnclosedInitializer` | `limit = (;` leaves an open parenthesis at the declaration terminator. | Rejected with an unmatched-delimiter diagnostic at line 5, column 33. |
| `VariableDeclarationMissingValue` | `limit = ;` omits the initializer. This fixture exercises native parser recovery. | Rejected with the generic `Unknown error at or before` diagnostic at line 5, column 30. |

All positive copies reported `Translation completed.` and had exactly one complete translation block with the algorithm comment preserved byte for byte. Both malformed copies exited with status 255, retained their original bytes and produced no translation block. Replacing only the malformed initializer with `3` made each copy translate and pass SANY.

For `limit = ;`, the reference parser accesses the empty expression's null origin before it reaches the named missing-expression check. Its top-level runtime exception handler emits the generic diagnostic. The rejection records that reference behavior. The unclosed initializer supplies a specifically diagnosed syntax negative. [Variable declaration parse](https://github.com/tlaplus/tlaplus/blob/v1.7.4/tlatools/org.lamport.tlatools/src/pcal/ParseAlgorithm.java#L812-L834), [empty expression origin](https://github.com/tlaplus/tlaplus/blob/v1.7.4/tlatools/org.lamport.tlatools/src/pcal/ParseAlgorithm.java#L854-L874), [exception handler](https://github.com/tlaplus/tlaplus/blob/v1.7.4/tlatools/org.lamport.tlatools/src/pcal/ParseAlgorithm.java#L534-L540)

See the [Wave 33 findings](Findings.md) for corpus measurements and boundary probes.
