// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "TLAPlusSyntax",
  platforms: [
    .macOS(.v10_15),
    .iOS(.v13),
    .tvOS(.v13),
    .watchOS(.v6),
    .macCatalyst(.v13),
  ],
  products: [
    .library(name: "TLAPlusSyntaxBuilder", targets: ["TLAPlusSyntaxBuilder"]),
    .library(name: "TLAPlusSyntax", targets: ["TLAPlusSyntax"]),
    .library(name: "TLAPlusParser", targets: ["TLAPlusParser"]),
    .library(name: "TLAPlusBasicFormat", targets: ["TLAPlusBasicFormat"]),
    .library(name: "TLAPlusDiagnostics", targets: ["TLAPlusDiagnostics"]),
    .library(name: "TLAPlusParserDiagnostics", targets: ["TLAPlusParserDiagnostics"]),
    .library(name: "TLAPlusIDEUtils", targets: ["TLAPlusIDEUtils"]),
    .library(name: "_TLAPlusSyntaxTestSupport", targets: ["_TLAPlusSyntaxTestSupport"]),
  ],
  targets: [
    .target(
      name: "TLAPlusSyntaxBuilder",
      dependencies: [
        "TLAPlusBasicFormat", "TLAPlusParser", "TLAPlusDiagnostics", "TLAPlusParserDiagnostics", "TLAPlusSyntax",
      ]
    ),
    .target(name: "_TLAPlusSyntaxCShims"),
    .target(name: "TLAPlusDiagnostics", dependencies: ["TLAPlusSyntax"]),
    .target(name: "TLAPlusSyntax", dependencies: ["_TLAPlusSyntaxCShims"]),
    .target(name: "TLAPlusParser", dependencies: ["TLAPlusSyntax"]),
    .target(name: "TLAPlusBasicFormat", dependencies: ["TLAPlusSyntax"]),
    .target(
      name: "TLAPlusParserDiagnostics",
      dependencies: ["TLAPlusBasicFormat", "TLAPlusDiagnostics", "TLAPlusParser", "TLAPlusSyntax"]
    ),
    .target(name: "TLAPlusIDEUtils", dependencies: ["TLAPlusDiagnostics", "TLAPlusSyntax"]),
    .target(name: "_InstructionCounter"),
    .target(name: "_TLAPlusSyntaxGenericTestSupport"),
    .target(
      name: "_TLAPlusSyntaxTestSupport",
      dependencies: [
        "_TLAPlusSyntaxGenericTestSupport", "TLAPlusParser", "TLAPlusSyntax",
      ]
    ),
    .testTarget(
      name: "TLAPlusParserTest",
      dependencies: [
        "_TLAPlusSyntaxTestSupport", "TLAPlusBasicFormat", "TLAPlusDiagnostics", "TLAPlusIDEUtils", "TLAPlusParser",
        "TLAPlusParserDiagnostics", "TLAPlusSyntax", "TLAPlusSyntaxBuilder",
      ],
      exclude: ["Inputs"]
    ),
    .testTarget(
      name: "PerformanceTest",
      dependencies: ["_InstructionCounter", "_TLAPlusSyntaxTestSupport", "TLAPlusParser", "TLAPlusSyntax"],
      exclude: ["Inputs"]
    ),
  ]
)
