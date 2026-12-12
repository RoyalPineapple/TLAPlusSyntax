# Reader conformance

The independent inputs are the literal Counter in [Plan.md](../../Documentation/Plan.md), small expression and recovery cases, and three [TLA+ RFC syntax corpus files](https://github.com/tlaplus/rfcs/tree/f917f9c83769b99253d04f089fd40a3d9efd1beb/language_standard/tests/tlaplus_syntax). Supply the pinned `modules.txt`, `except.txt` and `jlist.txt` in a corpus directory. The tool reads their source and expected S-expressions directly. The blank file, missing terminator, terminating parentheses and invalid junction parentheses use the corpus's named error cases.

The native comparison checks byte reconstruction, token ranges, EOF ownership and strict syntax separately. The structure projection retains named node kinds and checks fields where the expected tree supplies them. The Counter tests in the root package independently check names, integer spellings, exact UTF-8 positions and the two bound occurrences in both canonical and manually formatted input.

From the project root, build and run the external Counter and Reader clients, or reuse their files from the reference harness. The example below places the files and comparison executable under a fresh directory.

```sh
evidence=$(mktemp -d "$PWD/.build/reader-conformance.XXXXXX")
swift run --package-path Examples/Counter -c release Counter > "$evidence/Counter.tla"
swift run --package-path Examples/Reader -c release Reader \
  "$evidence/Counter.tla" "$evidence/original.tla" "$evidence/edited.tla"
swift run --package-path Tools/Conformance Conformance \
  .build/reference/corpus "$evidence/original.tla" "$evidence/edited.tla"
```

The native comparison expects Counter and its guard edit to have the same topology. The separate byte control requires the guard to end in `4` and the invariant to retain `3`. Local expression cases distinguish precedence and grouping, prefix negation, the placement of prime around applications, LET scope, qualified operator application, and nested EXCEPT updates. The pinned corpus exercises nested and sequential modules, operator and theorem declarations after submodules, labeled junction items with colon-prefixed operators, and six EXCEPT forms with indexed and dotted paths. The malformed cases require strict rejection and exact source recovery for missing bodies, a missing module terminator, an empty file, an unconsumed token, an unterminated comment, non-associative equality and invalid junction parentheses. The open parenthesis at the end of a function body requires a missing expression or right parenthesis diagnostic.

The root tests check the spelling and order of EXCEPT path components, visits to both `@` occurrences in one expression, and a typed edit to a value preceded by a Unicode comment. They also edit a function operand two modules deep and verify its UTF-8 range, unchanged sibling spelling, and file-level EOF after reparsing. Recovery controls cover incomplete updates, `@` outside a replacement value, and an unsupported record constructor.

## Optional Tree-sitter comparison

Build the [TLA+ grammar at add4081](https://github.com/tlaplus-community/tree-sitter-tlaplus/tree/add40814fda369f6efd989977b2c498aaddde984) with the [Tree-sitter v0.24.7 runtime](https://github.com/tree-sitter/tree-sitter/tree/v0.24.7). The grammar and runtime agree on language ABI 14. Use the grammar's generated `src/parser.c` at that pin. The alternate parser receives the same input bytes on stdin and returns named nodes with source ranges checked against the input. The root package has no C dependency.

```sh
runtime="$PWD/.build/reference/tree-sitter"
grammar="$PWD/.build/reference/tree-sitter-tlaplus"
clang -std=gnu11 -I "$runtime/lib/include" -I "$runtime/lib/src" \
  -c "$runtime/lib/src/lib.c" -o "$evidence/runtime.o"
clang -std=gnu11 -I "$grammar/src" -c "$grammar/src/parser.c" -o "$evidence/grammar.o"
clang -std=gnu11 -I "$grammar/src" -c "$grammar/src/scanner.c" -o "$evidence/scanner.o"
swiftc -I Tools/Conformance/TreeSitter/C -Xcc -I -Xcc "$runtime/lib/include" \
  Tools/Conformance/TreeSitter/main.swift "$evidence/runtime.o" "$evidence/grammar.o" "$evidence/scanner.o" \
  -o "$evidence/TreeSitterConformance"
swift run --package-path Tools/Conformance Conformance .build/reference/corpus \
  "$evidence/original.tla" "$evidence/edited.tla" "$evidence/TreeSitterConformance"
```

A Tree-sitter disagreement prints the observed projection and the expected tree when the case has one. The grammar's use of left-associative precedence and its extramodular text production can disagree with the native equality-chain and trailing-token controls. A process, ABI or JSON failure produces a harness error. Omitting the optional executable reports unavailable tooling.
