# Expression and lexical coverage

The inventory follows the RFC's expression alternatives and their supporting productions, including proof references and higher-order arguments. It records the integrated reader through checkpoint 16. The RFC describes grammar coverage, pinned SANY resolves practical token and precedence rules, and the community grammar provides an independent tree vocabulary. [RFC grammar](https://github.com/tlaplus/rfcs/blob/f917f9c83769b99253d04f089fd40a3d9efd1beb/language_standard/grammar/TLAPlus2Grammar.tla#L305-L431) · [SANY JavaCC grammar](https://github.com/tlaplus/tlaplus/blob/308bdb6df1b3f4e3cea97d274c9624d41c70d884/tlatools/org.lamport.tlatools/javacc/tla%2B.jj) · [Tree-sitter grammar](https://github.com/tlaplus-community/tree-sitter-tlaplus/blob/add40814fda369f6efd989977b2c498aaddde984/grammar.js#L472-L511) · [Specifying Systems, chapter 15](https://lamport.azurewebsites.net/tla/book.html).

**Bytes** means the reader retains original spelling and trivia. **Opaque** means the bytes survive recovery in unexpected source. **Expression** under Edit means occurrence replacement or expression rewriting. It does not imply a token-level rename or a collection insertion API. **Generic** recovery retains the unsupported region with a diagnostic. In Independent acceptance, a dash means a matching fixture or official run is still needed. Grammar inspection alone supplies no acceptance result.

## Expressions and their supporting productions

