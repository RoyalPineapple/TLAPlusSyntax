// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "ExamplesCorpus",
  platforms: [.macOS(.v11)],
  dependencies: [.package(name: "TLAPlusSyntax", path: "../..")],
  targets: [
    .executableTarget(
      name: "ConfigCorpus",
      dependencies: [
        .product(name: "TLCParser", package: "TLAPlusSyntax"),
        .product(name: "TLCSyntax", package: "TLAPlusSyntax"),
        .product(name: "TLAPlusSyntax", package: "TLAPlusSyntax"),
      ]
    ),
    .executableTarget(
      name: "ExamplesCorpus",
      dependencies: [
        .product(name: "TLAPlusParser", package: "TLAPlusSyntax"),
        .product(name: "TLAPlusSyntax", package: "TLAPlusSyntax"),
        .product(name: "TLAPlusSyntaxBuilder", package: "TLAPlusSyntax"),
      ]
    ),
    .executableTarget(
      name: "DocumentCorpus",
      dependencies: [
        .product(name: "TLAPlusParser", package: "TLAPlusSyntax"),
        .product(name: "TLAPlusSyntax", package: "TLAPlusSyntax"),
      ]
    ),
    .executableTarget(
      name: "PlusCalCorpus",
      dependencies: [
        .product(name: "PlusCalParser", package: "TLAPlusSyntax"),
        .product(name: "PlusCalSyntax", package: "TLAPlusSyntax"),
      ]
    ),
    .executableTarget(
      name: "PlusCalSequenceControl",
      dependencies: [
        .product(name: "TLAPlusSyntax", package: "TLAPlusSyntax"),
        .product(name: "PlusCalParser", package: "TLAPlusSyntax"),
        .product(name: "PlusCalSyntax", package: "TLAPlusSyntax"),
      ]
    ),
    .testTarget(
      name: "ExamplesCorpusTests",
      dependencies: [
        "ExamplesCorpus",
        .product(name: "TLAPlusSyntax", package: "TLAPlusSyntax"),
        .product(name: "PlusCalParser", package: "TLAPlusSyntax"),
        .product(name: "PlusCalSyntax", package: "TLAPlusSyntax"),
      ],
      resources: [.copy("Fixtures")]
    ),
  ]
)
