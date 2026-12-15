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
  products: [
    .executable(name: "generate-tlaplus-syntax", targets: ["generate-tlaplus-syntax"])
  ],
  targets: [
    .executableTarget(name: "generate-tlaplus-syntax", dependencies: ["SyntaxSupport", "Utils"]),
    .target(name: "SyntaxSupport"),
    .target(name: "Utils", dependencies: ["SyntaxSupport"]),
    .testTarget(name: "ValidateSyntaxNodes", dependencies: ["SyntaxSupport"]),
  ]
)
