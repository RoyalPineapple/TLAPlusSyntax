// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "PlusCalCounter",
  platforms: [.macOS(.v11)],
  dependencies: [.package(name: "TLAPlusSyntax", path: "../..")],
  targets: [
    .executableTarget(
      name: "PlusCalCounter",
      dependencies: [
        .product(name: "TLAPlusSyntax", package: "TLAPlusSyntax"),
        .product(name: "TLAPlusParser", package: "TLAPlusSyntax"),
        .product(name: "PlusCalSyntax", package: "TLAPlusSyntax"),
        .product(name: "PlusCalParser", package: "TLAPlusSyntax"),
      ]
    )
  ]
)