| Production or alternative | Lexical | Construction | Lossless | Typed | Edit | Recovery | Independent acceptance |
|---|---|---|---|---|---|---|---|
| Plain reference, one-segment qualification, named operator application | ASCII | Reference, instance member, nonempty args | Bytes | Reference, qualified kind, call | Expression and arguments | Missing name or closer | Counter, refinement, call projections |
| Chained qualification, arguments on intermediate components | ASCII tokens | — | Opaque tail | — | — | Generic | — |
| Subexpression selection through qualified names, operators, proof references, numbers, `<<`, `>>`, `:`, `@`, or selector arguments | Partial, no proof-shaped token | — | Opaque | — | — | Generic | — |
| Standalone proof step reference | Split punctuation and names | — | Opaque | — | — | Generic | — |
| Nonfix invocation of prefix, infix or postfix operator symbols | ASCII tokens | — | Opaque | — | — | Generic | — |
| `LAMBDA` as a direct operator argument or `WITH` substitution value | Keyword, parameter commas and colon | Nonempty identifier parameters | Bytes | `LambdaExprSyntax` | Body expression | Missing parameter, colon or body | — |
| Bare operator symbols as higher-order arguments or `WITH` values | ASCII and selected Unicode | — | Opaque | — | — | Generic | — |
| Parentheses | Yes | Yes | Bytes | `ParenthesizedExprSyntax` | Expression | Missing expression or closer | Explicit grouping fixtures |
| Prefix operators | RFC expression spellings and four Unicode aliases | Nine identities | Bytes | `PrefixOperatorExprSyntax` | Operand | Missing operand or precedence conflict | Negation projection, translated Counter |
| Infix operators | All RFC ASCII and 61 generated Unicode spellings | 85 identities | Bytes | `InfixOperatorExprSyntax`; period is member access | Operands | Missing operand or precedence conflict | Counter, GH87 and precedence controls |
| Postfix operators | All RFC ASCII | Prime only | Bytes / opaque | `PrimeExprSyntax` | Base | Generic for closure operators | Prime around and inside application projections |
| Label without parameters | ASCII `::` | Yes | Bytes | `LabeledExprSyntax` | Body | Missing name/body, precedence conflict | RFC GH87 |
| Label with parameters or Unicode `∷` | Parameters tokenize; `∷` is unexpected | — | Opaque | — | — | Generic | — |
| Bounded ordinary quantifiers | `\A`, `\E`, `∀`, `∃`, `\in`, `∈` | Names and domain groups | Bytes | `QuantifiedExprSyntax`, `QuantifierBindingSyntax` | Domains and body | Missing name, domain or colon | — |
| Unbounded ordinary quantifiers | `\A`, `\E`, `∀`, `∃` | Identifier list | Bytes | Quantified expression and bindings | Body | Missing name, body or colon | — |
| Temporal quantifiers and tuple introductions | RFC ASCII | — | Opaque | — | — | Generic; unsupported tuple binding | — |
| `CHOOSE` with one identifier, with or without a domain | ASCII | Yes | Bytes | Quantified expression and binding | Domain and body | Missing name, domain or colon | — |
| Finite set enumeration, including empty and nested sets | Yes | Yes | Bytes | `SetEnumerationExprSyntax` | Elements | Missing element and brace | Finite set projection |
| Set filter with one identifier | `\in` and `∈` | Yes | Bytes | `SetFilterExprSyntax` | Domain and predicate | Missing domain, predicate or brace | SANY SetModels |
| Set map with one or more bounded declarations | `\in` and `∈` | Identifier and domain groups | Bytes | `SetMapExprSyntax` | Element and domains | Missing binding, domain or brace | SANY SetModels |
| Set filter or map with tuple introductions | ASCII tokens | — | Opaque | — | — | Unsupported tuple binding | — |
| Function evaluation `f[a, b]` | ASCII | Yes | Bytes | `FunctionEvaluationExprSyntax` | Base and arguments | Missing expression or bracket | Application and prime projections |
| Function constructor `[x \in S \|-> e]` | `\in`, `∈`, `\|->`, `↦` | Single binder | Bytes | `FunctionConstructorExprSyntax` | Domain and body | Missing body or separator; multiple binders unsupported | SANY BracketModels |
| Set of functions `[S -> T]` | `->` and `→` | Yes | Bytes | `FunctionSetExprSyntax` | Domain and range | Missing expression or bracket | SANY BracketModels |
| Record constructor `[field \|-> value]` | `\|->` and `↦` | Nonempty identifier fields | Bytes | `RecordExprSyntax`, `RecordFieldSyntax` | Field expressions | Missing value, separator or bracket | SANY BracketModels |
| Set of records `[field: S]` | ASCII | Nonempty identifier fields | Bytes | `RecordExprSyntax`, `RecordFieldSyntax` | Field expressions | Missing value, separator or bracket | SANY BracketModels |
| Record projection `e.field` | ASCII | Yes | Bytes | `MemberAccessExprSyntax` | Base expression | Missing field identifier | SANY BracketModels |
| `EXCEPT` with ordered updates, field paths and single-expression index components | ASCII | Yes | Bytes | `ExceptExprSyntax`, updates and components | Base, value and index | Missing path or punctuation | Six RFC EXCEPT cases, independent nested update fixture |
| `EXCEPT` index with comma-separated expressions; keyword field names accepted by SANY | ASCII tokens | — | Recovery bytes | — | — | Existing missing bracket/name | — |
| Tuple, including empty tuple | ASCII; Unicode delimiters tokenize | Yes | Bytes in ASCII | Tuple kind and elements | Elements | Missing closer or expression | Refinement |
| Cartesian product chain `\X` / `\times` / `×` | Yes | Canonical `\X` | Bytes | Flat `CartesianProductExprSyntax` | Elements | Missing operand or overlapping precedence | — |
| Always-stuttering expression `[][A]_v` | ASCII and composite `]_` | Named action and frame | Bytes | `AlwaysStutteringExprSyntax`, with expression action and named or tuple frame | Action and frame expressions | Missing action delimiter or frame | Counter and translated Counter |
| Standalone stuttering action `[A]_v` | ASCII and composite `]_` | — | Opaque | — | — | Generic | — |
| Nonstuttering action `<<A>>_v` | ASCII; Unicode composite closer missing | — | Opaque | — | — | Generic | — |
| Weak and strong fairness `WF_` / `SF_` | Prefix boundaries missing | — | Opaque | — | — | Generic | — |
| `IF` / `THEN` / `ELSE` | Yes | Yes | Bytes | `IfThenElseExprSyntax` | Branches and condition | Missing branch or keyword | — |
| `CASE` arms and optional final `OTHER` | `[]`/`□`, `->`/`→` | Ordered nonempty arms | Bytes | `CaseExprSyntax`, `CaseArmSyntax` | Conditions and values | Missing arrow or arm expression, invalid `OTHER` placement | SANY CaseBranches and CaseMissingArrow |
| `LET` nullary or parameterized named definitions and `IN` body | Yes | Definitions with identifier or named operator parameters | Bytes | `LetInExprSyntax` and operator parameter signatures | Definition bodies and result | Missing body or `IN` | Nullary LET projection |
| `LET` indexed function definitions | `\in` and `∈` | Grouped names and multiple domains | Bytes | `LetInExprSyntax.functionDefinitions`, `FunctionDeclSyntax.bindings` | Domains, definition bodies and result | Missing domain, bracket or body | SANY IndexedLet and IndexedLetMissingBracket |
| `LET` with tuple binders, fixity operators, module definitions or `RECURSIVE` | ASCII tokens | — | Opaque | — | — | Unsupported tuple binding or local definition | — |
| Aligned conjunction and disjunction lists | ASCII and selected Unicode | Infix conjunction builder only | Bytes | Bullets and items | Item expressions | Missing item and indentation | RFC `jlist.txt`, including GH87 |
| Decimal naturals and binary, octal and hexadecimal integers | Yes | Canonical `UInt` | Bytes | `IntegerLiteralExprSyntax` | Expression | Invalid base digits | Leading-zero projection |
| Decimal reals with digits before and after the decimal point | Three tokens | — | Opaque | — | — | Generic | — |
| String | One lexeme, encoded escapes retained | Token only | Bytes | `StringLiteralExprSyntax` | Expression | Invalid escape, newline or EOF before close | — |
| `TRUE` and `FALSE` | Keyword | Yes | Bytes | `BooleanLiteralExprSyntax` | Expression | Expression recovery | RFC theorem after submodule |
| Primitive set names `BOOLEAN`, `STRING` | Keywords | Yes | Bytes | `BuiltinSetExprSyntax` | Expression | Expression recovery | SANY SetModels |
| Number set names `Nat`, `Int`, `Real` | Identifiers; glyphs absent | Reference | Bytes | `DeclReferenceExprSyntax` | Reference expression | Unexpected scalar for glyph variants | — |
| Previous value `@` | Yes | Yes | Bytes | `PreviousValueExprSyntax` inside replacement values | Expression | Rejects use outside the scoped value | RFC EXCEPT and nested updates |

