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
//===----------------------------------------------------------------------===//

// Adapted from SwiftSyntax's member access and subscript syntax at 51d9b4a7
// for the field and subscript components of a PlusCal assignment target.

import TLAPlusSyntax

public struct AssignmentIndexSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax
  public let leftSquare: TokenSyntax
  public let indices: [ExprSyntax]
  public let commas: [TokenSyntax]
  public let rightSquare: TokenSyntax

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalAssignmentIndex else { return nil }
    let children = node.children(viewMode: .all)
    guard children.count >= 3, children.count % 2 == 1,
      let leftSquare = punctuation(children[0], "["), let rightSquare = punctuation(children[children.count - 1], "]")
    else { return nil }
    var indices: [ExprSyntax] = []
    var commas: [TokenSyntax] = []
    for (offset, child) in children.dropFirst().dropLast().enumerated() {
      if offset % 2 == 0 {
        guard let index = ExprSyntax(child) else { return nil }
        indices.append(index)
      } else {
        guard let comma = punctuation(child, ",") else { return nil }
        commas.append(comma)
      }
    }
    self._syntaxNode = node._syntaxNode
    self.leftSquare = leftSquare
    self.indices = indices
    self.commas = commas
    self.rightSquare = rightSquare
  }

  public init(_ first: ExprSyntax, additionalIndices: [ExprSyntax] = []) {
    var fields: [RawSyntax] = [.leaf("[")]
    for (offset, index) in ([first] + additionalIndices).enumerated() {
      if offset > 0 { fields.append(.leaf(",")) }
      let raw = groupEmbeddedExpression(groupEmbeddedExpression(index, protecting: ","), protecting: ":=")._syntaxNode.raw
      fields.append(raw.prefixed(offset == 0 ? "" : " "))
    }
    fields.append(.leaf("]"))
    self = Self(Syntax(root: RawSyntax(.plusCalAssignmentIndex, fields)))!
  }
}

/// A contextual record field selector in an assignment target.
public struct AssignmentFieldSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax
  public let period: TokenSyntax
  public let name: RecordFieldNameSyntax
  public let nameToken: TokenSyntax

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalAssignmentField else { return nil }
    let children = node.children(viewMode: .all)
    guard children.count == 2, let period = punctuation(children[0], "."),
      let nameToken = TokenSyntax(children[1]), nameToken.tokenKind == .identifier,
      let name = try? RecordFieldNameSyntax(validating: nameToken.text), name.allowsExceptPath
    else { return nil }
    self._syntaxNode = node._syntaxNode
    self.period = period
    self.name = name
    self.nameToken = nameToken
  }

  public init(name: RecordFieldNameSyntax) throws {
    guard name.allowsExceptPath else { throw SyntaxError.invalidRecordFieldPosition(name.text) }
    self = Self(Syntax(root: RawSyntax(.plusCalAssignmentField, [.leaf("."), .leaf(name.text, .identifier)])))!
  }
}

/// The base variable and one or more positioned selectors of an assignment target.
public struct AssignmentPathSyntax: SyntaxProtocol {
  public enum Component: SyntaxProtocol {
    case index(AssignmentIndexSyntax)
    case field(AssignmentFieldSyntax)

    public init?(_ node: some SyntaxProtocol) {
      if let index = AssignmentIndexSyntax(node) {
        self = .index(index)
      } else if let field = AssignmentFieldSyntax(node) {
        self = .field(field)
      } else {
        return nil
      }
    }

    public var _syntaxNode: Syntax {
      switch self {
      case .index(let index): index._syntaxNode
      case .field(let field): field._syntaxNode
      }
    }
  }

  public let _syntaxNode: Syntax
  public let name: IdentifierSyntax
  public let nameToken: TokenSyntax
  public let components: [Component]

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalAssignmentPath else { return nil }
    let children = node.children(viewMode: .all)
    guard children.count >= 2, let name = identifier(children[0]), let nameToken = TokenSyntax(children[0]) else { return nil }
    var components: [Component] = []
    for child in children.dropFirst() {
      guard let component = Component(child) else { return nil }
      components.append(component)
    }
    self._syntaxNode = node._syntaxNode
    self.name = name
    self.nameToken = nameToken
    self.components = components
  }

  public init(name: IdentifierSyntax, first: Component, additionalComponents: [Component] = []) {
    let components = [first] + additionalComponents
    let children: [RawSyntax] = [.leaf(name.text, .identifier)] + components.map { $0._syntaxNode.raw }
    self = Self(Syntax(root: RawSyntax(.plusCalAssignmentPath, children)))!
  }
}

/// One PlusCal statement that updates multiple targets simultaneously.
public struct MultipleAssignmentStmtSyntax: SyntaxProtocol {
  public let _syntaxNode: Syntax
  public let assignments: [AssignmentStmtSyntax]
  public let assignmentSeparators: [TokenSyntax]
  public let trailingSemicolon: TokenSyntax?

  public init?(_ node: some SyntaxProtocol) {
    guard node.kind == .plusCalMultipleAssignmentStmt else { return nil }
    let children = node.children(viewMode: .all)
    guard children.count >= 3 else { return nil }
    let semicolon = children.last.flatMap { punctuation($0, ";") }
    let members = semicolon == nil ? children[...] : children.dropLast()
    guard members.count >= 3, members.count % 2 == 1 else { return nil }
    var assignments: [AssignmentStmtSyntax] = []
    var separators: [TokenSyntax] = []
    for (offset, child) in members.enumerated() {
      if offset % 2 == 0 {
        guard let assignment = AssignmentStmtSyntax(child), assignment.trailingSemicolon == nil else { return nil }
        assignments.append(assignment)
      } else {
        guard let separator = punctuation(child, "||") else { return nil }
        separators.append(separator)
      }
    }
    self._syntaxNode = node._syntaxNode
    self.assignments = assignments
    self.assignmentSeparators = separators
    self.trailingSemicolon = semicolon
  }

  public init(
    _ first: AssignmentStmtSyntax, _ second: AssignmentStmtSyntax, additionalAssignments: [AssignmentStmtSyntax] = [],
    trailingSemicolon: Bool = true
  ) {
    let assignments = [first, second] + additionalAssignments
    var children: [RawSyntax] = []
    for (offset, assignment) in assignments.enumerated() {
      if offset > 0 { children.append(.leaf("||", space: " ")) }
      let member = RawSyntax(.plusCalAssignmentStmt, Array(assignment._syntaxNode.raw.children.prefix(3)))
      children.append(member.prefixed(offset == 0 ? "" : " "))
    }
    if trailingSemicolon { children.append(.leaf(";")) }
    self = Self(Syntax(root: RawSyntax(.plusCalMultipleAssignmentStmt, children)))!
  }
}
