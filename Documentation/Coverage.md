# Reader coverage

Strict reads require a complete supported tree. Every input has a recovering byte path, including malformed UTF-8. Calling a strict query performs syntax checks only. Name resolution, operator levels and model behavior belong to the separate official tools.

| Construct | Build | Typed read | Edit | Reference evidence |
|---|---|---|---|---|
| Counter, EXTENDS, VARIABLE(S), nullary operators | Yes | Yes | Expression occurrence | SANY and TLC on builder and reader files |
| Parentheses, prime, arithmetic, comparison, membership, ranges | Yes | Yes | Expression occurrence | Counter guard, update and invariant |
| Named INSTANCE, WITH, tuple, named action frame, qualified member | Yes | Yes | Substitution value | Two-module refinement and failing initial property |
| IF, THEN, ELSE | Yes | Yes | Expression occurrence | Native nested expression tests |
| Local LET bindings | Nullary definitions | Scoped definitions and IN body | Rewrite local and outer expressions | Independent LET projection |
| Prefix operators, function evaluation and operator calls | Yes | Simple names and one qualification | Base and argument occurrences | Prime on the function result versus prime in an argument |
| Strings and non-decimal naturals | Token construction | Yes | Expression occurrence | Lexer and spelling tests |
| Junction lists | No canonical builder | Aligned bullets and nested lists | Inspect in place | RFC junction projections |
| C-style PlusCal Counter | Yes | One variable, labeled while, single assignment | Label token | Official translator, SANY and TLC before and after the edit |
| P-style PlusCal and fairness | No | Range and diagnostic | No | Official and community negative coverage |
| EXCEPT | Ordered field and index paths | Multiple updates with scoped @ | Index and value expressions | Six pinned RFC structures and nested updates |
| Proofs, nested modules, parameterized definitions, function constructors and records | No | Unsupported regions | No | Explicit subset, no full-language claim |

The generated infix table is the exact supported vocabulary. General temporal formulas, complex frame expressions and labels inside junctions remain incomplete. The PlusCal overlay recognizes the documented marker at the beginning of a physical comment after whitespace. Processes, procedures, multi-assignment and general statement sequences remain unsupported. A translated region starts unverified and a label edit makes it stale. No semantic freshness claim follows from a checksum string.

## Reproducing the checks

Run the root Debug and Release suites, then the [Counter reference check](../README.md), the [structural comparison](../Tools/Conformance/README.md) and the [PlusCal check](../Tools/Conformance/PlusCal/README.md). Reference tools and fixtures are external inputs. The comparison uses the pinned grammar with Tree-sitter v0.24.7. Its projection compares named nodes and specified fields. Native token reconstruction and spelling ranges have distinct assertions. The alternate parser does not supply an editable Swift tree.

The first reader candidate passed 37 Debug and 37 Release tests on arm64 macOS. Its 38 comparison inputs comprised 10 matching typed projections, 6 expected rejections and 22 unsupported cases. Tree-sitter matched 30 trees and rejected 4 negative inputs. It also accepted a chained equality, extra text after the module, an unterminated trailing comment and an outdented closing parenthesis in a junction. These remain separate disagreement records. The native reader deliberately requires one complete module and rejects trailing non-trivia even when an editor parser treats it as extramodular text.

## Extended reader results

With Swift 6.4.2 on arm64 macOS, 84 tests passed in each of Debug and Release. All 39 comparison inputs preserved their bytes. The native reader matched 26 typed trees, rejected 7 negative cases as expected and reported 6 unsupported cases. Tree-sitter matched 31 trees and rejected 4 cases as expected, with the same 4 disagreements described above. The comparison includes one additional nested EXCEPT case since the first checkpoint.

The next fixture is **Nested Modules** in `modules.txt`. The remaining unsupported inputs cover sequential submodules, a definition or theorem following a submodule, terminating open parentheses, and colon-prefixed infix operators in junction lists.

The Counter edit changed one byte at zero-based offset 94. SANY accepted both outputs. TLC exhausted 4 states before the edit and violated TypeOK at count 4 after it. Deadlock checking reported the original terminal state at count 3. Both builder and reader refinement runs held over 4 states and both shifted substitutions failed the initial property. The PlusCal label change from Advance to Step preserved the visible sequence 0, 1, 2, 3 followed by a control-only transition and terminal stuttering. Each translated module was also read by the Swift parser.

These are local results. The sandbox disallowed listening sockets, so the verification launcher provided a non-listening RMI socket factory for the official TLC main method. The pinned JAR was unchanged. Linux validation remains pending.
