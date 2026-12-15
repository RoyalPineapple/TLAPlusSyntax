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
// Adapted for TLAPlusSyntax: the cases are the TLA+ node kinds of the schema in this directory.
//
//===----------------------------------------------------------------------===//


/// For every syntax node that shall be generated, this enum contains a case.
///
/// Using the cases of this enum, children of syntax nodes can refer the syntax
/// node that defines their layout.
public enum SyntaxNodeKind: String, CaseIterable, IdentifierConvertible, TypeConvertible {
  // Please keep this list sorted alphabetically

  case actionExpr
  case algorithm
  case algorithmBody
  case algorithmVariable
  case algorithmVariableList
  case algorithmVariables
  case argument
  case argumentClause
  case argumentList
  case arityClause
  case assertStep
  case assertStmt
  case assignmentSelectorList
  case assignmentStmt
  case assumeProve
  case assumptionDecl
  case awaitStmt
  case blockStmt
  case boundClause
  case boundQuantifierExpr
  case byProof
  case callStmt
  case caseArm
  case caseArmList
  case caseExpr
  case caseStep
  case chooseExpr
  case configArgumentClause
  case configCheckDeadlockDirective
  case configConstantBinding
  case configConstantBindingList
  case configConstantsDirective
  case configDirectiveList
  case configFile
  case configLiteralValue
  case configModuleScope
  case configName
  case configNameComponent
  case configNameComponentList
  case configNameDirective
  case configNameList
  case configNameListDirective
  case configSetValue
  case configValueList
  case configValueListElement
  case conjunctionExpr
  case conjunctionItem
  case conjunctionItemList
  case constantDecl
  case constantItem
  case constantItemList
  case decl
  case defineBlock
  case defineStep
  case definitionList
  case definitionsClause
  case disjunctionExpr
  case disjunctionItem
  case disjunctionItemList
  case eitherStmt
  case elseClause
  case exceptComponentList
  case exceptExpr
  case exceptFieldComponent
  case exceptIndexComponent
  case exceptSpec
  case exceptSpecList
  case expr
  case exprList
  case expressionElement
  case extendsClause
  case fairnessExpr
  case fieldSelector
  case functionApplicationExpr
  case functionConstructorExpr
  case functionDecl
  case functionSetExpr
  case generalIdentifierExpr
  case gotoStmt
  case haveStep
  case hypothesis
  case hypothesisList
  case idPrefixElement
  case idPrefixElementList
  case identifierDeclarator
  case identifierLHS
  case identifierTuple
  case ifExpr
  case ifStmt
  case indexSelector
  case infixOperatorDeclarator
  case infixOperatorExpr
  case infixOperatorLHS
  case instanceDecl
  case instantiation
  case labelExpr
  case labeledAssumeProve
  case labeledStmt
  case lambdaExpr
  case letDefinitionList
  case letExpr
  case macroCallStmt
  case macroDecl
  case macroDeclList
  case missing
  case missingDecl
  case missingExpr
  case missingProof
  case missingStmt
  case moduleDecl
  case moduleDefinitionDecl
  case moduleFact
  case moduleHeader
  case moduleName
  case moduleNameList
  case nameClause
  case nameElement
  case nameList
  case newSymbol
  case numberLiteralExpr
  case operatorApplicationExpr
  case operatorDecl
  case operatorReferenceExpr
  case orClause
  case orClauseList
  case otherArm
  case parameter
  case parameterClause
  case parameterList
  case parenExpr
  case pickStep
  case placeholder
  case placeholderList
  case postfixOperatorDeclarator
  case postfixOperatorExpr
  case postfixOperatorLHS
  case prefixOperatorDeclarator
  case prefixOperatorExpr
  case prefixOperatorLHS
  case printStmt
  case procedureDecl
  case procedureDeclList
  case procedureParameter
  case procedureParameterList
  case processDecl
  case processDeclList
  case proof
  case proofFact
  case proofFactList
  case proofStep
  case proofStepList
  case qedStep
  case quantifierBound
  case quantifierBoundList
  case realLiteralExpr
  case recordConstructorExpr
  case recordField
  case recordFieldAccessExpr
  case recordFieldList
  case recordFieldSet
  case recordFieldSetList
  case recordSetExpr
  case recursiveDecl
  case returnStmt
  case separatorDecl
  case setEnumerationExpr
  case setOfAllExpr
  case singleAssignment
  case singleAssignmentList
  case skipStmt
  case sourceFile
  case stmt
  case stmtList
  case stringLiteralExpr
  case structuredProof
  case subsetOfExpr
  case substitution
  case substitutionList
  case takeStep
  case terminalProof
  case theoremDecl
  case tupleExpr
  case unboundQuantifierExpr
  case unexpectedNodes
  case unitList
  case useOrHideDecl
  case variableDecl
  case whileStmt
  case withBinding
  case withBindingList
  case withClause
  case withStmt
  case witnessStep

  // Nodes that have special handling throughout the codebase

  case syntax
  case syntaxCollection
  case token

  /// `true` if this is one of the `missing*` cases.
  public var isMissing: Bool {
    switch self {
    case .missing, .missingDecl, .missingExpr, .missingProof, .missingStmt:
      return true
    default:
      return false
    }
  }

  public var isBase: Bool {
    switch self {
    case .decl, .expr, .proof, .stmt, .syntax, .syntaxCollection:
      return true
    default:
      return false
    }
  }

  public var identifier: String {
    return rawValue
  }

  public var uppercasedFirstWordRawValue: String {
    switch self {
    default:
      rawValue.withFirstCharacterUppercased
    }
  }

  public var syntaxType: String {
    switch self {
    case .syntax:
      return "Syntax"
    case .syntaxCollection:
      return "SyntaxCollection"
    default:
      return "\(uppercasedFirstWordRawValue)Syntax"
    }
  }

  public var isAvailableInDocc: Bool {
    if let node = SYNTAX_NODE_MAP[self], node.isExperimental {
      return false
    } else if isDeprecated {
      return false
    } else {
      return true
    }
  }

  public var protocolType: String {
    return "\(syntaxType)Protocol"
  }

  /// For base node types, generates the name of the protocol to which all
  /// concrete leaf nodes that derive from this base kind should conform.
  ///
  /// - Warning: This property can only be accessed for base node kinds; attempting to
  /// access it for a non-base kind will result in a runtime error.
  public var leafProtocolType: String {
    if isBase {
      return "_Leaf\(syntaxType)NodeProtocol"
    } else {
      fatalError("Only base kind can define leaf protocol")
    }
  }

  /// If the syntax kind has been renamed, the previous raw value that is now
  /// deprecated.
  public var deprecatedRawValue: String? {
    switch self {
    default: return nil
    }
  }

  public var deprecationMessage: String? {
    switch self {
    default: return nil
    }
  }

  public var isDeprecated: Bool {
    return rawValue.first == "_"
  }

  var deprecationAttribute: String? {
    if let deprecationMessage = deprecationMessage {
      "@available(*, deprecated, message: \(swiftStringLiteral(deprecationMessage)))"
    } else {
      #"@available(*, deprecated, renamed: "\#(syntaxType)")"#
    }
  }

  public var raw: RawSyntaxNodeKind {
    RawSyntaxNodeKind(syntaxNodeKind: self)
  }
}
