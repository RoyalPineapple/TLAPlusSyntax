//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2023 Apple Inc. and the Swift project authors
// Licensed under Apache License v2.0 with Runtime Library Exception
//
// See https://swift.org/LICENSE.txt for license information
// See https://swift.org/CONTRIBUTORS.txt for the list of Swift project authors

//
// Adapted for TLAPlusSyntax: TLA+ has no experimental features.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

public enum ExperimentalFeature: CaseIterable {
  // TLA+ has no experimental language features. The type stays so the
  // generator keeps upstream's shape.

  public var featureName: String {
    switch self {}
  }

  public var documentationDescription: String {
    switch self {}
  }

  public var token: TokenSyntax {
    switch self {}
  }
}
