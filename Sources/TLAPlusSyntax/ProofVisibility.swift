extension UseOrHideDeclSyntax {
  public enum Kind: String, Sendable {
    case use = "USE"
    case hide = "HIDE"
  }

  /// Construct a module-level `USE` or `HIDE` declaration.
  public init(_ kind: Kind, body: ProofUseBodySyntax) throws {
    try self.init(kind, body: body, only: false, numbered: false)
  }

  fileprivate init(_ kind: Kind, body: ProofUseBodySyntax, only: Bool, numbered: Bool) throws {
    guard !only || (numbered && kind == .use) else { throw SyntaxError.invalidProofLayout }
    var fields: [RawSyntax] = [.leaf(kind.rawValue, .keyword)]
    if only { fields.append(.leaf("ONLY", .keyword, space: " ")) }
    fields.append(try body.placedAfterProofKeyword(allowsProofStepReferences: numbered))
    _syntaxNode = Syntax(root: RawSyntax(.useOrHideDeclaration, fields))
  }
}

extension ProofStepSyntax {
  /// Construct a numbered `USE` or `HIDE` step. A numbered `USE` can include `ONLY`.
  public init(
    marker: ProofStepMarkerSyntax, useOrHide kind: UseOrHideDeclSyntax.Kind, body: ProofUseBodySyntax,
    only: Bool = false
  ) throws {
    let declaration = try UseOrHideDeclSyntax(kind, body: body, only: only, numbered: true)
    try self.init(marker: marker, useOrHide: declaration)
  }

  /// Assemble a numbered step using an existing visibility declaration's layout.
  public init(marker: ProofStepMarkerSyntax, useOrHide declaration: UseOrHideDeclSyntax) throws {
    guard declaration.onlyKeyword == nil || declaration.keyword.text == "USE" else { throw SyntaxError.invalidProofLayout }
    try self.init(marker: marker, payload: declaration)
  }

  /// Assemble a numbered step using a bare `INSTANCE` and its substitutions.
  public init(marker: ProofStepMarkerSyntax, instance: UnnamedInstanceDeclSyntax) throws {
    try self.init(marker: marker, payload: instance)
  }
}
