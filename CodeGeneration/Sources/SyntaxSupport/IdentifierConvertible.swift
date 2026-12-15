//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2014 - 2024 Apple Inc. and the Swift project authors
// Licensed under Apache License v2.0 with Runtime Library Exception
//
// See https://swift.org/LICENSE.txt for license information
// See https://swift.org/CONTRIBUTORS.txt for the list of Swift project authors
//
//===----------------------------------------------------------------------===//


/// Instances of a conforming type should provide an identifier to be used in code generation.
public protocol IdentifierConvertible {
  /// The name of the instance as an identifer.
  var identifier: String {
    get
  }
}

public extension IdentifierConvertible {
  /// ``identifier`` escaped as a base name suitable for call sites.
  var baseCallName: String {
    identifier.declNameOrVarCallName
  }

  /// ``identifier`` escaped as an enum case name suitable for call sites.
  var enumCaseCallName: String {
    memberCallName
  }

  /// ``identifier`` escaped as a member name suitable for call sites.
  var memberCallName: String {
    identifier.nonVarCallNameOrLabelDeclName
  }

  /// ``identifier`` escaped as an enum case name suitable for declaration sites.
  var enumCaseDeclName: String {
    identifier.declNameOrVarCallName
  }

  /// ``identifier`` escaped as a function name suitable for declaration sites.
  var funcDeclName: String {
    identifier.declNameOrVarCallName
  }

  /// ``identifier`` escaped as an argument label name suitable for declaration sites.
  var labelDeclName: String {
    identifier.nonVarCallNameOrLabelDeclName
  }

  /// ``identifier`` escaped as a variable name suitable for declaration sites.
  var varDeclName: String {
    identifier.declNameOrVarCallName
  }
}
