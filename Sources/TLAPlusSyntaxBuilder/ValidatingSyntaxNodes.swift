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

#if compiler(>=6)
internal import TLAPlusDiagnostics
internal import TLAPlusParserDiagnostics
public import TLAPlusSyntax
#else
import TLAPlusDiagnostics
import TLAPlusParserDiagnostics
import TLAPlusSyntax
#endif

extension SyntaxProtocol {
  /// Return `node` if it has no syntax errors. Otherwise, throw an error
  /// with diagnostics describing the syntax errors.
  ///
  /// This allows clients to e.g. write `try DeclSyntax(validating: "VARIABLE x")`
  /// which constructs a ``DeclSyntax`` that's guaranteed to be free of syntax
  /// errors.
  public init(validating node: Self) throws {
    // pcal's label rules and TLC's configuration checks run on structurally
    // complete roots, so their errors don't set the tree's hasError flag.
    let hasError = node.hasError
    if hasError || node.kind == .algorithm || node.kind == .configFile {
      let diagnostics = ParseDiagnosticsGenerator.diagnostics(for: node)
      if hasError || diagnostics.contains(where: { $0.diagMessage.severity == .error }) {
        throw SyntaxStringInterpolationDiagnosticError(diagnostics: diagnostics, tree: Syntax(node))
      }
    }
    self = node
  }
}

extension Trivia {
  /// If `trivia` contains no unexpected trivia, return `trivia`, otherwise
  /// throw an error with diagnostics describing the unexpected trivia.
  public init(validating trivia: Trivia) throws {
    self = trivia
    if pieces.contains(where: { $0.isUnexpected }) {
      var diagnostics: [Diagnostic] = []
      let tree = TokenSyntax.endOfFileToken(leadingTrivia: self)
      var offset = 0
      for piece in pieces {
        if case .unexpectedText(let contents) = piece {
          diagnostics.append(
            Diagnostic(
              node: Syntax(tree),
              position: tree.position.advanced(by: offset),
              message: UnexpectedTrivia(triviaContents: contents)
            )
          )
        }
        offset += piece.sourceLength.utf8Length
      }
      throw SyntaxStringInterpolationDiagnosticError(diagnostics: diagnostics, tree: Syntax(tree))
    }
  }
}
