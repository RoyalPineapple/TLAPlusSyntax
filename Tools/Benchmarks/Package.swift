// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "ReaderBenchmarks",
  dependencies: [.package(name: "TLAPlusSyntax", path: "../..")],
  targets: [
    .executableTarget(
      name: "SyntaxBenchmarks",
      dependencies: [.product(name: "TLAPlusSyntax", package: "TLAPlusSyntax")]
    )
  ]
)
