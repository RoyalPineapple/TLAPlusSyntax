# TLAPlusSyntax

**Architecture and design for the independent Swift package**

**Project rule.** Follow SwiftSyntax first. Port its components directly where practical. Keep naming, initialization, traversal, layout and parser conventions familiar to Swift contributors. Document a deviation only when the TLA+ grammar or a concrete implementation constraint requires one. The [port policy](Documentation/SwiftSyntax.md) supersedes earlier implementation options below. See [README](README.md) for what runs today.

Build, inspect, transform and reproduce TLA+ source from Swift. Give PlusCal its own statement grammar, share TLA+ expressions, and treat TLC configuration as a separate document. A compiler author should be able to work with SwiftSyntax and TLAPlusSyntax in a single Swift function without converting a subtree to a string to pass it to the next function.

The examples below use the public package. [Delivery plan](Documentation/Plan.md) gives the build order, [language engineering](Documentation/Grammar.md) specifies parsing and printing, [integration](Documentation/Integration.md) works through a real consumer, and [references](Documentation/References.md) identifies source files to study before writing anything.

## 1. Decisions

| Question | Decision | Rationale |
|---|---|---|
| What is the primary product? | A source-accurate, immutable syntax tree with typed construction and inspection. | Generators, parsers and editors must be able to exchange the same nodes. |
| How do we get value quickly? | Deliver a small module that can be built, inspected, locally edited, parsed and checked independently before broadening the grammar. | A renderer alone makes the hard problems of lossless editing and precedence easy to defer. |
| Which language owns meaning? | The calling compiler owns its typed IR. TLA+ tools resolve and check TLA+. | An identifier token carries spelling. Its meaning depends on its lexical and module environments. |
| What do we borrow? | Port the corresponding SwiftSyntax components at a recorded revision. | Use the same interfaces and source organization with independent release scheduling. |
| What runs in a client? | Pure Swift construction, storage and printing. Parsers and builders are separate products. Java tools run only in development checks. | A model exporter should never have to install Java or a Swift compiler plugin just to print a tree. |
| How do we parse? | Port SwiftParser infrastructure and compare against Tree-sitter on identical fixtures. | Keep the production architecture aligned with SwiftSyntax. Use the independent grammar for differential testing. |
| Do we support PlusCal? | Yes, from the storage and source-map design onward. Start with C-syntax generation, retain both dialects, add typed parsing for both. | PlusCal is embedded in a TLA+ comment but contains TLA+ expressions. Both views must share source positions. |
| Where does CFG fit? | A sibling syntax module with a dedicated grammar. | TLC command values, overrides, and selections differ from TLA+ definitions. |
| What validates output? | Published syntax cases, independent reference tools, immutable sample modules and discriminating changes. | A parse/print round trip alone can preserve any string while understanding nothing. |

