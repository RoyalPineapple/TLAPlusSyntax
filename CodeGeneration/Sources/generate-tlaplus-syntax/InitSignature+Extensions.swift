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

extension InitSignature {
  var compoundName: String {
    let renamedArguments = visibleChildren.map { child in
      if child.isUnexpectedNodes {
        return "_:"
      } else {
        return "\(child.labelDeclName):"
      }
    }.joined(separator: "")

    return "init(leadingTrivia:\(renamedArguments)trailingTrivia:)"
  }

  func generateInitializerAttributes() -> String {
    self.isExperimental ? "@_spi(ExperimentalLanguageFeatures) " : ""
  }

  func generateInitializerDeclHeader() -> String {
    if visibleChildren.isEmpty {
      return "public init()"
    }

    func createFunctionParameterSyntax(for child: Child) -> String {
      var paramType: String
      var isSomeOrAny = false
      if !child.kind.isNodeChoicesEmpty {
        paramType = "\(child.syntaxChoicesType)"
      } else if child.hasBaseType {
        paramType = "some \(child.syntaxNodeKind.protocolType)"
        isSomeOrAny = true
      } else {
        paramType = child.syntaxNodeKind.syntaxType
      }

      if child.isOptional {
        if isSomeOrAny {
          paramType = "(\(paramType))?"
        } else {
          paramType = "\(paramType)?"
        }
      }

      let parameterName = child.labelDeclName
      let names = child.isUnexpectedNodes ? "_ \(parameterName)" : parameterName
      return "\(names): \(paramType)\(child.defaultInitialization ?? "")"
    }

    var params = ["leadingTrivia: Trivia? = nil"]
    for child in visibleChildren {
      params.append(createFunctionParameterSyntax(for: child))
    }
    params.append("trailingTrivia: Trivia? = nil")

    let attributes = generateInitializerAttributes()

    return """
      \(attributes)public init(
      \(params.joined(separator: ",\n"))
      )
      """
  }

  func generateInitializerDocComment() -> DocComment {
    func generateParamDocComment(for child: Child) -> String? {
      if child.documentationAbstract.isEmpty {
        return nil
      }
      return "  - \(child.identifier): \(child.documentationAbstract)"
    }

    let formattedParams = """
      - Parameters:
        - leadingTrivia: Trivia to be prepended to the leading trivia of the node’s first token. \
      If the node is empty, there is no token to attach the trivia to and the parameter is ignored.
      \(visibleChildren.compactMap(generateParamDocComment).joined(separator: "\n"))
        - trailingTrivia: Trivia to be appended to the trailing trivia of the node’s last token. \
      If the node is empty, there is no token to attach the trivia to and the parameter is ignored.
      """.removingEmptyLines

    return DocComment.docCommentTrivia(from: formattedParams)
  }

  /// Create a builder-based convenience initializer, if needed.
  func createConvenienceBuilderInitializer(excluding excludedKind: SyntaxNodeKind? = nil) -> String? {
    // Only create the convenience initializer if at least one parameter
    // is different than in the default initializer generated above.
    var shouldCreateInitializer = false

    // Keep track of init parameters and result builder parameters in different
    // lists to make sure result builder params occur at the end, so that
    // they can use trailing closure syntax.
    var normalParameters: [String] = []
    var builderParameters: [String] = []
    var delegatedInitArgs: [String] = []

    for child in visibleChildren {
      /// The expression that is used to call the default initializer defined above.
      let produceExpr: String
      let childName = child.identifier

      if child.buildableType.isBuilderInitializable && child.syntaxNodeKind != excludedKind {
        // Allow initializing certain syntax collections with result builders
        shouldCreateInitializer = true
        let builderInitializableType = child.buildableType.builderInitializableType
        if child.buildableType.builderInitializableType != child.buildableType {
          let param = Node.from(type: child.buildableType).layoutNode!.singleNonDefaultedChild
          if child.isOptional {
            produceExpr =
              "\(childName)Builder().map { \(child.buildableType.syntaxBaseName)(\(param.labelDeclName): $0) }"
          } else {
            produceExpr = "\(child.buildableType.syntaxBaseName)(\(param.labelDeclName): \(childName)Builder())"
          }
        } else {
          produceExpr = "\(childName)Builder()"
        }
        builderParameters.append(
          "@\(builderInitializableType.resultBuilderType) \(childName)Builder: () throws -> \(builderInitializableType.syntax)"
        )
      } else {
        produceExpr = convertFromSyntaxProtocolToSyntaxType(child: child)
        normalParameters.append(
          "\(childName.nonVarCallNameOrLabelDeclName): \(child.parameterType)\(child.defaultInitialization ?? "")"
        )
      }
      delegatedInitArgs.append(child.isUnexpectedNodes ? produceExpr : "\(child.labelDeclName): \(produceExpr)")
    }

    guard shouldCreateInitializer else {
      return nil
    }

    let params =
      ["leadingTrivia: Trivia? = nil"] + normalParameters + builderParameters + ["trailingTrivia: Trivia? = nil"]
    let args = ["leadingTrivia: leadingTrivia"] + delegatedInitArgs + ["trailingTrivia: trailingTrivia"]

    let attributes = generateInitializerAttributes()

    return Decl(
      """
      /// A convenience initializer that allows initializing syntax collections using result builders
      \(attributes)public init(\(params.joined(separator: ", "))) rethrows
      """
    ) {
      "try self.init(\(args.joined(separator: ", ")))"
    }
  }
}

private func convertFromSyntaxProtocolToSyntaxType(
  child: Child
) -> String {
  let childName = child.identifier

  if child.buildableType.isBaseType && !child.kind.isNodeChoices {
    return "\(child.buildableType.syntaxBaseName)(fromProtocol: \(childName.declNameOrVarCallName))"
  }
  return "\(childName.declNameOrVarCallName)"
}

// Not taken from upstream: `makeArgumentsToInitializeNewestChildren` and
// `InitParameterMapping`, which serve child-history compatibility
// initializers. The TLA+ schema has no child history.
