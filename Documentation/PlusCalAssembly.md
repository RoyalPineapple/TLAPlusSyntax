# Assemble a module with a PlusCal comment

Use `AlgorithmSyntax.commentTrivia()` for the complete algorithm comment. Place `Trivia.beginTranslation` and `Trivia.endTranslation` on separate lines around the supplied translation declarations.

~~~swift
import PlusCalSyntax
import TLAPlusSyntax

func assemble(
  name: IdentifierSyntax,
  prelude: DeclSyntax,
  algorithm: AlgorithmSyntax,
  translated: DeclSyntax,
  postlude: DeclSyntax
) throws -> ModuleSyntax {
  let module = try ModuleSyntax(name: ModuleNameSyntax(name), declarations: DeclListSyntax(reusing: []))
  let before = try module.inserting(prelude, at: 0, leadingTrivia: .newline)
  let withTranslation = try before.inserting(
    translated, at: 1,
    leadingTrivia: .newline + algorithm.commentTrivia() + .newline + .beginTranslation + .newline
  )
  return try withTranslation.inserting(postlude, at: 2, leadingTrivia: .newline + .endTranslation + .newline)
}
~~~

The comment conversion checks its physical boundary and preserves its bytes. The two markers are line comments whose line endings come from the surrounding trivia. The PlusCal parser reports an enclosed translation as unverified. A typed algorithm edit marks the retained translation stale.

Use `withBodyTrivia(_:)` on C-style sequential algorithms, loops, definitions, procedures and processes to set the whitespace before their braces and direct items. Use `LabeledStmtSyntax.withStatementTrivia(_:)` to put the statement on the same line as the label or on a separate line. Supply the intended indentation at each nesting level. These operations preserve existing comments and the trivia within each item's children.

Use `IfStmtSyntax.withBranchTrivia(thenBody:beforeElse:elseBody:)` to position the braces of each branch independently. Use `EitherStmtSyntax.withClauseTrivia(at:beforeOr:body:)` to position an alternative's `or` and braces, and `WithStmtSyntax.withBodyTrivia(_:)` to position its braces. A bare branch can retain its original form while its following keyword moves to a new line. An `else if` uses the inner conditional's body controls.
