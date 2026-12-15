// swift-tools-version:5.7

// Adapted from swift-syntax 604.0.0's CodeGeneration/Package.swift for
// TLAPlusSyntax. The templates and the generator executable are ported in
// phase 3, rewritten with TLAPlusSyntax names.

import PackageDescription

let package = Package(
  name: "CodeGeneration",
  platforms: [
    .macOS(.v10_15)
  ],
  dependencies: [
    .package(url: "https://github.com/swiftlang/swift-syntax", exact: "604.0.0")
  ],
  targets: [
    .target(
      name: "SyntaxSupport",
      dependencies: [
        .product(name: "SwiftSyntax", package: "swift-syntax"),
        .product(name: "SwiftSyntaxBuilder", package: "swift-syntax"),
      ]
    ),
    .testTarget(
      name: "ValidateSyntaxNodes",
      dependencies: [
        "SyntaxSupport"
      ]
    ),
  ]
)
