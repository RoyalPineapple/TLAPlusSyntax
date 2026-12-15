// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "TLCConfigComparison",
  dependencies: [.package(name: "TLAPlusSyntax", path: "../..")],
  targets: [
    .executableTarget(
      name: "ConfigProjection",
      dependencies: [
        .product(name: "TLCParser", package: "TLAPlusSyntax"),
        .product(name: "TLCSyntax", package: "TLAPlusSyntax"),
        .product(name: "TLAPlusSyntax", package: "TLAPlusSyntax"),
      ]
    )
  ]
)
