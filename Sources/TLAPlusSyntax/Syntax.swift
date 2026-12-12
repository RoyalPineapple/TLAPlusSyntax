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

// TLAPlusSyntax adaptation: safe value cursors and raw layout arrays.

/// The owner is retained so a deallocated tree's address can never validate a stale ID.
final class Revision: Sendable, Hashable {
  static func == (lhs: Revision, rhs: Revision) -> Bool { lhs === rhs }
  func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

public enum SyntaxKind: Sendable, Equatable {
  case sourceFile, unexpectedNodes, extramodularText, module, declarationList, extendsDeclaration, variablesDeclaration,
    operatorDeclaration, infixOperatorDeclaration, prefixOperatorDeclaration, postfixOperatorDeclaration
  case instanceDeclaration, substitution, theoremDeclaration, functionDeclaration, constantsDeclaration, assumptionDeclaration
  case recursiveDeclaration, operatorSignature
  case recordField, localDeclaration, terminalProof
  case structuredProof, proofStep, proofStepMarker, proofStepReference, proofQed, proofSuffices, proofCase, proofDefine, proofPick, proofTake, proofWitness, proofHave, newProofSymbol
  case useOrHideDeclaration, caseArm, proofUseBody, proofFactList, proofDefinitionList, proofModuleReference, proofOperatorReference
  case moduleSeparator, unnamedInstanceDeclaration, quantifierBinding
  case exceptUpdate, exceptPath, exceptField, exceptIndex
  case plusCalSourceFile, plusCalAlgorithm, plusCalVariableDecl, plusCalVariableBindingList, plusCalVariableBinding
  case plusCalDefinitionBlock, plusCalDefinitionList
  case plusCalWhileStmt, plusCalStatementList, plusCalAssignmentStmt
  case expression(ExprSyntax.Kind)
  case token(TokenKind)
}

/// A tree owns a single revision. Raw subtrees can be reused in many trees.
final class SyntaxDataArena: Sendable {
  let root: RawSyntax
  let offset: Int
  let diagnostics: [ParseDiagnostic]
  let revision = Revision()

  init(root: RawSyntax, diagnostics: [ParseDiagnostic] = [], offset: Int = 0) {
    self.root = root
    self.offset = offset
    self.diagnostics = diagnostics
  }
}

struct SyntaxData: Sendable {
  let raw: RawSyntax
  let absoluteInfo: AbsoluteSyntaxInfo
  let parentIndex: Int?
}

/// Type-erased syntax. The same raw node can occur at multiple positions.
public struct Syntax: SyntaxProtocol {
  let arena: SyntaxDataArena
  let data: SyntaxData

  init(arena: SyntaxDataArena, data: SyntaxData) {
    self.arena = arena
    self.data = data
  }

  package init(root: RawSyntax, diagnostics: [ParseDiagnostic] = [], offset: Int = 0) {
    self.init(
      arena: SyntaxDataArena(root: root, diagnostics: diagnostics, offset: offset),
      data: SyntaxData(raw: root, absoluteInfo: .forRoot(root, offset: offset), parentIndex: nil)
    )
  }

  public init(_ node: some SyntaxProtocol) { self = node._syntaxNode }
  public var _syntaxNode: Syntax { self }
  package var raw: RawSyntax { data.raw }
  var absoluteInfo: AbsoluteSyntaxInfo { data.absoluteInfo }
  var layoutIndexInParent: Int { absoluteInfo.layoutIndexInParent }

  public var id: SyntaxIdentifier {
    SyntaxIdentifier(owner: arena.revision, index: absoluteInfo.indexInTree)
  }

  public var root: Self {
    Self(
      arena: arena,
      data: SyntaxData(raw: arena.root, absoluteInfo: .forRoot(arena.root, offset: arena.offset), parentIndex: nil)
    )
  }

  public var parent: Self? {
    guard let index = data.parentIndex else { return nil }
    return root.descendant(at: index)
  }

  func childNodes(_ viewMode: SyntaxTreeViewMode) -> [Self] {
    var info = absoluteInfo.advancedToFirstChild()
    var result: [Self] = []
    for child in raw.children {
      if viewMode.shouldTraverse(node: child) {
        result.append(
          Self(
            arena: arena,
            data: SyntaxData(
              raw: child,
              absoluteInfo: info,
              parentIndex: absoluteInfo.indexInTree
            )
          )
        )
      }
      info = info.advancedBySibling(child)
    }
    return result
  }

  func descendant(at index: Int) -> Self? {
    guard index >= absoluteInfo.indexInTree,
      index < absoluteInfo.indexInTree + raw.totalNodes
    else { return nil }
    var current = self
    while current.absoluteInfo.indexInTree < index {
      guard let next = current.childNodes(.all).last(where: { $0.absoluteInfo.indexInTree <= index })
      else { return nil }
      current = next
    }
    return current
  }

  /// Rebuild the ancestor path through this node, retaining all other raw children.
  package func replacingRawDescendant(_ target: Self, with replacement: RawSyntax) -> RawSyntax? {
    let index = target.absoluteInfo.indexInTree
    guard arena === target.arena, index >= absoluteInfo.indexInTree,
      index < absoluteInfo.indexInTree + raw.totalNodes
    else { return nil }

    var cursor = self
    var ancestors: [(RawSyntax, Int)] = []
    while cursor.absoluteInfo.indexInTree < index {
      guard let child = cursor.childNodes(.all).last(where: { $0.absoluteInfo.indexInTree <= index }) else { return nil }
      ancestors.append((cursor.raw, child.layoutIndexInParent))
      cursor = child
    }
    var result = replacement
    for (var parent, childIndex) in ancestors.reversed() {
      parent.children[childIndex] = result
      result = parent
    }
    return result
  }
}

extension OperatorDeclSyntax {
  package init?(positioned syntax: Syntax) {
    guard case .definition(let declaration)? = DeclSyntax(syntax) else { return nil }
    self = declaration
  }

  package var rawSyntax: RawSyntax { DeclSyntax.definition(self).node }
}
