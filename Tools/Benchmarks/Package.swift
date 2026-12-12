// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "ReaderBenchmarks",
  dependencies: [.package(name: "TLAPlusSyntax", path: "../..")],
  targets: [
    .executableTarget(
      name: "ConfigurationBenchmarks",
      dependencies: [
        .product(name: "TLCParser", package: "TLAPlusSyntax"),
        .product(name: "TLCSyntax", package: "TLAPlusSyntax"),
        .product(name: "TLAPlusSyntax", package: "TLAPlusSyntax"),
      ]
    ),
    .executableTarget(
      name: "DocumentBenchmarks",
      dependencies: [
        .product(name: "TLAPlusParser", package: "TLAPlusSyntax"),
        .product(name: "TLAPlusSyntax", package: "TLAPlusSyntax"),
      ]
    ),
    .executableTarget(
      name: "SyntaxBenchmarks",
      dependencies: [.product(name: "TLAPlusSyntax", package: "TLAPlusSyntax")]
    ),
    .executableTarget(
      name: "ModuleBenchmarks",
      dependencies: [
        .product(name: "TLAPlusParser", package: "TLAPlusSyntax"),
        .product(name: "TLAPlusSyntaxBuilder", package: "TLAPlusSyntax"),
        .product(name: "TLAPlusSyntax", package: "TLAPlusSyntax"),
      ]
    )
  ]
)
