// swift-tools-version:5.7

// Adapted from swift-syntax 604.0.0's CodeGeneration/Package.swift for
// TLAPlusSyntax. No dependencies: the schema and the generator work on plain
// strings, and the generated source is formatted with the toolchain's
// `swift format`.

import PackageDescription

let package = Package(
  name: "CodeGeneration",
  platforms: [
    .macOS(.v10_15)
  ],
  targets: [
    .target(name: "SyntaxSupport"),
    .testTarget(name: "ValidateSyntaxNodes", dependencies: ["SyntaxSupport"]),
  ]
)
