// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "TLAPlusSyntax",
  products: [
    .library(name: "TLAPlusSyntax", targets: ["TLAPlusSyntax"]),
    .library(name: "TLAPlusParser", targets: ["TLAPlusParser"]),
    .library(name: "PlusCalSyntax", targets: ["PlusCalSyntax"]),
    .library(name: "PlusCalParser", targets: ["PlusCalParser"]),
  ],
  targets: [
    .target(name: "TLAPlusSyntax"),
    .target(name: "TLAPlusParser", dependencies: ["TLAPlusSyntax"]),
    .target(name: "PlusCalSyntax", dependencies: ["TLAPlusSyntax"]),
    .target(name: "PlusCalParser", dependencies: ["PlusCalSyntax", "TLAPlusParser", "TLAPlusSyntax"]),
    .testTarget(name: "PlusCalSyntaxTests", dependencies: ["PlusCalSyntax", "TLAPlusSyntax"]),
    .testTarget(
      name: "PlusCalParserTests",
      dependencies: ["PlusCalParser", "PlusCalSyntax", "TLAPlusParser", "TLAPlusSyntax"]
    ),
    .testTarget(name: "TLAPlusParserTests", dependencies: ["TLAPlusParser", "TLAPlusSyntax"]),
    .testTarget(name: "TLAPlusSyntaxTests", dependencies: ["TLAPlusSyntax"]),
  ]
)
