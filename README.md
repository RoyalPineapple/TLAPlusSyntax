# TLAPlusSyntax

A SwiftSyntax-style package for reading, constructing and editing TLA+, PlusCal and TLC configuration files. Each occurrence has a position in the source. Printing a parsed file preserves its bytes, including comments, line endings and malformed input.

The seven library products have no external dependencies. The syntax products work independently of the parsers. See [supported syntax](#supported-syntax) for the grammar matrices and documented reference-tool differences.

## Scope

TLAPlusSyntax represents, parses, constructs, traverses, edits and prints TLA+, PlusCal and TLC configuration source. A successful parse says only that the input fits the supported grammar. For example, a list of substitutions retains repeated targets in order. Deciding what a name refers to, whether a substitution is valid or whether a proof holds belongs to other tools.

The package reports syntax errors and recovers malformed source. Its products perform no type checking, name resolution, semantic analysis, proof or model checking, translation, compilation or evaluation. They have no runtime dependency on Java, TLC, SANY or SwiftTLA. Development checks may compare the printed source with independent reference tools.

A language server and an opinionated formatter are outside the [project scope](Documentation/Plan.md#permanent-scope). Builders provide spacing for new nodes. Printing a parsed tree preserves the original layout.

## Release status

[0.1.0](https://github.com/RoyalPineapple/TLAPlusSyntax/releases/tag/0.1.0) is the feature-complete beta for the [documented grammar](Documentation/Coverage.md). The package is in maintenance. Fixes go into 0.1.x. Public API changes require a demonstrated need and a new minor release. Pin an exact version during the beta and follow the [migration notes](https://github.com/RoyalPineapple/TLAPlusSyntax/releases) when upgrading. See the [maintenance plan](Documentation/Plan.md#api-changes) for the API policy.

## Example

```swift
import TLAPlusSyntax

let count = try IdentifierSyntax(validating: "count")
let value = ExprSyntax.reference(count)
let module = try ModuleSyntax(name: "Counter") {
  try ExtendsDeclSyntax("Naturals")
  try VariablesDeclSyntax([count])
  try OperatorDeclSyntax("Init", body: .equal(value, .integer(0)))
  try OperatorDeclSyntax("Next", body: .equal(.prime(value), .add(value, .integer(1))))
}

print(module, terminator: "")
```

The [external client](Examples/Counter/Sources/Counter/main.swift) adds a guard and an invariant. Its `SyntaxVisitor` matches `InfixOperatorExprSyntax` and selects the right operand as `IntegerLiteralExprSyntax`. The edit uses that node's `SyntaxIdentifier`. The same literal in the invariant remains unchanged. [Refinement.swift](Examples/Counter/Sources/Counter/Refinement.swift) builds a second module and a named instance with a substitution.

```sh
swift test
swift run --package-path Examples/Counter Counter
swift run --package-path Examples/Counter Counter --change-guard
CodeGeneration/generate.sh --check
```

## Expression builders

Add the `TLAPlusSyntaxBuilder` product alongside `TLAPlusSyntax` for validated expression templates and list builders.

```swift
import TLAPlusSyntax
import TLAPlusSyntaxBuilder

let lhs = ExprSyntax.add(.integer(1), .integer(2))
let rhs = ExprSyntax.integer(3)
let product = try ExprSyntax(validating: "\(lhs) * \(rhs)")
let tuple = ExprSyntax.tuple {
  product
  for number in UInt(4)...6 { ExprSyntax.integer(number) }
}
print(tuple)
// <<(1 + 2) * (3), 4, 5, 6>>
```

Every interpolation takes an `ExprSyntax`. The builder puts parentheses around it, parses one expression, and checks that each inserted group has the original syntax at the expected UTF-8 range. A comment or string cannot silently absorb a hole. Literal fragments are TLA+ source. Use typed nodes for dynamic content. Final whitespace is dropped and trailing comments produce a diagnostic because the expression has no end-of-file token to own them.

The same list builder works with `OperatorApplicationExprSyntax(base:)` and `FunctionEvaluationExprSyntax(base:)`. Tuples can be empty. Calls and function evaluations require at least one argument.

### Choosing a written spelling

When building new declarations, choose the singular keyword with
`spelling: .variable` or `spelling: .constant`. The default is plural.
When rebuilding parsed declarations, pass their `spelling` property to
retain the keyword. A checked operator reference selects a prefix or infix alias.

```swift
import TLAPlusSyntax

let x = try IdentifierSyntax(validating: "x")
let variables = try VariablesDeclSyntax([x], spelling: .variable)
let domain = PrefixOperatorExprSyntax(operator: .domain, operand: .reference(x))
let comparison = try InfixOperatorExprSyntax(
  leftOperand: domain.expression,
  operator: OperatorReferenceExprSyntax(validatingSpelling: "#"),
  rightOperand: .integer(1),
  grouping: .byPrecedence
)
print(variables)   // VARIABLE x
print(comparison)  // DOMAIN x # 1
```

The grouping option uses the grammar's precedence rules. Explicit
parentheses in the supplied operands remain part of the tree.

### Preserving a junction's layout

The column of a TLA+ bullet can determine which list it belongs to.
`TLAPlusSyntaxBuilder` checks the list and the assembled operator definition
by parsing their bytes and comparing the resulting trees with the supplied nodes.

```swift
import TLAPlusSyntax
import TLAPlusSyntaxBuilder

let indent: Trivia = [.newlines(1), .spaces(4)]
let conditions = try JunctionListExprSyntax(junction: .and, authoredItems: [
  JunctionListItemLayout(.boolean(true), bulletTrivia: indent, elementTrivia: .space),
  JunctionListItemLayout(.boolean(false), bulletTrivia: indent, elementTrivia: .space),
])
let check = try OperatorDeclSyntax("Check", body: conditions.expression, bodyTrivia: [])
print(check)
// Check ==
//     /\ TRUE
//     /\ FALSE
```

Here each bullet starts on a new line. The first bullet supplies the
line break after `==`, so `bodyTrivia` is empty.

For an inline first bullet, supply the zero-based column immediately
before its leading trivia. In `Check ==` that column is 8. The space before
the first bullet places it at column 9, where the second bullet must align.
Columns count Unicode scalars and use eight-column tab stops. Source
ranges still use UTF-8 byte offsets.

```swift
import TLAPlusSyntax
import TLAPlusSyntaxBuilder

let inline = try JunctionListExprSyntax(
  junction: .and,
  authoredItems: [
    JunctionListItemLayout(.boolean(true), bulletTrivia: .space, elementTrivia: .space),
    JunctionListItemLayout(.boolean(false), bulletTrivia: [.newlines(1), .spaces(9)], elementTrivia: .space),
  ],
  startingColumn: 8
)
let definition = try OperatorDeclSyntax("Check", body: inline.expression, bodyTrivia: [])
print(definition)
// Check == /\ TRUE
//          /\ FALSE
```

For other layouts, `ExprSyntax.tuple` accepts one `elementTrivia` entry per
element and separate `closingTrivia`. `FunctionConstructorExprSyntax` accepts
`bodyTrivia` after `|->`. The checked `InfixOperatorExprSyntax` initializer
accepts `operatorTrivia` and optional `rightOperandTrivia`. These prefixes
precede any trivia already on the supplied nodes.

To remove parentheses,
pass the IDs of selected `ParenthesizedExprSyntax` nodes in the current
definition to `try check.removingParentheses(at: ids)`. This throws if
removal would change the remaining tree, merge tokens or discard trivia
before a closing parenthesis. For example, an ungrouped quantifier can
absorb a following inline conjunction.

After composing or editing a module, call `try module.validatingLayout()`
to check the final bullet columns in context. This reparses the entire
module once and returns the original revision on success. A leading space
added during insertion can shift the first inline bullet without moving
the next one, changing how the parser groups them.

## Reading and editing

```swift
import TLAPlusParser
import TLAPlusSyntax

func read(_ bytes: [UInt8]) throws -> ModuleSyntax {
  let file = Parser.parse(source: bytes)
  for issue in file.diagnostics { print(issue.range, issue.message) }
  return try file.requireSingleCompleteModule()
}
```

Use `file.syntaxTextBytes` for exact recovery, including malformed UTF-8. A strict module read requires exactly one complete module. Use the document parser for files with multiple modules or surrounding text. See the [module and proof matrix](Documentation/ModuleCoverage.md) and [expression matrix](Documentation/ExpressionCoverage.md) for individual productions and limitations. The parser caps diagnostics at 100 and group nesting at 128.

The [Reader](Examples/Reader) client inspects the typed guard and invariant, reconstructs the source from token bytes, replaces the guard occurrence and reparses the result. The [comparison tool](Tools/Conformance) checks independent syntax trees and named errors. See [coverage](Documentation/Coverage.md) for precise limitations.

### Rewriting expressions throughout a module

`SyntaxRewriter` visits present tokens, expressions and supported definitions
in postorder. The callbacks for ordinary, prefix, infix and postfix operator
definitions and indexed functions see their updated children. This includes
definitions inside `LET`. Returned replacements are never revisited.
Return the original node to keep it. A no-op keeps the module's revision.

A token callback can change the spelling within its role. It retains the
target's leading trivia. Renaming a definition leaves references elsewhere
untouched. [Token and definition controls](Tests/TLAPlusSyntaxBuilderTests/TokenAndDeclarationRewriteTests.swift)

```swift
import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder

final class ReplaceOne: SyntaxRewriter {
  override func visit(_ node: IntegerLiteralExprSyntax) -> ExprSyntax {
    node.literal.text == "1" ? .integer(2) : node.expression
  }
}

let source = "---- MODULE Demo ----\nLimit == (* keep *) 1\n====\n"
let original = try Parser.parse(source: source).requireSingleCompleteModule()
let edited = try ReplaceOne().rewriteChecked(original)
print(edited.description)
// Limit == (* keep *) 2
```

Use `rewriteChecked(_:)` from `TLAPlusSyntaxBuilder` when every replacement
must fit its role and preserve comments. It checks each replacement and
reparses the completed module to verify its layout. The lower-level
`rewrite(_:)` in `TLAPlusSyntax` leaves invalid operator names and edits
that would merge adjacent tokens unchanged. It can discard comments inside
replaced expressions and skips modules with source diagnostics.

In compact source such as `DOMAIN(x)`, replacing the entire `(x)` with a
bare `y` would produce the single identifier `DOMAINy`. Direct module edits
and checked rewrites throw `ModuleAssemblyError.unseparatedTokens` for this
case. Select just `x` or supply `.parentheses(.reference(y))` to keep
`DOMAIN(y)`. Fragment edits report `FragmentParseError.unseparatedTokens`.

The same guard protects compact symbols. Replacing the complete operand in
`a\o(old)` with `dot(v)` would change the operator to `\odot`. Replacing
`x` in `F(x) - y` with a bare `+` would turn `(+)` into one token. Fragment
edits check both boundaries together with the parser's lexer. Direct module
edits check nearby spellings without a parser dependency. Use
`validatingLayout()` to check the full assembled tree.

### Inserting a local definition

Use `LetInExprSyntax.positionedDeclarations` to select a direct member by
occurrence, even when another scope contains an identical definition.
With `TLAPlusSyntaxBuilder` imported, insert a typed declaration before
that member. The original member keeps its own comments and whitespace.

```swift
import TLAPlusSyntax
import TLAPlusParser
import TLAPlusSyntaxBuilder

let source = "---- MODULE Example ----\nOp == LET Value == 1 IN Value\n===="
let module = try Parser.parse(source: source).requireSingleCompleteModule()
guard let local = module.operatorDeclarations.first?.body.as(LetInExprSyntax.self),
      let member = local.positionedDeclarations.first else { fatalError("Expected a LET definition") }
let helper = try OperatorDeclSyntax("Helper", body: .integer(1))
let changed = try module.insertingLetDeclaration(.definition(helper), before: member.id)
```

The insertion defaults to one leading space. Supply `leadingTrivia:` for
a line break or explicit indentation. The operation checks the resulting
module layout and gives the new tree fresh occurrence IDs.

### Replacing a local definition

To replace a member, pass its current ID and a typed declaration to
`module.replacingLetDeclaration(_:with:)`. The original leading trivia
precedes the replacement's own trivia. Discarding comments inside the
original member requires an explicit option. Use a member ID from
`changed` if you edit again after the insertion above.

### Previewing a delimiter fix

`ParseDiagnosticsGenerator` pairs diagnostics from a file or fragment with
optional edits. Each range uses UTF-8 byte offsets in the original input.
For example, the missing parenthesis belongs before the trailing comment.

```swift
import TLAPlusParser
import TLAPlusSyntax

var bytes = Array("F(\"λ\" \\* keep this comment\r\n".utf8)
let fragment = Parser.parseExpression(source: bytes)
let reports = ParseDiagnosticsGenerator.diagnostics(for: fragment)
if let edit = reports.first?.fixIts.first?.edits.first {
  let range = edit.range.lowerBound.utf8Offset..<edit.range.upperBound.utf8Offset
  bytes.replaceSubrange(range, with: edit.replacementBytes)
  let repaired = Parser.parseExpression(source: bytes)
  _ = try repaired.requireCompleteSyntax()
  print(String(decoding: bytes, as: UTF8.self))
}
```

The generator offers a closing `)`, `]` or `}` only when the recovered
tree identifies a single insertion site with a complete interior.
For example, it can insert `]` before `==` in `F[x \in S == x` when the
header and body are complete and the edit preserves line layout.
Ambiguous cases retain their diagnostics with an empty `fixIts` array.

### Building and editing modules

Use the syntax product alone to build a module with comments and edit its imports.

```swift
import TLAPlusSyntax

let name = try ModuleNameSyntax(validating: "Counter")
let naturals = try ModuleNameSyntax(validating: "Naturals")
let declarations = try DeclListSyntax([.extends(ExtendsDeclSyntax(names: [naturals]))])
let module = try ModuleSyntax(
  name: name, declarations: declarations,
  leadingTrivia: [.lineComment("\\* A counter"), .newlines(2)]
)
let edited = try module.appendingImport(ModuleNameSyntax(validating: "Sequences"))
print(edited.description)
```

For exact reconstruction, pass the parsed frame tokens, `DeclListSyntax(reusing:)`
and the end-of-file token to the full initializer. Use `positionedElements` to
select a declaration. After an edit, obtain occurrence IDs from the new tree.
Tokens expose both the original `leadingTrivia` bytes and `leadingTriviaPieces`.

### Inspecting declarations and editing a signature

`FunctionDeclSyntax` and `TheoremDeclSyntax` retain their position in the
parsed tree. For example, use a function’s `nameToken`, `bindings` and
`rightSquare` to locate its header. A theorem’s `nameToken` and `equalEqual`
are optional. A `SyntaxVisitor` can visit these declarations directly.

To replace a named signature, select its occurrence in the current module.
Use `positionedSignatures` for constants and `signatures` for recursive
declarations. Both bare names and higher-order signatures can be selected.

```swift
import TLAPlusParser
import TLAPlusSyntax
import TLAPlusSyntaxBuilder

let source = "---- MODULE Demo ----\nCONSTANTS S, (* keep *) Op\n====\n"
let module = try Parser.parse(source: source).requireSingleCompleteModule()
if let target = module.constantDeclarations.first?.positionedSignatures.last {
  let op = OperatorSignatureSyntax(name: try IdentifierSyntax(validating: "Op"), arity: 1)
  let edited = try module.replacingSignature(target.id, with: op)
  print(edited.description)
  // CONSTANTS S, (* keep *) Op(_)
}
```

The edit preserves separators and leading trivia and validates the whole
module. It throws if a comment inside the old signature would be lost
unless you pass `discardingInternalComments: true`.

### Inspecting substitution targets

`SubstitutionSyntax.name` is the positioned `TokenSyntax` before `<-`.
Read its `text`, `tokenKind`, trivia and range directly. An ordinary name
has token kind `.identifier`. A standalone operator can be punctuation or
a keyword.

```swift
import TLAPlusSyntax

let target = try OperatorReferenceExprSyntax(validatingSpelling: #"\prec"#)
let binding = try SubstitutionSyntax(operator: target, value: target.expression)
let instance = try InstanceDeclSyntax(
  "Order", module: ModuleNameSyntax(validating: "Base"), substitutions: [binding]
)
```

### Combining typed declarations with existing source sections

Parse each existing TLA+ section as a complete declaration list. Insert its
positioned elements to retain their layout, and carry the fragment’s EOF
trivia to the next declaration along with any typed PlusCal comments.

```swift
import PlusCalSyntax
import TLAPlusParser
import TLAPlusSyntax

let name = try IdentifierSyntax(validating: "Mixed")
let existing = TLAPlusParser.Parser.parseDeclarationList(
  source: "Legacy == 1\n\\* from the existing section"
)
let declarations = try existing.requireCompleteSyntax()
let algorithm = try AlgorithmSyntax(name: name, statements: [.skip(SkipStmtSyntax())])
let comment = try algorithm.commentTrivia()
let prelude = try OperatorDeclSyntax("Before", body: .integer(0))
var module = try ModuleSyntax(name: ModuleNameSyntax(name), declarations: DeclListSyntax([.definition(prelude)]))
for (index, declaration) in declarations.positionedElements.enumerated() {
  module = try module.inserting(declaration, at: module.declarations.count,
    leadingTrivia: index == 0 ? .newline : [])
}
let boundary = existing.endOfFileToken.leadingTriviaPieces + .newline + comment + .newline
let postlude = try OperatorDeclSyntax("After", body: .integer(2))
module = try module.inserting(.definition(postlude), at: module.declarations.count, leadingTrivia: boundary)
```

Here the added newline terminates the existing section’s final line comment.
If the comment and remaining trivia belong at the end of the module body,
create the footer token with `module.terminator.withLeadingTrivia(boundary)`.
Install it using `replacingToken` with `preservingLeadingTrivia: false`.
The module’s final EOF token owns the bytes after `====`.

### Incremental document edits

Keep the previous result and supply edits in its UTF-8 coordinates. This example changes a declaration in the first module. The parser can reuse the second module after verifying the source and rescanning the boundary.

```swift
import TLAPlusSyntax
import TLAPlusParser

let first = "---- MODULE A ----\nx == 1\n===="
let second = "\n---- MODULE B ----\ny == TRUE\n===="
let previous = Parser.parseDocumentIncrementally(source: first + second)
let oldValue = previous.tree.modules[0].operatorDeclarations[0].body
let edit = SourceEdit(range: oldValue.trimmedRange, replacement: "10")
let transition = IncrementalParseTransition(
  previousIncrementalParseResult: previous, edits: ConcurrentEdits(edit)
)
let updated = Parser.parseDocumentIncrementally(
  source: "---- MODULE A ----\nx == 10\n====" + second, parseTransition: transition
)
```

The result has fresh occurrence IDs. Inconsistent edit descriptions trigger a full parse. See [incremental document parsing](Documentation/SwiftSyntax.md#incremental-document-parsing) for the reuse boundary.

### Assembling a complete document

Use the checked builder to combine modules and opaque exterior text. Each
module can contribute trailing comments or line breaks through its EOF.
Trivia before a module header belongs to its opening dashes. Put final
whitespace on the document EOF. The builder checks boundaries by reparsing
the whole file and comparing its layout.

```swift
import TLAPlusSyntax
import TLAPlusSyntaxBuilder

let epilogue = ExtramodularTextSyntax(bytes: Array("End of notebook".utf8))
let first = try ModuleSyntax(name: "First") { try OperatorDeclSyntax("X", body: .integer(1)) }
let second = try ModuleSyntax(name: "Second") { try OperatorDeclSyntax("Y", body: .integer(2)) }
let document = try SourceFileSyntax(topLevelItems: [first, second, epilogue])
print(document, terminator: "")
```

## Structured proofs

Theorems and numbered steps expose one optional `proof` child. Use
`.terminal` for `OBVIOUS`, `OMITTED` or `BY` and `.structured` for a
sequence of numbered steps ending in `QED`. Constructing a theorem now
throws if the written proof levels do not fit their enclosing proof.

```swift
import TLAPlusSyntax

let assertion = try ProofStepSyntax(
  marker: .init(level: "1", name: "claim"), statement: .boolean(true),
  proof: .terminal(.init(.obvious))
)
let qed = try ProofStepSyntax(qed: .init(level: "1"), proof: .terminal(.init(.obvious)))
let theorem = try TheoremDeclSyntax(
  statement: .boolean(true), proof: .structured(.init(steps: [assertion, qed]))
)
if case .structured(let proof)? = theorem.proof {
  print(proof.steps.count)  // 2
}
```

The syntax tree retains the spelling of each marker and its attached
proof. The library never determines whether an assertion follows from
the preceding facts. [Proof construction and recovery](Documentation/ModuleCoverage.md)

## TLC configuration files

Use the `TLCSyntax` and `TLCParser` products for `.cfg` files. They share source positions, tokens and occurrence identities with the TLA+ and PlusCal products. A configuration stores directives and bindings in source order. The library never loads a specification or chooses a model.

```swift
import TLCSyntax
import TLCParser

let config = TLCParser.Parser.parse(source: "SPECIFICATION Spec\nCONSTANT N = 2\n")
if let issue = config.diagnostics.first { throw issue }
if let binding = config.directives.last?.bindings.first {
  let edited = try config.replacing(binding.value.id, with: ConfigValueSyntax(integer: 3))
  print(edited, terminator: "")
}
```

See [configuration syntax](Documentation/Configuration.md) for construction, traversal, recovery and the supported grammar.

## Parsing source fragments

Use the fragment's own UTF-8 positions to parse text that comes from outside a module.

```swift
import TLAPlusParser
import TLAPlusSyntax

let result = Parser.parseExpression(source: "a - (b - c)  ")
let expression = try result.requireCompleteSyntax()
print(expression.trimmedDescription)
```

`parseDeclaration`, `parseOperatorDefinition` and `parseDeclarationList`
also accept strings and byte arrays. Use `result.syntaxTextBytes` for the
entire input, including trailing trivia and unexpected source. Inspect
`result.diagnostics` and `result.syntax` for recovery. Use
`requireCompleteSyntax()` when every token must belong to the production.

## Reference checks

The optional harness uses Python 3, Java and the [official TLA+ tools v1.7.4](https://github.com/tlaplus/tlaplus/releases/tag/v1.7.4). It checks the JAR digest before launch. The Swift library never invokes these programs.

```sh
mkdir -p .build/reference
curl -fL https://github.com/tlaplus/tlaplus/releases/download/v1.7.4/tla2tools.jar \
  -o .build/reference/tla2tools.jar
python3 Tools/check-counter.py .build/reference/tla2tools.jar
```

The script accepts `--java /path/to/java`. Each run keeps generated modules, CFG inputs, hashes and logs in a fresh directory under `.build`. Both the builder and the reader must produce four states and then a TypeOK violation at 4 after a guard-only edit. Both clients check successful refinement and an initial-state property violation under a shifted substitution. The builder also checks deadlock at 3.

## Supported syntax

| Area | Available |
|---|---|
| Modules and proofs | [Declarations, operator signatures, instances, substitutions, nested ASSUME PROVE and proof steps](Documentation/ModuleCoverage.md) |
| Expressions | [Integer and real literals, strings, bindings, calls, operators, selectors and action syntax](Documentation/ExpressionCoverage.md) |
| PlusCal | [C and P dialects, statement layouts, source edits and host comments](Documentation/PlusCalCoverage.md) |
| TLC configurations | Positioned directives, constant assignments, substitutions, module qualifiers, signed numbers, strings, booleans and sets |
| Syntax infrastructure | Raw layouts, typed expression and token views, UTF-8 positions and edits, tree-relative identity, traversal modes, token, expression and definition rewriting |
| Generation | Source file, recovery and expression views, a declaration collection and visitor/rewriter dispatch. Run `CodeGeneration/generate.sh` after changing the schema. |
| Reading files | The strict reader expects one module. The document reader retains sibling modules and exterior bytes. Unsupported syntax produces diagnostics. |

Use [the SwiftSyntax port notes](Documentation/SwiftSyntax.md) before extending the library. See also [design](DESIGN.md), [maintenance handoff](Documentation/Handoff.md), and [pinned sources](Documentation/References.md).

## PlusCal

For a parsed algorithm, `translationRegion` identifies the opening marker,
body and closing marker in UTF-8 bytes. The marker ranges include checksums
and line endings. A missing, ambiguous or cross-module pair gives no editable
range. The source remains available byte for byte. The library leaves
checksums unverified and marks retained translations stale after an edit.

The [PlusCalCounter client](Examples/PlusCalCounter) builds a C-style algorithm and embeds it in one TLA+ block comment. Read the file with `PlusCalParser.Parser.parse(source: bytes)` and call `try file.requireSingleCompleteAlgorithm()`. For a comment with prose after the final brace, `parseDocument(source:algorithmEnd:)` checks an independently known UTF-8 end position and retains the prose on the comment closer.

The C-style subset includes global and process-local declarations, optional `define` blocks, macros, guards, assertions, `goto`, label modifiers, grouped `with` bindings, bare and braced conditionals, `else if` chains, `either/or` alternatives, and sequential or process bodies. Use `algorithm.statements` for the whole sequential body. The optional `loop` projects the while statement from a single-statement body, including a labeled loop. Bindings can omit an initializer. Use the optional `initialValue` and `initializerOperator` to distinguish that case from an explicit initializer. The algorithm marker and process fairness modifiers are distinct. Indexed writes can refer to their previous value with `@`. The [Examples inventory](Tools/ExamplesCorpus/PlusCal.md) lists the supported forms and remaining gaps.

P-style bodies retain their `begin`, `do`, `then`, `elsif` and matching `end` keywords. Use `algorithm.dialect` to distinguish the two spellings. Delimiters specific to one dialect are optional. Both styles support simultaneous assignments. Match `.multipleAssignment` and inspect its `assignments` to distinguish parallel writes from a sequence of separate statements. A compound target such as `node[r].insts[s].status` exposes its ordered selectors through `path.components`.

A procedure exposes its parameters, optional local declarations and statement list. In a tail call, the `call` and following `return` each have their own position. Use `file.replacingCallArgument(_:with:)` to change one argument by occurrence ID. The [procedure fixtures](Tools/Conformance/PlusCal/Procedures/README.md) include a C-style call with tuple arguments and a P-style algorithm with no global variables.

To visit calls and embedded TLA+ expressions in one pass, subclass `PlusCalSyntaxVisitor` and call `walk(algorithm)`. Returning `.skipChildren` suppresses visits to the call arguments and still invokes `visitPost` on the call.

**Client migration**  The initializer that accepts both `macros:` and `loop:` now throws on mismatched dialects. `algorithm.variable` is optional because the global declaration can be absent. Build labeled loops with `LabeledStmtSyntax(label:statement:)` and pass them to the algorithm’s `statements:` initializer. Read the label and its token on the `LabeledStmtSyntax` that contains the while statement. Inspect the loop body through `loop.statements`. To collect direct assignments, use `loop.statements.compactMap { $0.as(AssignmentStmtSyntax.self) }`. The Swift array preserves each matched statement's position and ID, and the statement list owns the complete body and its traversal. Edits to labels, initializers, definition bodies, guard conditions, assignment indexes or values retain the previous translation and mark it stale. The [translator harness](Tools/Conformance/PlusCal) refreshes translations on disposable copies.

## License

TLAPlusSyntax is licensed under the [Apache License 2.0 with the Runtime Library Exception](LICENSE.txt). See [NOTICE](NOTICE) for third-party credits and [LICENSES](LICENSES) for upstream terms.
