// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "ExamplesCorpus",
  platforms: [.macOS(.v11)],
  dependencies: [.package(name: "TLAPlusSyntax", path: "../..")],
  targets: [
    .executableTarget(
      name: "ExamplesCorpus",
      dependencies: [
        .product(name: "TLAPlusBasicFormat", package: "TLAPlusSyntax"),
        .product(name: "TLAPlusDiagnostics", package: "TLAPlusSyntax"),
        .product(name: "TLAPlusParser", package: "TLAPlusSyntax"),
        .product(name: "TLAPlusParserDiagnostics", package: "TLAPlusSyntax"),
        .product(name: "TLAPlusSyntax", package: "TLAPlusSyntax"),
      ]
    ),
    .executableTarget(
      name: "PlusCalSequenceControl",
      dependencies: [
        .product(name: "TLAPlusDiagnostics", package: "TLAPlusSyntax"),
        .product(name: "TLAPlusParser", package: "TLAPlusSyntax"),
        .product(name: "TLAPlusParserDiagnostics", package: "TLAPlusSyntax"),
        .product(name: "TLAPlusSyntax", package: "TLAPlusSyntax"),
      ]
    ),
    .testTarget(
      name: "ExamplesCorpusTests",
      dependencies: ["ExamplesCorpus"],
      resources: [.copy("Fixtures")]
    ),
  ]
)
