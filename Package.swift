// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "TLAPlusSyntax",
  products: [
    .library(name: "TLAPlusSyntax", targets: ["TLAPlusSyntax"])
  ],
  targets: [
    .target(name: "TLAPlusSyntax"),
    .testTarget(name: "TLAPlusSyntaxTests", dependencies: ["TLAPlusSyntax"]),
  ]
)