**[Permanent scope](Documentation/Plan.md#permanent-scope).** Keep the package syntax-only. Semantic analysis, name resolution, type checking, model checking, proof checking, translation, compilation, evaluation, a runtime, a language server and an opinionated formatter are outside the project.

## 2. Package boundaries

The seven library products each expose one target. The three syntax
products support construction, traversal and printing without a parser.
[Package manifest](Package.swift)

| Target | Direct project dependencies | Responsibility |
|---|---|---|
| `TLAPlusSyntax` | none | Byte storage, token/trivia, positions, diagnostics, expression and module nodes, traversal, structural builders, exact printing |
| `TLAPlusParser` | TLAPlusSyntax | Lexer, layout, expression and module parsing, recovery, strict entry points |
| `TLAPlusSyntaxBuilder` | TLAPlusSyntax, TLAPlusParser | Typed expression templates, authored layout and checked edits |
| `PlusCalSyntax` | TLAPlusSyntax | Algorithms, statement nodes, labels, processes, typed algorithm-to-comment embedding |
| `PlusCalParser` | PlusCalSyntax, TLAPlusParser, TLAPlusSyntax | C/P dialect parsing, embedded expression handoff, region discovery |
| `TLCSyntax` | TLAPlusSyntax | Configuration tokens, values, bindings and directives |
| `TLCParser` | TLCSyntax, TLAPlusParser, TLAPlusSyntax | Configuration parsing and recovery with the shared lexer |

`CodeGeneration/` maintains generated sources. The development checks
under `Tools/Conformance/` run reference tools and
`Tools/Compatibility/` compiles the client that imports SwiftSyntax
alongside this package. TLA+ keeps the original algorithm comment as
trivia. PlusCal opens it as a positioned overlay or builds one typed
comment for TLA+ assembly. [PlusCal comment and module assembly](Documentation/PlusCalAssembly.md)

## 3. The public experience

### Construct a module without parsing

```swift
import TLAPlusSyntax

let count = try IdentifierSyntax(validating: "count")
let value = ExprSyntax.reference(count)
let limit = ExprSyntax.integer(3)

let counter = try ModuleSyntax(name: "Counter") {
    try ExtendsDeclSyntax("Naturals")
    try VariablesDeclSyntax([count])
    try OperatorDeclSyntax("Init", body: .equal(value, .integer(0)))
    try OperatorDeclSyntax("Next", body: .conjunction([
        .lessThan(value, limit),
        .equal(.prime(value), .add(value, .integer(1)))
    ]))
    try OperatorDeclSyntax("TypeOK", body: .member(value, .range(.integer(0), limit)))
}

let output = counter.description
```

The constructor validates dynamic names and the static names in the example. Schema constructors enforce token categories and child counts. Construction of an invalid identifier reports the offending spelling and an offset. A string value constructor escapes contents exactly once. Numeric literal spelling survives parsing even when the value exceeds a machine integer. Negative numbers are syntax with unary negation. No implicit Swift Int64 arithmetic belongs in the generic library.

### Parse and inspect an existing file

```swift
import TLAPlusParser
import TLAPlusSyntax

let result = TLAPlusParser.Parser.parse(source: text)
for diagnostic in result.diagnostics { print(diagnostic.range, diagnostic.message) }
let module = try result.requireSingleCompleteModule()
for op in module.operatorDeclarations {
    print(op.name.text, op.body.kind, op.body.trimmedRange)
}
```

`parse(source:)` returns a source file even when errors are present.
Check completeness before treating a single module as fully parsed. Use
`parseDocument(source:)` for a file with surrounding prose or sibling
modules. A module's declaration list contains its direct members, and a
visitor can descend into nested members. Recovery retains unsupported
source with diagnostics. [Reading and editing](README.md#reading-and-editing)

### Transform and render

```swift
let changed = try module.replacing(expressionID, with: replacement)
let exactBytes = changed.syntaxTextBytes
```

Untouched bytes survive a local edit exactly. Replacing a node retains its surrounding trivia by default. Moving a block with meaningful indentation requires explicit re-layout. A node ID from another revision is rejected. Replacing one occurrence does not replace equal subtrees elsewhere. A visitor named `renameIdentifierTokens` must make no promises about capture-free renaming. Semantic rename requires a separate binding analysis.

### Use alongside SwiftSyntax

```swift
import SwiftSyntax
import TLAPlusSyntax

struct LoweredCondition {
    let swift: SwiftSyntax.ExprSyntax
    let tla: TLAPlusSyntax.ExprSyntax
}
```

The two trees coexist through qualified types and ordinary Swift structures. Never claim conformance to SwiftSyntax's internal node protocols. Never embed TLA+ tokens as Swift identifiers or coerce one expression type into the other. See [the bridge](Documentation/Integration.md) for paired emission, interpolation and coordinate conversion.

## 4. Representation and invariants

### One tree, two entry paths

A parser produces present tokens, comments, whitespace, missing tokens and unexpected material. A structural builder produces present tokens and canonical separators. Both construct the same node kinds in the same child order. A syntax wrapper is a view into immutable storage. A builder call must work without invoking a parser. A parsed template is a convenience on top of the parser.

Use three layers.

1. **Bytes.** An immutable UTF-8 buffer with a document identity, revision and lazy line index. Each token refers to a byte slice or owns generated bytes. Preserve raw bytes, CRLF, tabs, normalization form, file prefix and suffix. A byte-oriented API must preserve undecodable bytes and emit a diagnostic. A Swift String description can be lossy for invalid UTF-8.
2. **Raw nodes.** A compact kind, ordered children and cached full byte length. Tokens have a kind, raw spelling, presence and trivia. A missing token contributes zero bytes. Unexpected tokens retain their bytes. Avoid materializing the full text of every subtree.
3. **Typed views.** `Syntax`, `TokenSyntax`, `ExprSyntax`, `DeclSyntax` and generated wrappers such as `IfThenElseExprSyntax`. A view carries a root and a path or equivalent cursor. Derive position from the root and preceding lengths. Avoid strong parent cycles.

Start with safe Swift value types and indexed buffers. Make raw storage replaceable. Benchmark before importing an unsafe allocation strategy. A deep tree must survive creation, walking, rewriting, serialization **and destruction**. An iterative visitor alone cannot prevent recursive release of a deeply nested reference tree. Use SwiftSyntax’s raw layout, arena and positioned tree split. Keep stack safety under test. Importing an existing tree must not copy all descendants once per ancestor. Build bottom-up in a shared builder or import each foreign subtree once per construction session. Preserve occurrence identity even when backing storage is shared.

### Identity has four meanings

| Identity | Example | Lifetime |
|---|---|---|
| Byte equality | Two files contain exactly the same bytes | Across process boundaries |
| Structural equivalence | Two additions have the same operands after an explicit trivia policy | Named comparison policy |
| Occurrence | The left `x` and right `x` in `x + x` | Document revision and child path |
| Binding | Both `x` tokens resolve to the same declaration | Supplied by a semantic consumer |

Keep comparison functions explicit. Swift String equality can equate different Unicode encodings. Use byte equality to establish losslessness. Never use text, object address or subtree hash as a persistent declaration ID. For missing siblings at one byte offset use a distinct path. Occurrence IDs are stable during a read of one immutable tree. An edit returns a new root and can optionally return an old-to-new occurrence mapping.

### Coordinates and origins

Use zero-based half-open UTF-8 ranges for storage and edits. User-facing line/column conversion goes through an explicit encoding and tab policy. Convert external tool positions only with tested adapters. Maintain offsets for both the entire token and its spelling excluding trivia. Distinguish the generated file from its authored origin. Source maps use opaque client keys and a sequence of emitted ranges per occurrence. Synthetic punctuation may have a parent origin or none. Build maps while writing bytes, after final formatting.

### Error behavior

Diagnostics carry a stable code, severity, primary span, optional related spans and safe edits. Model syntax errors, unsupported features and resource limits separately. Recovery must consume input, change parse state or terminate. Cap diagnostics independently of retaining the input. All parse paths must preserve source bytes even when no complete module is available. Formatting incomplete input is opt-in and must never silently discard unexpected text.

## 5. Generate the repetitive code

Study SwiftSyntax's [schema, templates and validation tests](Documentation/References.md). Build a small development-only generator. Start with a layout node, a collection and a choice. Validate these before generating hundreds of declarations.

```swift
Layout(.ifThenElseExpr, base: .expr, children: [
    .token("ifKeyword", .ifKeyword),
    .node("condition", .expr),
    .token("thenKeyword", .thenKeyword),
    .node("thenExpression", .expr),
    .token("elseKeyword", .elseKeyword),
    .node("elseExpression", .expr)
])
```

One record supplies node kinds, allowed children, spelling conveniences, optionality, documentation, field names for diagnostics, accessors, replacements, casting, visitor and rewriter dispatch, structural validation, builder overloads and fixtures. List nodes specify separator ownership, minimum arity and trailing separator policy. A choice explicitly enumerates alternatives. Generate Swift code into version control so a package consumer never runs the generator. Check deterministic regeneration in a separate job.

The grammar and the schema solve different problems. A parser consumes tokens and decides between ambiguous productions. The schema describes the resulting tree. Generate token and operator tables from reviewed data, keep grammar decisions explicit, and do not assume a declarative node table is a parser.

### Construction order

- Build the minimal schema and one generated node end to end. Keep the handwritten bootstrap small enough to delete in one change.
- Generate expression and declaration wrappers, list builders and visitors. Handwrite the layout-sensitive printer and precedence resolver.
- Add regions for PlusCal and translation markers. Generate statement wrappers with the same machinery.
- Add configuration nodes with dedicated token choices.
- Consider a shared general-purpose generator only after two real languages exercise it.

## 6. Visitor and rewrite contract

`SyntaxVisitor` uses iterative source-order traversal with typed
`visit` and `visitPost` callbacks. `skipChildren` keeps the matching
post-visit. Walk an explicitly opened algorithm with
`PlusCalSyntaxVisitor`, and a configuration with `TLCSyntaxVisitor`.

`SyntaxRewriter` applies expression callbacks in postorder and reuses
unchanged storage. Its module overload retains the original revision for
a no-op. Use the builder's `rewriteChecked(_:)` for checked grafts,
comment preservation and module layout validation. Occurrence edits
validate the target against the current tree. The caller owns name binding
and capture checks. Editing an embedded algorithm marks the retained
translation stale. [Module rewriting](README.md#rewriting-expressions-throughout-a-module)

## 7. Why this is worth building independently

A TLA+ tool can adopt just the reader, rely on the printer, generate a specification, inspect a translated algorithm, or build editor features. A Swift compiler can keep syntax outside its type checker and keep its Swift-only application runtime small. An external Swift project should be able to compile the minimal example without a checkout of any particular modeling framework.

The first serious adoption decision belongs after a typed refinement edit, a PlusCal translation, and a lossless parser comparison. Keep the package independent even if a future consumer decides against integrating it.
