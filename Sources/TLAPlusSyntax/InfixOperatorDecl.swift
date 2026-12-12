extension InfixOperatorDeclSyntax {
  public var leftParameter: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }
  public var `operator`: TokenSyntax { TokenSyntax(children(viewMode: .all)[1])! }
  public var rightParameter: TokenSyntax { TokenSyntax(children(viewMode: .all)[2])! }
  public var body: ExprSyntax { ExprSyntax(children(viewMode: .all)[4])! }
}
