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
// Adapted for TLAPlusSyntax from TLAPlusSyntax 604.0.0.
//
//===----------------------------------------------------------------------===//

import SyntaxSupport
import Utils

let syntaxVisitorFile = SourceFile {
  ("""
  /// The enum describes how the ``SyntaxVisitor`` should continue after visiting
  /// the current node.
  public enum SyntaxVisitorContinueKind {
    /// The visitor should visit the descendants of the current node.
    case visitChildren
    /// The visitor should avoid visiting the descendants of the current node.
    case skipChildren
  }
  """)

  Decl("open class SyntaxVisitor") {
    "public let viewMode: SyntaxTreeViewMode"

    ("""
    public init(viewMode: SyntaxTreeViewMode) {
      self.viewMode = viewMode
    }
    """)

    ("""
    /// Walk all nodes of the given syntax tree, calling the corresponding `visit`
    /// function for every node that is being visited.
    public func walk(_ node: some SyntaxProtocol) {
      dispatchVisit(Syntax(node))
    }
    """)

    for node in SYNTAX_NODES where !node.kind.isBase {
      ("""
      /// Visiting \(node.kind.doccLink) specifically.
      ///   - Parameter node: the node we are visiting.
      ///   - Returns: how should we continue visiting.
      \(node.apiAttributes())\
      open func visit(_ node: \(node.kind.syntaxType)) -> SyntaxVisitorContinueKind {
        return .visitChildren
      }
      """)

      ("""
      /// The function called after visiting \(node.kind.doccLink) and its descendants.
      ///   - node: the node we just finished visiting.
      \(node.apiAttributes())\
      open func visitPost(_ node: \(node.kind.syntaxType)) {}
      """)
    }

    ("""
    /// Visiting ``TokenSyntax`` specifically.
    ///   - Parameter token: the token we are visiting.
    ///   - Returns: how should we continue visiting.
    open func visit(_ token: TokenSyntax) -> SyntaxVisitorContinueKind {
      return .visitChildren
    }
    """)

    ("""
    /// The function called after visiting the node and its descendants.
    ///   - node: the node we just finished visiting.
    open func visitPost(_ node: TokenSyntax) {}
    """)

    // NOTE: '@inline(never)' because perf tests showed the best results.
    // It keeps 'dispatchVisit(_:)' function small, and make all 'case' bodies exactly the same pattern.
    // Which enables some optimizations.
    ("""
    @inline(never)
    private func visitTokenSyntaxImpl(_ node: Syntax) {
      _ = visit(TokenSyntax(unsafeCasting: node))
      // No children to visit.
      visitPost(TokenSyntax(unsafeCasting: node))
    }
    """)

    for node in NON_BASE_SYNTAX_NODES {
      ("""
      @inline(never)
      private func visit\(node.kind.syntaxType)Impl(_ node: Syntax) {
        if visit(\(node.kind.syntaxType)(unsafeCasting: node)) == .visitChildren {
          visitChildren(node)
        }
        visitPost(\(node.kind.syntaxType)(unsafeCasting: node))
      }
      """)
    }

    """
    // TLAPlusSyntax requires a lot of stack space in debug builds for syntax tree
    // visitation. In scenarios with reduced stack space (in particular dispatch
    // queues), this easily results in a stack overflow. To work around this issue,
    // use a less performant but also less stack-hungry version of TLAPlusSyntax's
    // SyntaxVisitor in debug builds.
    """
      + "\n"
      + IfConfig("DEBUG") {
        Decl(
          """
          /// Implementation detail of visit(_:). Do not call directly.
          ///
          /// Returns the function that shall be called to visit a specific syntax node.
          ///
          /// To determine the correct specific visitation function for a syntax node,
          /// we need to switch through a huge switch statement that covers all syntax
          /// types. In debug builds, the cases of this switch statement do not share
          /// stack space (rdar://55929175). Because of this, the switch statement
          /// requires about 15KB of stack space. In scenarios with reduced
          /// stack size (in particular dispatch queues), this often results in a stack
          /// overflow during syntax tree rewriting.
          ///
          /// To circumvent this problem, make calling the specific visitation function
          /// a two-step process: First determine the function to call in this function
          /// and return a reference to it, then call it. This way, the stack frame
          /// that determines the correct visitation function will be popped of the
          /// stack before the function is being called, making the switch's stack
          /// space transient instead of having it linger in the call stack.
          private func visitationFunc(for node: Syntax) -> (Syntax) -> Void
          """
        ) {
          Switch("node.raw.kind") {
            Case("case .token:") {
              "return self.visitTokenSyntaxImpl(_:)"
            }

            for node in NON_BASE_SYNTAX_NODES {
              Case("case .\(node.enumCaseCallName):") {
                ("return self.visit\(node.kind.syntaxType)Impl(_:)")
              }
            }
          }
        }

        ("""
        private func dispatchVisit(_ node: Syntax) {
          return visitationFunc(for: node)(node)
        }
        """)
      } else: {
        Decl(
          """
          private func dispatchVisit(_ node: Syntax)
          """
        ) {
          Switch("node.raw.kind") {
            Case("case .token:") {
              "self.visitTokenSyntaxImpl(node)"
            }

            for node in NON_BASE_SYNTAX_NODES {
              Case("case .\(node.enumCaseCallName):") {
                "self.visit\(node.kind.syntaxType)Impl(node)"
              }
            }
          }
        }
      }

    ("""
    private func visitChildren(_ node: Syntax) {
      for case let childDataRef? in node.layoutBuffer where viewMode.shouldTraverse(node: childDataRef.pointee.raw) {
        dispatchVisit(Syntax(arena: node.arena, dataRef: childDataRef))
      }
    }
    """)
  }
}
