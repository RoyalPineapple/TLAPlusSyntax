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
// Adapted for TLAPlusSyntax from swift-syntax 604.0.0.
//
//===----------------------------------------------------------------------===//
import Foundation
import SyntaxSupport
import Utils

private let generatedDirName = "generated"

private let tlaPlusParserGeneratedDir = ["TLAPlusParser", generatedDirName]
private let tlaPlusParserDiagnosticsGeneratedDir = ["TLAPlusParserDiagnostics", generatedDirName]
private let tlaPlusSyntaxGeneratedDir = ["TLAPlusSyntax", generatedDirName]
private let tlaPlusSyntaxBuilderGeneratedDir = ["TLAPlusSyntaxBuilder", generatedDirName]

struct GeneratedFileSpec {
  let pathComponents: [String]
  private let contentsGenerator: () -> String
  var contents: String {
    return self.contentsGenerator()
  }

  init(_ pathComponents: [String], _ contents: @escaping @autoclosure () -> String) {
    self.pathComponents = pathComponents
    self.contentsGenerator = contents
  }
}

/// Writes the generated sources, then formats them with `swift format`.
///
/// Usage: `generate-tlaplus-syntax [destination] [--verbose]`. The destination
/// defaults to the repository's `Sources` directory. Upstream parses its
/// arguments with swift-argument-parser; TLAPlusSyntax has no dependencies, so
/// this reads `CommandLine.arguments` directly.
@main
struct GenerateTLAPlusSyntax {
  static func main() throws {
    let arguments = CommandLine.arguments.dropFirst()
    let verbose = arguments.contains("--verbose")
    let destinationPath =
      arguments.first { !$0.hasPrefix("--") }
      ?? URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .appendingPathComponent("Sources")
      .path
    try generate(destination: URL(fileURLWithPath: destinationPath).standardizedFileURL, verbose: verbose)
  }

