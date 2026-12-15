// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "PlusCalComparison",
  platforms: [.macOS(.v10_15)],
  dependencies: [.package(name: "TLAPlusSyntax", path: "../..")],
  targets: [
    .executableTarget(
      name: "PlusCalAcceptance",
      dependencies: [
        .product(name: "TLAPlusDiagnostics", package: "TLAPlusSyntax"),
        .product(name: "TLAPlusParser", package: "TLAPlusSyntax"),
        .product(name: "TLAPlusParserDiagnostics", package: "TLAPlusSyntax"),
        .product(name: "TLAPlusSyntax", package: "TLAPlusSyntax"),
      ]
    )
  ]
)
