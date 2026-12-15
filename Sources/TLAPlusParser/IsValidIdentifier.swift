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
@_spi(RawSyntax) internal import TLAPlusSyntax
#else
@_spi(RawSyntax) import TLAPlusSyntax
#endif

/// Context in which to check if a name can be used as an identifier.
///
/// See `String.isValidTLAPlusIdentifier(for:)`.
public enum IdentifierCheckContext {
  /// A variable name, as in `VARIABLE x`.
  case variableName

  /// A record field selector, as in `record.x`. Some keywords such as
  /// `MODULE` are valid field names even though they cannot name variables.
  case memberAccess
}

extension String {
  /// Checks whether the entire string is a single TLA+ identifier in this
  /// context, with no surrounding whitespace, comments or other tokens.
  public func isValidTLAPlusIdentifier(for context: IdentifierCheckContext) -> Bool {
    let identifier: TokenSyntax
    switch context {
    case .variableName:
      var parser = Parser("VARIABLE \(self)")
      let decl = DeclSyntax.parse(from: &parser)
      guard parser.at(.endOfFile), !decl.hasError, !decl.hasWarning,
        let name = decl.as(VariableDeclSyntax.self)?.names.first?.name
      else { return false }
      identifier = name
    case .memberAccess:
      var parser = Parser("r.\(self)")
      let expr = ExprSyntax.parse(from: &parser)
      guard parser.at(.endOfFile), !expr.hasError, !expr.hasWarning,
        let access = expr.as(RecordFieldAccessExprSyntax.self)
      else { return false }
      identifier = access.field
    }

    // The parser re-kinds a field keyword as an identifier. Check the
    // raw text length too, since parsing can absorb trivia or more names.
    return identifier.rawTokenKind == .identifier && identifier.rawText.count == utf8.count
  }
}