Bounded declarations also appear in function-definition heads, proof `TAKE` and `PICK`, and the set/function productions above. Indexed LET definitions accept grouped names, separate binding groups and nested domains. The module reader's indexed definition and bracket function constructor still read one name and domain each. Tuple introductions remain open. [RFC supporting productions](https://github.com/tlaplus/rfcs/blob/f917f9c83769b99253d04f089fd40a3d9efd1beb/language_standard/grammar/TLAPlus2Grammar.tla#L120-L219) · [Tree-sitter binding and collection productions](https://github.com/tlaplus-community/tree-sitter-tlaplus/blob/add40814fda369f6efd989977b2c498aaddde984/grammar.js#L619-L750).

`LAMBDA` enters through SANY's operator-or-expression production. Its body reads an ordinary expression and leaves the next argument or substitution comma to the caller. Standalone expressions, function subscripts and parenthesized wrappers follow ordinary expression grammar. Native controls exercise rejection of LAMBDA in each of those positions. [SANY substitution grammar](https://github.com/tlaplus/tlaplus/blob/308bdb6df1b3f4e3cea97d274c9624d41c70d884/tlatools/org.lamport.tlatools/javacc/tla%2B.jj#L2220-L2243) · [SANY operator arguments](https://github.com/tlaplus/tlaplus/blob/308bdb6df1b3f4e3cea97d274c9624d41c70d884/tlatools/org.lamport.tlatools/javacc/tla%2B.jj#L3230-L3280).

## Lexical productions and operator inventory

