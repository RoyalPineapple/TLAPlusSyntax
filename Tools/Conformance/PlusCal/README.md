# PlusCal Counter conformance

The external Swift client in [Examples/PlusCalCounter](../../../Examples/PlusCalCounter) constructs the C-style loop from [Integration.md](../../../Documentation/Integration.md). It uses the public overlay to inspect the variable, guard, assignment and label in the original UTF-8 coordinate space. The harness independently compares the constructed document to the literal CounterPCal module before passing a disposable copy to the official translator.

Run from the repository root with Swift, Java and the official v1.7.4 JAR. The corpus directory defaults to `.build/reference/pluscal`. Use `--java` to select the Java executable or a local adapter, and repeat `--java-arg` to pass JVM options.

```sh
swift Tools/Conformance/PlusCal/check.swift .build/reference/tla2tools.jar \
  --java java
```

The harness records the pinned JAR hash, tool versions, command lines and output under a unique `.build/pluscal-*` directory. It captures the actual translated input hashes before SANY and TLC. It then reads the TLC DOT graph and requires the following path for each label.

| Transition | Expected `count` | Expected control |
|---|---|---|
| Initialization | 0 | Loop label |
| Three loop steps | 1, 2, 3 | Loop label |
| Exit from the loop | 3 | `Done` |
| Terminal stuttering | 3 | `Done` to `Done` |

This yields five distinct TLC states with a visible count sequence of `0, 1, 2, 3`. The control-only transition and terminal self-loop must both be present in the graph. The subsequent typed edit changes `Advance` to `Step`, preserves the previous translation exactly, and marks it stale. Retranslation runs in a second disposable directory, and the harness reruns SANY and TLC against the refreshed module with the same visible counts.

The optional directory override `--corpus path` supplies these pinned files.

| File under the corpus directory | Cases |
|---|---|
| [official/structure.txt](https://github.com/tlaplus/tlaplus/blob/308bdb6df1b3f4e3cea97d274c9624d41c70d884/tlatools/org.lamport.tlatools/test/pcal/parser/corpus/structure.txt) | Four official `skip` examples in C and P syntax, including fair labeled forms. Wrap each raw program in one physical module comment and also check its original bare form. |
| [community/while.txt](https://github.com/tlaplus-community/tree-sitter-tlaplus/blob/add40814fda369f6efd989977b2c498aaddde984/test/corpus/pluscal/while.txt) | Embedded C-style and P-style `while` examples. Both examples omit global declarations and have a single loop with an identifier condition and a skip body. |

The fixture checks require exact bytes, dialect, fairness, label and statement shape for all six embedded inputs. Bare directives must still report a missing embedded algorithm. The corpus files and their reference trees serve as independent syntax inputs. The official translator, SANY and TLC are run on the typed CounterPCal example and its label mutation.
