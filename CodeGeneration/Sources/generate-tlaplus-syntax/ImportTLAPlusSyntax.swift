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
import SyntaxSupport
import Utils

enum ImportAccessLevel {
  case `public`
  case `internal`
}

func importTLAPlusSyntax(accessLevel: ImportAccessLevel = .internal) -> String {
  // Import all '@_spi'.
  var importingAttrs = "@_spi(RawSyntax) @_spi(ExperimentalLanguageFeatures) "
  var seen: Set<String> = []
  for node in NON_BASE_SYNTAX_NODES {
    if let spi = node.spi, seen.insert(spi).inserted {
      importingAttrs += "@_spi(\(spi)) "
    }
  }
  let visibilityKeyword: String
  switch accessLevel {
  case .internal:
    visibilityKeyword = "internal"
  case .public:
    visibilityKeyword = "public"
  }

  return """
    #if compiler(>=6)
    \(importingAttrs)\(visibilityKeyword) import TLAPlusSyntax
    #else
    \(importingAttrs)import TLAPlusSyntax
    #endif
    """
}
