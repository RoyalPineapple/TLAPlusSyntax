// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "ReaderBenchmarks",
  dependencies: [.package(name: "TLAPlusSyntax", path: "../..")],
  targets: [
    .target(name: "RetainedHeapSupport"),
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
        "RetainedHeapSupport",
        .product(name: "TLAPlusParser", package: "TLAPlusSyntax"),
        .product(name: "TLAPlusSyntax", package: "TLAPlusSyntax"),
      ]
    ),
    .executableTarget(
      name: "SyntaxBenchmarks",
      dependencies: ["RetainedHeapSupport", .product(name: "TLAPlusSyntax", package: "TLAPlusSyntax")]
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
