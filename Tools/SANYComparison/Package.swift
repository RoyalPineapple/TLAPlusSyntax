// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "SANYComparison",
  dependencies: [.package(name: "TLAPlusSyntax", path: "../..")],
  targets: [
    .executableTarget(
      name: "SyntaxSpans",
      dependencies: [
        .product(name: "TLAPlusParser", package: "TLAPlusSyntax"),
        .product(name: "TLAPlusSyntax", package: "TLAPlusSyntax"),
      ]
    )
  ]
)
