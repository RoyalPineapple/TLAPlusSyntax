// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "PlusCalComparison",
  dependencies: [.package(name: "TLAPlusSyntax", path: "../..")],
  targets: [
    .executableTarget(
      name: "PlusCalAcceptance",
      dependencies: [
        .product(name: "PlusCalParser", package: "TLAPlusSyntax"),
        .product(name: "PlusCalSyntax", package: "TLAPlusSyntax"),
      ]
    )
  ]
)
