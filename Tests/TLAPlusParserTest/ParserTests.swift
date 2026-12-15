//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2014 - 2023 Apple Inc. and the Swift project authors
// Licensed under Apache License v2.0 with Runtime Library Exception
//
// See https://swift.org/LICENSE.txt for license information
// See https://swift.org/CONTRIBUTORS.txt for the list of Swift project authors
//
// Adapted for TLAPlusSyntax from swift-syntax 604.0.0: the corpora are the
// TLA+ modules, PlusCal algorithms and TLC configuration files in this
// repository and, when checked out next to it, tlaplus/Examples.
//
//===----------------------------------------------------------------------===//

import Foundation
import TLAPlusDiagnostics
import TLAPlusParser
import TLAPlusParserDiagnostics
import TLAPlusSyntax
import XCTest
import _TLAPlusSyntaxTestSupport

class ParserTests: ParserTestCase {
  /// Run a single parse test: the file round-trips, as a module, as the
  /// algorithm it holds, or as a configuration file.
  static func runParseTest(fileURL: URL, checkDiagnostics: Bool) throws {
    let fileContents = try Data(contentsOf: fileURL)
    let tree: Syntax
    if fileURL.pathExtension == "cfg" {
      let parsed = Parser.parseConfigFile(source: String(decoding: fileContents, as: UTF8.self))
      assertDataEqualWithDiff(Data(parsed.syntaxTextBytes), fileContents, additionalInfo: "Failed in file \(fileURL)")
      tree = Syntax(parsed)
    } else {
      let parsed = fileContents.withUnsafeBytes { buffer in
        Parser.parse(source: buffer.bindMemory(to: UInt8.self), maximumNestingLevel: 20)
      }
      assertDataEqualWithDiff(Data(parsed.syntaxTextBytes), fileContents, additionalInfo: "Failed in file \(fileURL)")
      tree = Syntax(parsed)
      let source = String(decoding: fileContents, as: UTF8.self)
      if let offset = Parser.algorithmOffset(in: source) {
        let text = String(decoding: fileContents[offset...], as: UTF8.self)
        let algorithm = Parser.parseAlgorithm(source: text)
        XCTAssert(
          text.utf8.starts(with: algorithm.syntaxTextBytes),
          "The algorithm in \(fileURL) failed to round-trip"
        )
      }
    }

    if !checkDiagnostics {
      return
    }

    let diagnostics = ParseDiagnosticsGenerator.diagnostics(for: tree)
    if !diagnostics.isEmpty {
      var locationAndDiagnostics: [String] = []
      let locationConverter = SourceLocationConverter(fileName: fileURL.lastPathComponent, tree: tree)
      for diag in diagnostics {
        let location = diag.location(converter: locationConverter)
        let message = diag.message
        locationAndDiagnostics.append("\(location): \(message)")
      }
      XCTFail(
        """
        Received the following diagnostics while parsing \(fileURL)
        \(locationAndDiagnostics.joined(separator: "\n"))
        """
      )
    }
  }

  /// Run parser tests on all of the TLA+ and configuration files in the
  /// given path, recursively.
  func runParserTests(
    name: String,
    path: URL,
    checkDiagnostics: Bool,
    shouldExclude: @escaping @Sendable (URL) -> Bool = { _ in false }
  ) async throws {
    let fileURLs = FileManager.default
      .enumerator(at: path, includingPropertiesForKeys: nil)!
      .compactMap({ $0 as? URL })
      .filter { $0.pathExtension == "tla" || $0.pathExtension == "cfg" }

    print("\(name) - processing \(fileURLs.count) source files")
    await withTaskGroup(of: Void.self) { group in
      for fileURL in fileURLs where !shouldExclude(fileURL) {
        group.addTask {
          do {
            try Self.runParseTest(fileURL: fileURL, checkDiagnostics: checkDiagnostics)
          } catch {
            XCTFail("\(name): \(fileURL) failed due to \(error)")
          }
        }
      }
    }
  }

  let packageDir = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .deletingLastPathComponent()

  /// The probes, models and retired test inputs of the reference comparisons.
  /// Some are meant to be rejected, so only round-tripping is checked; the
  /// comparison tools check acceptance against SANY, pcal and TLC.
  func testRepositoryInputs() async throws {
    try await runParserTests(
      name: "Repository inputs",
      path: packageDir.appendingPathComponent("Tools"),
      checkDiagnostics: false,
      shouldExclude: { $0.path.contains("/.build/") }
    )
  }

  /// Test all of the files in tlaplus/Examples. This requires the examples to
  /// have been checked out into the "Examples" directory alongside
  /// TLAPlusSyntax (or EXAMPLES_DIR to name another checkout).
  func testExamples() async throws {
    try XCTSkipIf(longTestsDisabled)
    let examplesDir =
      ProcessInfo.processInfo.environment["EXAMPLES_DIR"].map(URL.init(fileURLWithPath:))
      ?? packageDir.deletingLastPathComponent().appendingPathComponent("Examples")
    try XCTSkipUnless(FileManager.default.fileExists(atPath: examplesDir.path), "tlaplus/Examples is not checked out")
    try await runParserTests(name: "tlaplus/Examples", path: examplesDir, checkDiagnostics: false)
  }
}
