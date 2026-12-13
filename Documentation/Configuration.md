# Configuration syntax

`TLCSyntax` constructs and edits configuration trees. It depends only on
`TLAPlusSyntax`. Add `TLCParser` to read a standalone configuration. Both use
the same UTF-8 positions, token traversal and revision identities as modules.

```swift
import TLAPlusSyntax
import TLCSyntax
import TLCParser

let limit = try ConstantBindingSyntax(
  name: ConfigNameSyntax(validating: "Limit"), value: ConfigValueSyntax(integer: 3)
)
let file = try ConfigurationSyntax(directives: [
  DirectiveSyntax(.specification, values: [ConfigValueSyntax(identifier: "Spec")]),
  DirectiveSyntax(.constant, bindings: [limit]),
  DirectiveSyntax(.checkDeadlock, values: [ConfigValueSyntax(boolean: false)]),
])
let parsed = TLCParser.Parser.parse(source: file.syntaxTextBytes)
if let diagnostic = parsed.diagnostics.first { throw diagnostic }
for binding in parsed.directives.flatMap(\.bindings) {
  print(binding.name.text, binding.assignmentOperator.text, binding.value.trimmedDescription)
}
```

## Source forms

- Single names follow `SPECIFICATION`, `INIT`, `NEXT`, `VIEW`, `SYMMETRY`,
  `ALIAS`, `_PERIODIC` and `_RL_REWARD`. `CHECK_DEADLOCK` takes a boolean.
- Name lists follow singular or plural invariants, properties, constraints,
  action constraints and postconditions, as well as `_POSSIBLE`.
- `CONSTANT` and `CONSTANTS` contain ordered assignments and overrides.
  Use `ConfigNameSyntax(validating:)` for the name and each `!`-separated
  component on the left. TLA+ keywords such as `BOOLEAN` can be ordinary
  configuration names. Directive spellings such as `NEXT` delimit sections.
  A binding can include arguments for an assignment and a bracketed module
  qualifier after the assignment or override token. Pass the module spelling
  as a string.
  New module overrides print as `Nat <- [ZSequences]ZSequencesNat`.
  Pass `spaceAfterModule: true` to print `Nat <- [ZSequences] ZSequencesNat`.
  An underscore at the start of a value needs a separator after the bracket,
  as in `Nat <- [ZSequences] _Bound`. Construction and value edits supply a
  space where needed to keep the bracket separate.
  Unqualified overrides keep the separator in `Limit <- LimitDef`.
  Parsed bindings retain their original spacing.
  Values include words, numerals, booleans, strings and nested sets.
  Use `ConfigValueSyntax(integerSpelling: "003")` to preserve digits,
  including leading zeros and an optional minus sign. The reader and
  constructor also accept the shared binary, octal and hexadecimal numeral
  spellings. `ConfigValueSyntax(integer:)` emits canonical decimal.
  A substitution target is a single scalar token.
  Use `ConfigValueSyntax(modelValue:)` for a word such as `NEXT` on an
  equality's right side or in one of its set elements. A scalar with a
  directive spelling stays on the equality's line. In
  `CONSTANT X = CONSTANTS` followed by `Y = 2` on the next line,
  `CONSTANTS` is the value of `X` and `Y` is another binding in the
  same directive. A line break before `CONSTANTS` preserves it as a new
  directive and reports the missing value. Delimited set elements
  may span lines.
- List directives may be empty. Sections are delimited by directive
  spellings, independently of physical lines. Repeated directives and
  assignments remain separate occurrences.

Use `TLCSyntaxVisitor` for typed callbacks. Inspect `tokens(viewMode: .all)`
for missing tokens and `syntaxTextBytes` for the exact original bytes.
`ConfigurationSyntax.replacing(_:with:)` changes one value by ID, checks
its grammatical role, and protects internal comments by default. A change
that creates a new revision invalidates old occurrence IDs.

Insert a directive with `insertingDirective(_:before:leadingTrivia:)`.
Use a directive's ID to insert before it or the EOF token's ID to append.
The following directive retains its comments in the new revision.
`removingDirective(_:discardingInternalComments:)` keeps the removed
directive's leading trivia before the next directive or EOF. Removing an
internal comment requires opting in.

Use `appendingBinding(_:to:leadingTrivia:)` with a `CONSTANT` or
`CONSTANTS` directive's ID to add to that occurrence, including an empty
section. The appended binding can retain its written trivia or receive an
explicit prefix. For a binding with neither, the default is a space before
the first binding and an indented line before later bindings using the
file's first line ending (LF for a single-line input). A compact following
directive gets one separating space if needed to keep its keyword intact.

For exact composition, pass positioned directives to
`ConfigurationSyntax(reusing:endOfFileToken:)`. Each directive keeps its
written bytes and leading trivia, and the supplied EOF token keeps the
final comments and line endings. Use `endOfFileTrivia:` when supplying
new final trivia. Use `DirectiveSyntax.withLeadingTrivia(_:)` to place a
new directive or to carry the trivia from a retained section's EOF
into the middle of the combined file.

```swift
let keepDeadlock = try DirectiveSyntax(.checkDeadlock, values: [.init(boolean: false)])
let positioned = try keepDeadlock.withLeadingTrivia(
  prelude.endOfFileToken.leadingTriviaPieces + .carriageReturnLineFeed
)
let combined = try ConfigurationSyntax(
  reusing: prelude.directives + [positioned] + postlude.directives,
  endOfFileToken: postlude.endOfFileToken
)
```

Choose the seam trivia explicitly, including the line ending after a
line comment that moves from EOF. The exact initializer rejects recovery
nodes, invalid trivia and seams that would merge directive tokens.

## Limits and validation

The parser bounds set nesting at 128 and diagnostic count at 100. It uses
the TLA+ scanner for strings, comments and identifiers. Configuration words retain the ASCII name rules. It does not interpret
escapes, look up names or enforce configuration consistency. The vocabulary
follows the pinned [configuration reader](https://github.com/tlaplus/tlaplus/blob/308bdb6df1b3f4e3cea97d274c9624d41c70d884/tlatools/org.lamport.tlatools/src/tlc2/tool/impl/ModelConfig.java).
Some spellings represented here, including signed numbers and newer directives,
are rejected by older reference tools.

The `ConfigCorpus` development client checks exact reconstruction,
positioned traversal, a value edit where possible and reparsing. CI feeds it
all 235 pinned Examples configurations, including four files with no value
to edit. To run it on local inputs, pass their paths to
`swift run --package-path Tools/ExamplesCorpus ConfigCorpus`.
