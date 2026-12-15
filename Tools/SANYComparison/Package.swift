// swift-tools-version: 6.0
import PackageDescription

let syntaxProducts: [Target.Dependency] = [
  .product(name: "TLAPlusParser", package: "TLAPlusSyntax"),
  .product(name: "TLAPlusDiagnostics", package: "TLAPlusSyntax"),
  .product(name: "TLAPlusParserDiagnostics", package: "TLAPlusSyntax"),
  .product(name: "TLAPlusSyntax", package: "TLAPlusSyntax"),
]

let package = Package(
  name: "SANYComparison",
  platforms: [.macOS(.v10_15)],
  dependencies: [.package(name: "TLAPlusSyntax", path: "../..")],
  targets: [
    .executableTarget(name: "SyntaxSpans", dependencies: syntaxProducts),
    .executableTarget(name: "SyntaxDiagnostics", dependencies: syntaxProducts),
  ]
)
