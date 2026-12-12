# Grammar, fidelity and parser decision

The [source map of reference implementations](References.md) pins the grammar, SANY operator table and stack, junction-list logic, SwiftSyntax generator, PlusCal translator and existing Tree-sitter grammar. Use them to resolve the cases below. This specification describes behavior before choosing a storage optimization or parser engine.

## Tree contract

| Input | Typed view | What must survive |
|---|---|---|
| A source file | SourceFileSyntax | Preamble, module boundaries, trailing text, EOF and trivia |
| Module | ModuleSyntax | Header delimiter runs, name, optional EXTENDS, ordered declarations, terminator |
| Operator definition | OperatorDeclSyntax | Name, parameter forms, defining token, body and optional LOCAL |
| List | Typed collection | Separators, trailing trivia, missing entries, lexical order |
| Expression | ExprSyntax and specialized views | Parentheses, operator spelling, fixity, child order and comments |
| Indented junction | JunctionListExprSyntax | Conjunction or disjunction, each bullet, alignment and nested structure |
| Embedded algorithm | Comment region plus PlusCal view | Outer delimiters, original offsets, dialect, labels and fairness |
| Unsupported construct | Opaque region with diagnostic | Entire interval exactly once, explicit incomplete coverage |
| Invalid construct | Missing token plus unexpected nodes | Original bytes and a bounded diagnostic with recovery position |

Store source spans as `[start, end)` UTF-8 byte offsets, including a zero-length EOF anchor. Keep a separate physical line index. A change to CRLF, tabs or non-ASCII text can change tool coordinates independently of these offsets. Test each external adapter with non-ASCII text before an error, a tab before a bullet and mixed line endings. Recover invalid bytes without round-tripping through replacement characters.

Assign trivia consistently. For the first implementation attach inter-token trivia to the following token and final trivia to EOF. A local replacement defaults to the first through last spelling, excluding outer trivia. An edit that would discard internal comments must be explicit. Exact serialization walks source leaves. A test must rebuild the bytes from the leaves even if an unchanged-file fast path exists.

## First reader grammar

These are implementation slices. This sketch is deliberately narrower than the language grammar.

```text
file         := prefix module suffix EOF
module       := header extends? declaration* footer
extends      := EXTENDS identifier ("," identifier)*
declaration  := variables | definition
variables    := (VARIABLE | VARIABLES) identifier ("," identifier)*
definition   := identifier "==" expression
atom         := identifier | natural | "(" expression ")"
expression   := operator sequence over atoms, resolved by fixity and binding
```

Recognize header and footer delimiters only in legal lexical contexts. Line boundaries alone do not terminate expressions. A quoted `"===="`, a comment containing `VARIABLES` and a nested module must never terminate or add to the root declaration list. Unsupported definitions stay incomplete even when all text can be printed.

### Scanner

Operate on bytes with explicit states for normal text, string escapes, line comments, nested block comments, module boundaries and recognized embedded regions. Use longest valid tokens, including `==`, `=>`, `|->`, `..`, `<<`, `>>` and qualified names. Keep aliases as original spellings with a separate operator identity. Avoid normalizing strings or identifiers via Swift equality during losslessness tests. Validate numeral spelling and escape syntax independently from semantic interpretation.

### Operator and layout rules

1. Read the operator's possible prefix, infix or postfix role in context. Keep explicit groups in the tree. Resolve an alias before comparing operator identities.
2. Compare the pending and incoming operator with the two-ended precedence rules from SANY. Shift or reduce when the relation permits. Consult associativity for legal chains. If neither relation holds, report a precedence conflict. Never silently choose an arbitrary tie break.
3. Handle application, indexing, field access, prime and qualification explicitly. A negative literal uses prefix negation. The same glyph may have different roles.
4. Maintain a layout stack for vertical conjunctions and disjunctions. Record operator kind and column. The next bullet can continue the list, open a nested list or end an enclosing item. A parser that erases whitespace before this point cannot recover the tree.
5. The first canonical printer uses conservative parentheses. Elide a pair only when tokenization, operator relation, grouping and layout preserve the original tree. Never flatten by mathematical associativity. Expression order affects partial operations.

