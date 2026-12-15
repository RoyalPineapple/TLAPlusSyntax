# TLA+ RFC syntax corpus

The modules of the [TLA+ RFC syntax corpus](https://github.com/tlaplus/rfcs/tree/f917f9c83769b99253d04f089fd40a3d9efd1beb/language_standard/tests/tlaplus_syntax) at f917f9c (MIT License, Copyright (c) 2025 Linux Foundation), one case per directory, named after the corpus file and the case's position in it. The corpus's expected trees use tree-sitter-tlaplus node names and are not copied: SANY's tree is the reference here.

| Directory | Corpus case |
|---|---|
| modules-01 | Single module |
| modules-02 | Module with EXTENDS |
| modules-03 | Nested Modules |
| modules-04 | Sequential Nested modules |
| modules-05 | Definition After Nested Module |
| modules-06 | Named Theorem After Submodule (GH tlaplus/tlaplus #430) |
| modules-07 | Blank File Parse Error (error case) |
| modules-08 | Missing Module Terminator (error case) |
| modules-09 | Terminating Open Parentheses (error case) |
| except-01 | Basic record update |
| except-02 | Single nested record update |
| except-03 | Single nested record update with dot syntax |
| except-04 | Multiple nested record updates |
| except-05 | Multiple nested record updates with dot syntax |
| except-06 | Multiple nested record updates with mixed dot/function syntax |
| jlist-01 | Conjlist Followed by Disjunct |
| jlist-02 | Disjlist Followed by Conjunct |
| jlist-03 | Two Mismatched Jlists |
| jlist-04 | Nested Alternating Jlists |
| jlist-05 | Jlists Containing Colon-Prefixed Infix Operators (GH87) |
| jlist-06 | Invalid parentheses use in jlist (error case) |