| Lexical production | Lexical | Construction | Lossless | Typed | Edit | Recovery | Independent acceptance |
|---|---|---|---|---|---|---|---|
| ASCII letters, digits and underscore in names; at least one letter | Yes | `IdentifierSyntax` | Bytes | Identifier token | Where enclosing API exposes replacement | Invalid underscore/digit name diagnosed | Counter names and ranges |
| Reserved words | RFC except `DEFS`, `WF_`, `SF_`; additionally reserves `TRUE`, `FALSE`, `BOOLEAN`, `STRING` | Token | Bytes | Keyword token | Enclosing syntax only | Grammar-specific | — |
| `WF_`/`SF_` followed by a name tail | Reads as one identifier | Token | Bytes | Incorrect fairness boundary | — | Generic | — |
| Decimal naturals, based naturals in both marker cases | Yes | Canonical integer or arbitrary token text | Bytes | Integer token | Expression | Capped digit diagnostics | Counter and leading zeros |
| Decimal real | Integer, dot, integer; preserves `..`/`...` longest match | Token sequence only | Bytes | — | — | Generic | — |
| Quoted strings and escapes `\\`, `\"`, `\n`, `\t`, `\r`, `\f` | Yes | Token | Bytes | String token | Expression | Bounded invalid-escape, invalid-UTF-8 and unterminated diagnostics | — |
| Proof reference `<n>name`, `<*>name`; beginning step `<n>`, `<*>`, `<+>` with optional name/periods | Split tokens | Token sequence only | Bytes | — | — | Recognizes contiguous step-start boundaries; structured proofs unsupported | — |
| Punctuation, comma and delimiter runs of at least four dashes/equalities | ASCII longest match | Token | Bytes | Punctuation or delimiter token | Enclosing syntax only | Missing tokens synthesized | RFC module delimiters and GH87 |
| Line comment, nested block comment, space/tab, LF/CRLF/CR, initial UTF-8 BOM | Trivia | Leading bytes | Bytes | Trivia bytes | Travels with following token | Unterminated block, invalid UTF-8 | Counter byte reconstruction, unterminated-comment disagreement |
| Unicode operators, delimiters and predefined sets | Partial scalar table; number-set glyphs absent | Token | Bytes | Alias identity only when parser maps it | Expression for recognized aliases | Unexpected scalars retain exact byte spans | — |
| Malformed UTF-8 and unrecognized bytes / scalars | Unexpected token or trivia bytes | — | Bytes | Recovery token | — | Diagnostic cap | Native mutation controls |

RFC token forms and the SANY lexer differ at several boundaries. SANY splits `WF_`/`SF_` from the following expression and recognizes number-set glyphs `ℕ`, `ℤ`, `ℝ` as identifiers. The book treats `TRUE`, `FALSE`, `BOOLEAN` and `STRING` as predefined names. The community grammar gives these names dedicated nodes and permits a leading-dot real, while the RFC requires a leading digit. SANY's real production assembles numeral, dot and numeral in the parser. [RFC lexical definitions](https://github.com/tlaplus/rfcs/blob/f917f9c83769b99253d04f089fd40a3d9efd1beb/language_standard/grammar/TLAPlus2Grammar.tla#L7-L90) · [SANY lexical rules](https://github.com/tlaplus/tlaplus/blob/308bdb6df1b3f4e3cea97d274c9624d41c70d884/tlatools/org.lamport.tlatools/javacc/tla%2B.jj#L1012-L1183) · [SANY number production](https://github.com/tlaplus/tlaplus/blob/308bdb6df1b3f4e3cea97d274c9624d41c70d884/tlatools/org.lamport.tlatools/javacc/tla%2B.jj#L3110-L3132) · [Tree-sitter literals](https://github.com/tlaplus-community/tree-sitter-tlaplus/blob/add40814fda369f6efd989977b2c498aaddde984/grammar.js#L544-L602).

| Fixity and vocabulary | Typed inventory or gap |
|---|---|
| Bound prefix | Nine identities. Aliases are `~` → `\lnot`, `\neg`, `¬` · `-` → `−` · `[]` → `□` · `<>` → `◇`. `DOMAIN`, `ENABLED`, `SUBSET`, `UNCHANGED` and `UNION` use their keyword spellings. |
| Standalone prefix | RFC uses `-.` for negation here. All ASCII spellings tokenize. Higher-order references and nonfix calls remain unsupported. |
| Arithmetic, comparisons and logical aliases | `..` → `‥` · `\cap` → `\intersect`, `∩` · `\cup` → `\union`, `∪` · `:=` → `≔` · `::=` → `⩴` · `/=` → `#`, `≠` · `<=` → `=<`, `\leq`, `≤` · `>=` → `\geq`, `≥` · `\in` → `∈` · `\notin` → `∉` · `\subseteq` → `⊆` · `\cdot` → `⋅` · `/\` → `\land`, `∧` · `\/` → `\lor`, `∨` · `<=>` → `\equiv`, `⇔`, `≡` · `~>` → `↝` · `=>` → `⇒` |
| Symbolic aliases | `-+->` → `⇸` · `...` → `…` · `\|\|` → `‖` · `??` → `⁇` · `!!` → `‼` · `\|-` → `⊢` · `\|=` → `⊨` · `-\|` → `⊣` · `=\|` → `⫤` |
| Named infix aliases | `\oplus` → `(+)`, `⊕` · `\ominus` → `(-)`, `⊖` · `\odot` → `(.)`, `⊙` · `\oslash` → `(/)`, `⊘` · `\otimes` → `(\X)`, `⊗` · `\uplus` → `⊎` · `\sqcap` → `⊓` · `\sqcup` → `⊔` · `\div` → `÷` · `\wr` → `≀` · `\star` → `⋆` · `\o` → `\circ`, `∘` · `\bigcirc` → `◯` · `\bullet` → `●` · `\prec` → `≺` · `\succ` → `≻` · `\preceq` → `⪯` · `\succeq` → `⪰` · `\sim` → `∼` · `\simeq` → `≃` · `\ll` → `≪` · `\gg` → `≫` · `\asymp` → `≍` · `\subset` → `⊂` · `\supset` → `⊃` · `\supseteq` → `⊇` · `\approx` → `≈` · `\cong` → `≅` · `\sqsubset` → `⊏` · `\sqsubseteq` → `⊑` · `\sqsupset` → `⊐` · `\sqsupseteq` → `⊒` · `\doteq` → `≐` · `\propto` → `∝` |
| Postfix | ASCII `'` is typed. `^+`, `^*`, `^#` and Unicode `′` tokenize. The latter four spellings have no postfix parser. |

