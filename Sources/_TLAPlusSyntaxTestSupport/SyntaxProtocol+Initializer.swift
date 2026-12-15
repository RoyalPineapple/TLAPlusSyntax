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
// Adapted for TLAPlusSyntax from swift-syntax 604.0.0: the Swift expression
// is built as text, since TLAPlusSyntax does not depend on swift-syntax.
//
//===----------------------------------------------------------------------===//

#if compiler(>=6)
@_spi(RawSyntax) public import TLAPlusSyntax
#else
@_spi(RawSyntax) import TLAPlusSyntax
#endif

/// A Swift call expression, as text: `callee(arguments)`.
private struct InitializerCall {
  var callee: String
  var arguments: [(label: String?, value: Argument)]

  indirect enum Argument {
    case text(String)
    case call(InitializerCall)
    case array([Argument])
  }

  /// Formats like swift-syntax's `InitializerExprFormat`: a call with more
  /// than one argument puts each on its own line, and so does an array whose
  /// text is longer than 30 characters.
  func formatted(indentation: String = "") -> String {
    let inner = indentation + "  "
    let rendered = arguments.map { argument in
      (argument.label.map { "\($0): " } ?? "") + Self.format(argument.value, indentation: inner)
    }
    if arguments.count > 1 && !callee.hasPrefix(".") {
      return callee + "(\n" + rendered.map { inner + $0 }.joined(separator: ",\n") + "\n" + indentation + ")"
    }
    return callee + "(" + rendered.joined(separator: ", ") + ")"
  }

  static func format(_ argument: Argument, indentation: String) -> String {
    switch argument {
    case .text(let text):
      return text
    case .call(let call):
      return call.formatted(indentation: indentation)
    case .array(let elements):
      let inner = indentation + "  "
      let short = "[" + elements.map { format($0, indentation: indentation) }.joined(separator: ", ") + "]"
      if short.count <= 30 {
        return short
      }
      return "[\n" + elements.map { inner + format($0, indentation: inner) }.joined(separator: ",\n") + "\n"
        + indentation + "]"
    }
  }
}

private func stringLiteral(_ text: String) -> String {
  var result = "\""
  for scalar in text.unicodeScalars {
    switch scalar {
    case "\"": result += "\\\""
    case "\\": result += "\\\\"
    case "\n": result += "\\n"
    case "\r": result += "\\r"
    case "\t": result += "\\t"
    default: result.unicodeScalars.append(scalar)
    }
  }
  return result + "\""
}

private extension TriviaPiece {
  var initializerExpr: InitializerCall.Argument {
    let (label, value) = Mirror(reflecting: self).children.first!
    let argument: String
    switch value {
    case let value as String:
      argument = stringLiteral(value)
    case let value as Int:
      argument = "\(value)"
    default:
      fatalError("Unknown associated value type")
    }
    return .call(InitializerCall(callee: ".\(label!)", arguments: [(nil, .text(argument))]))
  }
}

private extension Trivia {
  var initializerExpr: InitializerCall.Argument {
    if pieces.count == 1 {
      switch pieces.first {
      case .spaces(1):
        return .text(".space")
      case .newlines(1):
        return .text(".newline")
      default:
        break
      }
    }
    return .array(pieces.map(\.initializerExpr))
  }
}

extension SyntaxProtocol {
  /// Returns a Swift expression that, when parsed, constructs this syntax node
  /// (or at least an expression that's very close to constructing this node, the addition of a few manual upcast by hand is still needed).
  /// The intended use case for this is to print a syntax tree and create a substructure assertion from the generated expression.
  /// When `includeTrivia` is set to `false`, the token's leading and trailing trivia will not be included in the generated expression.
  ///
  /// - Warning: This is only designed for use in the debugger. Do not call it outside of the debugger.
  @available(*, deprecated, message: "For use in debugger only")
  public func debugInitCall(includeTrivia: Bool = true) -> String {
    return InitializerCall.format(self.debugInitCallExpr(includeTrivia: includeTrivia), indentation: "")
  }

  fileprivate func debugInitCallExpr(includeTrivia: Bool) -> InitializerCall.Argument {
    if type(of: self) != self.syntaxNodeType {
      let nestedInitCall = Syntax(self).asProtocol(SyntaxProtocol.self).debugInitCallExpr(includeTrivia: includeTrivia)
      var typeName = "\(type(of: self))"
      // If the type is `SyntaxChildChoices`, it is a nested type that needs to be qualified.
      if self is SyntaxChildChoices, let parent = parent {
        typeName = "\(parent.syntaxNodeType).\(typeName)"
      }
      return .call(InitializerCall(callee: typeName, arguments: [(nil, nestedInitCall)]))
    }

    if case .collection(let collectionElementType) = self.syntaxNodeType.structure {
      let typeName = String(describing: type(of: self))
      let elements = self.children(viewMode: .all).map {
        $0.as(collectionElementType)!.debugInitCallExpr(includeTrivia: includeTrivia)
      }
      return .call(InitializerCall(callee: typeName, arguments: [(nil, .array(elements))]))
    } else if let token = Syntax(self).as(TokenSyntax.self) {
      let tokenKind = token.tokenKind
      let tokenInitializerName: String
      let tokenKindArgument: String?
      if case .keyword(let keyword) = tokenKind {
        tokenInitializerName = "keyword"
        tokenKindArgument = ".\(keyword)"
      } else if tokenKind.decomposeToRaw().rawKind.defaultText != nil {
        tokenInitializerName = "\(String(describing: tokenKind))Token"
        tokenKindArgument = nil
      } else {
        let tokenKindStr = String(describing: tokenKind)
        tokenInitializerName = String(tokenKindStr[..<tokenKindStr.firstIndex(of: "(")!])
        tokenKindArgument = stringLiteral(token.text)
      }
      var arguments: [(label: String?, value: InitializerCall.Argument)] = []
      if let tokenKindArgument {
        arguments.append((nil, .text(tokenKindArgument)))
      }
      if includeTrivia && !token.leadingTrivia.isEmpty {
        arguments.append(("leadingTrivia", token.leadingTrivia.initializerExpr))
      }
      if includeTrivia && !token.trailingTrivia.isEmpty {
        arguments.append(("trailingTrivia", token.trailingTrivia.initializerExpr))
      }
      if token.presence != .present {
        arguments.append(("presence", .text(".missing")))
      }
      return .call(InitializerCall(callee: ".\(tokenInitializerName)", arguments: arguments))
    } else if case .layout(let layout) = self.syntaxNodeType.structure {
      let typeName = String(describing: type(of: self))
      var arguments: [(label: String?, value: InitializerCall.Argument)] = []
      for keyPath in layout {
        let label = childName(keyPath) ?? ""
        let value = self[keyPath: keyPath as! PartialKeyPath<Self>] as! SyntaxProtocol?
        let isUnexpected = label.hasPrefix("unexpected")
        if let value {
          arguments.append((isUnexpected ? nil : label, value.debugInitCallExpr(includeTrivia: includeTrivia)))
        }
      }
      return .call(InitializerCall(callee: typeName, arguments: arguments))
    } else {
      fatalError()
    }
  }
}
