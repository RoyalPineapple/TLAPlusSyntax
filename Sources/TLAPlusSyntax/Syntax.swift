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
  case sourceFile, syntaxFragment, unexpectedNodes, extramodularText, module, declarationList, extendsDeclaration,
    variablesDeclaration,
    operatorDeclaration, infixOperatorDeclaration, prefixOperatorDeclaration, postfixOperatorDeclaration
  case instanceDeclaration, substitution, theoremDeclaration, functionDeclaration, constantsDeclaration, assumptionDeclaration
  case recursiveDeclaration, operatorSignature
  case recordField, localDeclaration, terminalProof
  case structuredProof, proofStep, proofStepMarker, proofQed, proofSuffices, proofCase, proofDefine, proofPick, proofTake, proofWitness, proofHave, newProofSymbol
  case useOrHideDeclaration, caseArm, proofUseBody, proofFactList, proofDefinitionList, proofModuleReference, proofOperatorReference
  case moduleSeparator, unnamedInstanceDeclaration, quantifierBinding
  case exceptUpdate, exceptPath, exceptField, exceptIndex
  case tlcConfiguration, tlcDirective, tlcConstantBinding, tlcValue
  case plusCalSourceFile, plusCalAlgorithm, plusCalVariableDecl, plusCalVariableBindingList, plusCalVariableBinding
  case plusCalDefinitionBlock, plusCalDefinitionList
  case plusCalMacroDeclList, plusCalMacroDecl, plusCalMacroParameterList, plusCalMacroArgumentList, plusCalMacroCallStmt
  case plusCalWhileStmt, plusCalStatementList, plusCalBlockStmt, plusCalAssignmentStmt
  case plusCalGuardStmt, plusCalAssertStmt, plusCalPrintStmt, plusCalGotoStmt, plusCalWithStmt, plusCalSkipStmt, plusCalIfStmt
  case plusCalEitherStmt, plusCalEitherClauseList, plusCalEitherClause
  case plusCalProcessList, plusCalProcessDecl, plusCalLabeledStmt
  case plusCalElsifClause, plusCalMultipleAssignmentStmt
  case plusCalAssignmentPath, plusCalAssignmentIndex, plusCalAssignmentField
  case plusCalProcedureList, plusCalProcedureDecl, plusCalCallStmt, plusCalReturnStmt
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
  var parent: SyntaxDataReference?
}

/// Siblings share one positioned parent. Only teardown can detach a link,
/// and only after its last observable owner has gone away.
final class SyntaxDataReference: @unchecked Sendable {
  private(set) var data: SyntaxData

  init(_ data: SyntaxData) {
    self.data = data
  }

  deinit {
    // Releasing a retained leaf must not recurse through a deep path.
    var pending = data.parent
    data.parent = nil
    while isKnownUniquelyReferenced(&pending), let ancestor = pending {
      pending = ancestor.data.parent
      ancestor.data.parent = nil
    }
  }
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
      data: SyntaxData(raw: root, absoluteInfo: .forRoot(root, offset: offset), parent: nil)
    )
  }

  public init(_ node: some SyntaxProtocol) { self = node._syntaxNode }
  public var _syntaxNode: Syntax { self }
  package var raw: RawSyntax { data.raw }
  package var parseDiagnostics: [ParseDiagnostic] { arena.diagnostics }

  /// The first diagnostic overlapping this occurrence's source bytes.
  package var overlappingParseDiagnostic: ParseDiagnostic? {
    guard !arena.diagnostics.isEmpty else { return nil }
    let sourceRange = position.utf8Offset..<endPosition.utf8Offset
    return arena.diagnostics.first { $0.range.overlaps(sourceRange) }
  }

  var absoluteInfo: AbsoluteSyntaxInfo { data.absoluteInfo }
  var layoutIndexInParent: Int { absoluteInfo.layoutIndexInParent }

  public var id: SyntaxIdentifier {
    SyntaxIdentifier(owner: arena.revision, index: absoluteInfo.indexInTree)
  }

  public var root: Self {
    Self(
      arena: arena,
      data: SyntaxData(raw: arena.root, absoluteInfo: .forRoot(arena.root, offset: arena.offset), parent: nil)
    )
  }

  public var parent: Self? {
    data.parent.map { Self(arena: arena, data: $0.data) }
  }

  func childNodes(_ viewMode: SyntaxTreeViewMode) -> [Self] {
    let children = raw.children
    guard !children.isEmpty else { return [] }
    let parent = SyntaxDataReference(data)
    var info = absoluteInfo.advancedToFirstChild()
    var result: [Self] = []
    for child in children {
      if viewMode.shouldTraverse(node: child) {
        result.append(
          Self(
            arena: arena,
            data: SyntaxData(
              raw: child,
              absoluteInfo: info,
              parent: parent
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
      var info = current.absoluteInfo.advancedToFirstChild()
      for child in current.raw.children {
        if index < info.indexInTree + child.totalNodes {
          current = Self(
            arena: arena,
            data: SyntaxData(raw: child, absoluteInfo: info, parent: SyntaxDataReference(current.data))
          )
          break
        }
        info = info.advancedBySibling(child)
      }
    }
    return current
  }

  /// Rebuild the ancestor path through this node, retaining all other raw children.
  package func replacingRawDescendant(_ target: Self, with replacement: RawSyntax) -> RawSyntax? {
    let index = target.absoluteInfo.indexInTree
    guard arena === target.arena, index >= absoluteInfo.indexInTree,
      index < absoluteInfo.indexInTree + raw.totalNodes
    else { return nil }

    var cursor = target
    var result = replacement
    while cursor.absoluteInfo.indexInTree != absoluteInfo.indexInTree {
      guard let parent = cursor.parent else { return nil }
      var layout = parent.raw
      layout.children[cursor.layoutIndexInParent] = result
      result = layout
      cursor = parent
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