  static func generate(destination: URL, verbose: Bool) throws {
    var fileSpecs: [GeneratedFileSpec] = [
      // TLAPlusParser
      GeneratedFileSpec(tlaPlusParserGeneratedDir + ["ExperimentalFeatures.swift"], experimentalFeaturesFile),
      GeneratedFileSpec(tlaPlusParserGeneratedDir + ["IsLexerClassified.swift"], isLexerClassifiedFile),
      GeneratedFileSpec(tlaPlusParserGeneratedDir + ["LayoutNodes+Parsable.swift"], layoutNodesParsableFile),
      GeneratedFileSpec(tlaPlusParserGeneratedDir + ["Parser+TokenSpecSet.swift"], parserTokenSpecSetFile),
      GeneratedFileSpec(tlaPlusParserGeneratedDir + ["TokenSpecStaticMembers.swift"], tokenSpecStaticMembersFile),

      // TLAPlusParserDiagnostics
      GeneratedFileSpec(
        tlaPlusParserDiagnosticsGeneratedDir + ["ChildNameForDiagnostics.swift"],
        childNameForDiagnosticFile
      ),
      GeneratedFileSpec(
        tlaPlusParserDiagnosticsGeneratedDir + ["SyntaxKindNameForDiagnostics.swift"],
        syntaxKindNameForDiagnosticFile
      ),
      GeneratedFileSpec(
        tlaPlusParserDiagnosticsGeneratedDir + ["TokenNameForDiagnostics.swift"],
        tokenNameForDiagnosticFile
      ),

      // TLAPlusSyntax
      GeneratedFileSpec(tlaPlusSyntaxGeneratedDir + ["ChildNameForKeyPath.swift"], childNameForKeyPathFile),
      GeneratedFileSpec(tlaPlusSyntaxGeneratedDir + ["Keyword.swift"], keywordFile),
      GeneratedFileSpec(tlaPlusSyntaxGeneratedDir + ["raw", "RawSyntaxValidation.swift"], rawSyntaxValidationFile),
      GeneratedFileSpec(tlaPlusSyntaxGeneratedDir + ["SyntaxAnyVisitor.swift"], syntaxAnyVisitorFile),
      GeneratedFileSpec(tlaPlusSyntaxGeneratedDir + ["SyntaxBaseNodes.swift"], syntaxBaseNodesFile),
      GeneratedFileSpec(tlaPlusSyntaxGeneratedDir + ["SyntaxCollections.swift"], syntaxCollectionsFile),
      GeneratedFileSpec(tlaPlusSyntaxGeneratedDir + ["SyntaxEnum.swift"], syntaxEnumFile),
      GeneratedFileSpec(tlaPlusSyntaxGeneratedDir + ["SyntaxKind.swift"], syntaxKindFile),
      GeneratedFileSpec(tlaPlusSyntaxGeneratedDir + ["SyntaxRewriter.swift"], syntaxRewriterFile),
      GeneratedFileSpec(tlaPlusSyntaxGeneratedDir + ["SyntaxTraits.swift"], syntaxTraitsFile),
      GeneratedFileSpec(tlaPlusSyntaxGeneratedDir + ["SyntaxVisitor.swift"], syntaxVisitorFile),
      GeneratedFileSpec(tlaPlusSyntaxGeneratedDir + ["TokenKind.swift"], tokenKindFile),
      GeneratedFileSpec(tlaPlusSyntaxGeneratedDir + ["Tokens.swift"], tokensFile),
      GeneratedFileSpec(tlaPlusSyntaxGeneratedDir + ["TriviaPieces.swift"], triviaPiecesFile),

      // TLAPlusSyntaxBuilder
      GeneratedFileSpec(tlaPlusSyntaxBuilderGeneratedDir + ["BuildableNodes.swift"], buildableNodesFile),
      GeneratedFileSpec(tlaPlusSyntaxBuilderGeneratedDir + ["ResultBuilders.swift"], resultBuildersFile),
      GeneratedFileSpec(
        tlaPlusSyntaxBuilderGeneratedDir + ["SyntaxExpressibleByStringInterpolationConformances.swift"],
        syntaxExpressibleByStringInterpolationConformancesFile
      ),
    ]

    // Upstream splits the nodes by first letter into nine files to balance
    // compile time. TLA+ has fewer nodes, so three files do.
    for (suffix, letters) in [("AD", "ABCD"), ("EM", "EFGHIJKLM"), ("NZ", "NOPQRSTUVWXYZ")] {
      fileSpecs += [
        GeneratedFileSpec(
          tlaPlusSyntaxGeneratedDir + ["syntaxNodes", "SyntaxNodes\(suffix).swift"],
          syntaxNode(nodesStartingWith: Array(letters))
        ),
        GeneratedFileSpec(
          tlaPlusSyntaxGeneratedDir + ["raw", "RawSyntaxNodes\(suffix).swift"],
          rawSyntaxNodesFile(nodesStartingWith: Array(letters))
        ),
      ]
    }

    let modules = Set(fileSpecs.compactMap { $0.pathComponents.first })
    let fileManager = FileManager.default

    var previouslyGeneratedFiles = Set(
      modules.flatMap { (module) -> [URL] in
        let generatedDir = destination.appendingPathComponent(module).appendingPathComponent(generatedDirName)
        guard let enumerator = fileManager.enumerator(at: generatedDir, includingPropertiesForKeys: nil) else {
          return []
        }
        return enumerator.compactMap { $0 as? URL }
          .filter { !$0.hasDirectoryPath }
          .map { $0.resolvingSymlinksInPath() }
      }
    )

    var written: [URL] = []
    for fileSpec in fileSpecs {
      var url = destination
      for component in fileSpec.pathComponents {
        url = url.appendingPathComponent(component)
      }
      try generateFile(contents: fileSpec.contents, destination: url, verbose: verbose)
      previouslyGeneratedFiles.remove(url.resolvingSymlinksInPath())
      written.append(url)
    }

    for file in previouslyGeneratedFiles {
      // All files in `previouslyGeneratedFiles` that haven't been removed from
      // the set above no longer exist. Remove them.
      try fileManager.removeItem(at: file)
    }

    try format(written, verbose: verbose)
  }
}

private func generateFile(
  contents: @autoclosure () -> String,
  destination: URL,
  verbose: Bool
) throws {
  try FileManager.default.createDirectory(
    atPath: destination.deletingLastPathComponent().path,
    withIntermediateDirectories: true,
    attributes: nil
  )

  if verbose {
    print("Generating \(destination.path)...")
  }
  let start = Date()
  try contents().write(to: destination, atomically: true, encoding: .utf8)
  if verbose {
    print("Generated \(destination.path) in \((Date().timeIntervalSince(start) * 1000).rounded() / 1000)s")
  }
}

/// Formats the generated files with the toolchain's `swift format`, which
/// stands in for upstream's `CodeGenerationFormat`.
private func format(_ files: [URL], verbose: Bool) throws {
  let process = Process()
  process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
  process.arguments = ["swift", "format", "format", "--in-place", "--parallel"] + files.map(\.path)
  if verbose {
    print("Formatting \(files.count) files...")
  }
  try process.run()
  process.waitUntilExit()
  guard process.terminationStatus == 0 else {
    throw FormatError(status: process.terminationStatus)
  }
  // Like upstream's generated files, ours tell the formatter to leave them alone.
  let marker = "// Do not edit directly!\n"
  for file in files {
    let text = try String(contentsOf: file, encoding: .utf8)
    try text.replacingOccurrences(of: marker, with: marker + "// swift-format-ignore-file\n")
      .write(to: file, atomically: true, encoding: .utf8)
  }
}

private struct FormatError: Error, CustomStringConvertible {
  let status: Int32
  var description: String { "swift format exited with status \(status)" }
}