| Discriminator | Expected distinction |
|---|---|
| `a + b * c` versus `(a + b) * c` | Right child versus left child grouped |
| `a - (b - c)` versus `(a - b) - c` | Retain intended subtraction tree |
| `a = b = c` | Reject conflicting chaining. Check the official operator suite. |
| `f[x]'` versus `f[x']` | Prime on the application versus on its argument |
| `[f EXCEPT ![i] = @ + 1]` | Update path and old-value token survive |
| `LET X == x IN X` | Inner declaration stays under LET |
| `A!B(x)` versus a bare reference to `B` | Retain qualification |
| Identical text with an indented `\/` list under `/\` | Compare child structure and diagnostic, not token counts |

In exact mode preserve the input's spelling. In canonical mode format generated nodes. Never reflow a junction as generic indentation. A subexpression containing a layout-sensitive list must be parenthesized or re-indented in its new context. Canonicalizing Unicode aliases must be a named policy with tests against the selected tool version.

## PlusCal boundaries

Treat a recognized algorithm as a view of one physical comment range. Do not separately serialize the comment and its parsed overlay. A parser must handle the embedded TLA+ lexical forms and respect the enclosing comment delimiters. Recognize actual algorithm markers, including fair algorithms, only in valid locations. Keep comments that merely discuss the marker intact.

The PlusCal parser owns statements and decides when to request a TLA+ expression. The expression parser consumes nested groups and returns a node and its next token position. It may stop at a caller-approved separator only at the enclosing depth and in the proper grammar context. Avoid splitting statements on every comma or semicolon. Retain the dialect and its punctuation for exact printing.

Start with these distinctions.

- Single assignment versus a multi-assignment with simultaneous updates. Preserve target order and all RHSs.
- Fixed process identity versus membership in a process set. Preserve `fair`, `fair+`, and per-label fairness markings.
- A labeled loop versus two independently labeled statements. Labels delimit steps and cannot be synthesized by a formatter.
- A procedure argument containing a tuple or set versus multiple arguments. Preserve `call`, `return` and `goto` control.
- Optional generated translation and checksums. Retain intact regions verbatim. Expose a stale status on changes affecting translation. Only a trusted external operation may reestablish freshness.

## Parser comparison before expansion

The production reader will follow SwiftParser. The second grammar is an independent comparison for the same inputs.

Run the following small experiment once. Measure effort and correctness using identical immutable inputs. No runtime dependency choice is implied by this experiment.

| Exercise | Native path | Tree-sitter path |
|---|---|---|
| Parse | Implement the first grammar and diagnostics in Swift | Use the pinned grammar with its compatible C runtime in a separate host package |
| Adapt | Emit common typed views directly | Map syntax nodes and gaps between them to the same storage. Keep missing and error nodes. |
| Compare | Project to corpus node names and fields | Use exactly the same projection contract |
| Measure | Clean build, import cost, parse time, tree memory, release at depth | Include runtime and adapter costs, compilation on macOS and Linux, and C dependency disclosure |

Start with Counter, its guard edit and three malformed variants. Add official modules, number, prefix, postfix, infix, junction and EXCEPT tests, then C/P PlusCal samples. Give each case one status among correct structure, expected rejection, unsupported, wrong tree, recovery mismatch, tool disagreement and harness error. Byte fidelity is a separate assertion. A positive syntax test can contain undeclared names. SANY's semantic rejection of such a file does not contradict a valid syntax result.

**Acceptance rule.** Require exact bytes, the expected trees on advertised syntax, and the expected diagnostics on malformed controls. Investigate disagreements first against SwiftParser’s implementation strategy, then the pinned TLA+ reference grammar and SANY behavior. Keep the comparison tool outside the library. Revisit incremental parsing only after a full parse gives the expected tree.
