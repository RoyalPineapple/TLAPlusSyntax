// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "Counter",
  platforms: [.macOS(.v10_15)],
  dependencies: [.package(name: "TLAPlusSyntax", path: "../..")],
  targets: [
    .executableTarget(
      name: "Counter",
      dependencies: [
        .product(name: "TLAPlusSyntax", package: "TLAPlusSyntax"),
        .product(name: "TLAPlusSyntaxBuilder", package: "TLAPlusSyntax"),
      ]
    )
  ]
)
