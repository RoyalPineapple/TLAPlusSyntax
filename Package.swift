// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "TLAPlusSyntax",
  products: [
    .library(name: "TLAPlusSyntaxBuilder", targets: ["TLAPlusSyntaxBuilder"]),
    .library(name: "TLAPlusSyntax", targets: ["TLAPlusSyntax"]),
    .library(name: "TLAPlusParser", targets: ["TLAPlusParser"]),
    .library(name: "TLAPlusBasicFormat", targets: ["TLAPlusBasicFormat"]),
    .library(name: "TLAPlusDiagnostics", targets: ["TLAPlusDiagnostics"]),
    .library(name: "TLAPlusParserDiagnostics", targets: ["TLAPlusParserDiagnostics"]),
    .library(name: "PlusCalSyntax", targets: ["PlusCalSyntax"]),
    .library(name: "PlusCalParser", targets: ["PlusCalParser"]),
    .library(name: "TLCSyntax", targets: ["TLCSyntax"]),
    .library(name: "TLCParser", targets: ["TLCParser"]),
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
    .target(name: "PlusCalSyntax", dependencies: ["TLAPlusSyntax"]),
    .target(name: "PlusCalParser", dependencies: ["PlusCalSyntax", "TLAPlusParser", "TLAPlusSyntax"]),
    .target(name: "TLCSyntax", dependencies: ["TLAPlusSyntax"]),
    .target(name: "TLCParser", dependencies: ["TLCSyntax", "TLAPlusParser", "TLAPlusSyntax"]),
    .testTarget(name: "TLCSyntaxTests", dependencies: ["TLCSyntax", "TLAPlusSyntax"]),
    .testTarget(name: "TLCParserTests", dependencies: ["TLCParser", "TLCSyntax", "TLAPlusSyntax"]),
    .testTarget(name: "PlusCalSyntaxTests", dependencies: ["PlusCalSyntax", "TLAPlusSyntax"]),
    .testTarget(
      name: "PlusCalParserTests",
      dependencies: ["PlusCalParser", "PlusCalSyntax", "TLAPlusParser", "TLAPlusSyntax"]
    ),
    .testTarget(name: "TLAPlusParserTests", dependencies: ["TLAPlusParser", "TLAPlusSyntax"]),
    .testTarget(
      name: "TLAPlusSyntaxBuilderTests", dependencies: ["TLAPlusSyntaxBuilder", "TLAPlusParser", "TLAPlusSyntax"]
    ),
    .testTarget(name: "TLAPlusSyntaxTests", dependencies: ["TLAPlusSyntax"]),
  ]
)