The lexer recognizes all 101 RFC ASCII infix spellings. The generated table covers 100 ASCII and 61 Unicode spellings over 85 identities. The remaining period spelling is typed as dedicated postfix member access. Cartesian products `\X`, `\times` and `×` use a separate flat n-ary node with SANY's binding interval of 100–130. The parser preserves mixed spellings within a chain and keeps explicitly parenthesized products nested. Map arrow `↦` and function-set arrow `→` have typed bracket contexts. `∷` is unexpected, while `←`, `≜`, `⟨` and `⟩` tokenize with incomplete grammar alias support. The pinned community grammar also lists alternatives such as `⟶` and `⟹` outside the current lexer table. [Generated operator source](../CodeGeneration/Sources/generate-tlaplus-syntax/main.swift) · [SANY operator intervals and aliases](https://github.com/tlaplus/tlaplus/blob/308bdb6df1b3f4e3cea97d274c9624d41c70d884/tlatools/org.lamport.tlatools/src/tla2sany/parser/Operators.java) · [Tree-sitter operator rules](https://github.com/tlaplus-community/tree-sitter-tlaplus/blob/add40814fda369f6efd989977b2c498aaddde984/grammar.js#L845-L1048).

## Porting opportunities and evidence

1. Extend the operator-or-expression entry to bare operator symbols. `KeyValueStore/Util.tla` now reaches a standalone `\intersect` argument. Qualified operators need their own controls.
2. Split `WF_` and `SF_` before reading the frame and action. `InnerSerial.tla` and `ACP_SB.tla` exercise weak fairness with tuple subscripts. `SimplifiedFastPaxos/Paxos.tla` exercises strong fairness. Standalone `[A]_v` and `<<A>>_v` need dedicated cases.
3. Reuse the indexed LET binding frames for multiple binders in module function heads and bracket function constructors. Extend tuple introductions and multi-expression `EXCEPT` path indices with their own delimiter and recovery controls.
4. Cover local `RECURSIVE` and fixity declarations. Remaining local-definition failures include the recursive declaration in `Hanoi_anim.tla` and symbolic parameter in `ProtoReals.tla`.

The quantifier, bracket, set, parameterized LET, CASE, indexed LET and LAMBDA checkpoints passed 122, 137, 153, 165, 177, 187 and 199 tests in each of Debug and Release, respectively. The structural comparison matched 32 native structures and rejected 8 negative inputs. Tree-sitter matched the positive structures and differed on four negative controls, including non-associative equality and outdented junction parentheses. The seven shared grammar models matched all three positive structures and all four expected diagnostics. Indexed LET recovery inserts a missing closing bracket before the defining operator even after an earlier local definition.

SANY accepted `BracketModels.tla`, `SetModels.tla`, `CaseBranches.tla` and `IndexedLet.tla`. It rejected `CaseMissingArrow.tla` and `IndexedLetMissingBracket.tla`, whose omitted tokens are the branch arrow and closing bracket. The native recovery tests check that the missing tokens are synthesized, following arms and declarations remain available, and every original byte is preserved.

The Examples survey recorded strict native parses for 205 of 420 files at checkpoint 12, 231 at checkpoint 13, 240 at checkpoint 14, 254 at checkpoint 15 and 260 at checkpoint 16. These counts cover complete native syntax trees. First diagnostics measure the next feature each file reaches. The conformance corpus and commands are in the [reader harness](../Tools/Conformance/README.md). [Broader reader coverage](Coverage.md) records the historical checkpoints.
