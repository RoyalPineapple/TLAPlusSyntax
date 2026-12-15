# References

The upstream sources this package is ported from or checked against, at the
revisions used. [swift-syntax port](SwiftSyntax.md) and
[TLA+ tools port](TLATools.md) list the files taken from each.

| Source | Revision | Used for |
|---|---|---|
| [swiftlang/swift-syntax](https://github.com/swiftlang/swift-syntax/tree/050f1a346fbbac0ca2cfb15a95274f7bd1cf0ccf) | 604.0.0 (`050f1a3`) | Shape: modules, runtime, CodeGeneration, parser infrastructure, diagnostics, BasicFormat, builder, tests |
| [tlaplus/tlaplus](https://github.com/tlaplus/tlaplus/tree/5e4bb0c6d36f18541dce9c5b22bc077b8445d5ff) | master `5e4bb0c` | Grammar: SANY (`javacc/tla+.jj`, `tla2sany/parser`), pcal (`pcal/ParseAlgorithm.java`, `trans.java`), TLC (`tlc2/tool/impl/ModelConfig.java`); the syntax and PlusCal test corpora |
| tla2tools snapshot | `1.8.0-20261215.021118-145` (built from `5e4bb0c`) | Reference jar for CI; digest pinned in `reference.yml` and `examples.yml` |
| [tla2tools v1.7.4](https://github.com/tlaplus/tlaplus/releases/tag/v1.7.4) | release | Non-gating drift comparison |
| [tlaplus/Examples](https://github.com/tlaplus/Examples/tree/c84456b3f5add8b6398872821fd7dd37bc63f1e7) | `c84456b` | Corpus for the comparison tools; `BPConProof.tla` for the performance tests |
| [tlaplus/rfcs](https://github.com/tlaplus/rfcs/tree/f917f9c83769b99253d04f089fd40a3d9efd1beb) | `f917f9c` | The TLA+ syntax corpus (`language_standard/tests/tlaplus_syntax`) |
| [tlapm](https://github.com/tlaplus/tlapm) | | Second witness for proof syntax |

Language references: [Specifying Systems](https://lamport.azurewebsites.net/tla/book.html)
with the [TLA+2 changes](https://lamport.azurewebsites.net/tla/tla2.html), the
PlusCal [C-syntax](https://lamport.azurewebsites.net/tla/c-manual.pdf) and
[P-syntax](https://lamport.azurewebsites.net/tla/p-manual.pdf) manuals, and the
[TLC configuration file](https://docs.tlapl.us/using:tlc:config_file)
documentation.

Repeated module names occur in different directories of tlaplus/Examples
(for example HourClock). Record full relative paths when comparing.
