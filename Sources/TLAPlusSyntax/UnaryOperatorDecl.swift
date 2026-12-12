extension PostfixOperatorDeclSyntax {
  public var parameter: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }
  public var `operator`: TokenSyntax { TokenSyntax(children(viewMode: .all)[1])! }
  public var body: ExprSyntax { ExprSyntax(children(viewMode: .all)[3])! }
}

extension PrefixOperatorDeclSyntax {
  public var `operator`: TokenSyntax { TokenSyntax(children(viewMode: .all)[0])! }
  public var parameter: TokenSyntax { TokenSyntax(children(viewMode: .all)[1])! }
  public var body: ExprSyntax { ExprSyntax(children(viewMode: .all)[3])! }
}
