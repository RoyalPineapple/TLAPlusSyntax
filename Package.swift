// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "TLAPlusSyntax",
  products: [
    .library(name: "TLAPlusSyntax", targets: ["TLAPlusSyntax"]),
    .library(name: "TLAPlusParser", targets: ["TLAPlusParser"]),
  ],
  targets: [
    .target(name: "TLAPlusSyntax"),
    .target(name: "TLAPlusParser", dependencies: ["TLAPlusSyntax"]),
    .testTarget(name: "TLAPlusParserTests", dependencies: ["TLAPlusParser", "TLAPlusSyntax"]),
    .testTarget(name: "TLAPlusSyntaxTests", dependencies: ["TLAPlusSyntax"]),
  ]
)
