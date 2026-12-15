//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
// The checks are pcal's ParseAlgorithm.java at tlaplus 5e4bb0c (MIT License,
// LICENSES/TLAPlus.txt): the errors that `getAlgorithm` reports after the
// grammar has matched, with pcal's wording. The functions name the methods
// they port.
//
//===----------------------------------------------------------------------===//

#if compiler(>=6)
internal import TLAPlusDiagnostics
internal import TLAPlusSyntax
#else
import TLAPlusDiagnostics
import TLAPlusSyntax
#endif

/// The pcal options that change which algorithms it accepts.
public struct PlusCalOptions: Sendable {
  /// pcal's `-label` option (also `label` in a `PlusCal options` line): add
  /// the labels the label rules require instead of reporting them missing.
  public var addsLabels: Bool

  public init(addsLabels: Bool = false) {
    self.addsLabels = addsLabels
  }
}

/// An error that pcal's `ParseAlgorithm` reports, in pcal's words.
public struct PlusCalError: ParserError {
  public let message: String

  public init(_ message: String) {
    self.message = message
  }
}

/// One statement as pcal's AST sees it after parsing: braced sequences are
/// spliced into the enclosing sequence, a label applies to the statement it
/// precedes, `call` followed by `return` or `goto` is one statement, and a
/// macro call is replaced by the macro's body.
private struct PlusCalStep {
  var label: TokenSyntax?
  /// The statement, without its label.
  var statement: StmtSyntax
  /// The node the statement's diagnostics point at.
  var location: Syntax
  /// For a `call`, the `return` or `goto` that follows it.
  var callContinuation: StmtSyntax?
  /// The assignment variables a macro expansion substituted, by the
  /// variable token they replace.
  var substitutions: [SyntaxIdentifier: String] = [:]
}

private struct PlusCalIssue: Hashable {
  let location: Syntax
  let message: String
  var call: Syntax?
}

private struct PlusCalChecker {
  let algorithm: AlgorithmSyntax
  let options: PlusCalOptions
  var diagnostics: [PlusCalIssue] = []
  /// pcal's `addedLabels`: statements that need a label and have none.
  var missingLabels: [PlusCalIssue] = []
  /// pcal's `hasLabel`: the algorithm has a label anywhere.
  var hasLabel = false
  /// pcal's `currentProcedure`.
  var currentProcedure: String? = nil
  /// Whether the body being checked is a procedure's (PcalTranslate's
  /// `currentProcedure`).
  var inProcedureBody = false
  /// The variables of all procedures: parameters and local variables.
  let procedureVariables: [String]
  let macros: [String: MacroDeclSyntax]

  init(algorithm: AlgorithmSyntax, options: PlusCalOptions) {
    self.algorithm = algorithm
    self.options = options
    var procedureVariables: [String] = []
    for procedure in algorithm.procedures {
      procedureVariables += procedure.parameters.map(\.name.text)
      procedureVariables += procedure.variables?.variables.map(\.name.text) ?? []
    }
    self.procedureVariables = procedureVariables
    var macros: [String: MacroDeclSyntax] = [:]
    for macro in algorithm.macros where macros[macro.name.text] == nil {
      macros[macro.name.text] = macro
    }
    self.macros = macros
  }

  mutating func error(_ node: some SyntaxProtocol, _ message: String) {
    diagnostics.append(PlusCalIssue(location: Syntax(node), message: message))
  }

  // MARK: getAlgorithm

  mutating func check() {
    checkLabelNames()
    checkForDuplicateMacros()
    let isMultiprocess = !algorithm.processes.isEmpty
    if isMultiprocess {
      // Processes come first, while `currentProcedure` is still unset.
      for process in algorithm.processes {
        checkBody(process.statements)
      }
      for procedure in algorithm.procedures {
        currentProcedure = procedure.name.text
        inProcedureBody = true
        checkBody(procedure.statements)
        inProcedureBody = false
      }
    } else {
      for procedure in algorithm.procedures {
        currentProcedure = procedure.name.text
        inProcedureBody = true
        checkBody(procedure.statements)
        inProcedureBody = false
      }
      // pcal checks the body after the procedures, with `currentProcedure`
      // still naming the last one.
      if let body = algorithm.body {
        checkBody(body.statements)
      }
    }
    // `AddedMessagesError`: a uniprocess algorithm without any label gets
    // its labels from pcal; otherwise every missing label is an error.
    if !missingLabels.isEmpty, !options.addsLabels, isMultiprocess || hasLabel {
      diagnostics += missingLabels
    }
  }

  /// `ExpandMacrosInStmtSeq`, `AddLabelsToStmtSeq` and `MakeLabeledStmtSeq`
  /// for one process, procedure or uniprocess body.
  mutating func checkBody(_ statements: StmtListSyntax) {
    let steps = expand(statements, inMacro: nil, depth: 0)
    var outAssigned: Set<String> = []
    _ = innerAddLabels(steps, firstLabeled: true, inWith: false, inAssigned: [], outAssigned: &outAssigned)
    classify(steps)
  }

  // MARK: GetLabel

  /// `GetLabel`: `Done` and `Error` are reserved, macros have no labels.
  mutating func checkLabelNames() {
    final class Labels: SyntaxVisitor {
      var labels: [(TokenSyntax, inMacro: Bool)] = []
      override func visit(_ node: LabeledStmtSyntax) -> SyntaxVisitorContinueKind {
        labels.append((node.label, node.ancestorOrSelf(mapping: { $0.as(MacroDeclSyntax.self) }) != nil))
        return .visitChildren
      }
    }
    let visitor = Labels(viewMode: .sourceAccurate)
    visitor.walk(algorithm)
    for (label, inMacro) in visitor.labels {
      hasLabel = true
      if inMacro {
        error(label, "A label may not appear in a macro.")
      }
      if label.text == "Done" || label.text == "Error" {
        error(label, "Cannot use `\(label.text)' as a label.")
      }
    }
  }

  /// `CheckForDuplicateMacros`.
  mutating func checkForDuplicateMacros() {
    var seen: Set<String> = []
    for macro in algorithm.macros where !seen.insert(macro.name.text).inserted {
      error(macro.name, "Multiple definitions of macro name `\(macro.name.text)'")
    }
  }

  // MARK: GetStmtSeq, GetCStmtSeq, ExpandMacrosInStmtSeq

  /// The statements of `list` as pcal's parser and macro expansion leave
  /// them, checking the statement-sequence rules of `GetStmtSeq`,
  /// `GetCStmtSeq`, `GetEither`, `GetWhile`, `GetWith` and `ExpandMacroCall`
  /// on the way.
  mutating func expand(
    _ list: StmtListSyntax,
    inMacro substitution: [String: ExprSyntax]?,
    depth: Int
  ) -> [PlusCalStep] {
    var steps: [PlusCalStep] = []
    var elements = Array(list)[...]
    while let element = elements.popFirst() {
      var label: TokenSyntax? = nil
      var statement = element
      if let labeled = element.as(LabeledStmtSyntax.self) {
        label = labeled.label
        statement = labeled.statement
      }
      if let block = statement.as(BlockStmtSyntax.self) {
        // `GetCStmtSeq`: the sequence is spliced in, the label goes to its
        // first statement.
        var inner = expand(block.statements, inMacro: substitution, depth: depth)
        if inner.isEmpty {
          error(block, "Empty statement list")
        } else if let label {
          if inner[0].label != nil {
            error(inner[0].location, "Duplicate labeling of statement")
          } else {
            inner[0].label = label
          }
        }
        steps += inner
        continue
      }
      if let call = statement.as(MacroCallStmtSyntax.self) {
        var expansion = expandMacroCall(call, outer: substitution, depth: depth)
        if !expansion.isEmpty, let label {
          expansion[0].label = label
        }
        steps += expansion
        continue
      }
      checkNestedSequences(statement)
      var step = PlusCalStep(label: label, statement: statement, location: Syntax(statement))
      if statement.is(CallStmtSyntax.self), let next = elements.first,
        next.is(ReturnStmtSyntax.self) || next.is(GotoStmtSyntax.self)
      {
        // `GetCallOrCallReturnOrCallGoto`.
        step.callContinuation = next
        elements = elements.dropFirst()
      }
      if let substitution, let assignment = statement.as(AssignmentStmtSyntax.self) {
        for single in assignment.assignments {
          guard let argument = substitution[single.variable.text] else { continue }
          // `SubstituteInSingleAssign`: the variable becomes the first
          // token of the argument, which must be an identifier.
          guard let first = argument.firstToken(viewMode: .sourceAccurate), case .identifier = first.tokenKind
          else {
            let text = argument.firstToken(viewMode: .sourceAccurate)?.text ?? ""
            error(single.variable, "Macro expansion substitutes `\(text)' for assignment variable")
            continue
          }
          step.substitutions[single.variable.id] = first.text
        }
      }
      steps.append(step)
    }
    if substitution == nil, steps.isEmpty, algorithm.leftBrace != nil, list.parent?.is(BlockStmtSyntax.self) != true {
      // `GetStmtSeq` in the c-syntax.
      if let parent = list.parent, !parent.is(IfStmtSyntax.self), !parent.is(ElseClauseSyntax.self) {
        error(parent, "Empty statement list")
      }
    }
    return steps
  }

  /// The rules on statement sequences inside one statement: `GetEither`,
  /// `GetWhile` and `GetWith`.
  mutating func checkNestedSequences(_ statement: StmtSyntax) {
    if let either = statement.as(EitherStmtSyntax.self) {
      if either.orClauses.isEmpty {
        error(either.eitherKeyword, "`either' statement has no `or'")
      }
      for clause in either.orClauses where clause.statements.isEmpty {
        error(clause.orKeyword, "`either' statement with empty `or' clause")
      }
    } else if let loop = statement.as(WhileStmtSyntax.self), loop.statements.isEmpty {
      error(loop.whileKeyword, "Missing body of while statement")
    } else if let with = statement.as(WithStmtSyntax.self), with.statements.isEmpty {
      error(with.withKeyword, "Missing body of with statement")
    }
  }

  /// `ExpandMacroCall`.
  mutating func expandMacroCall(
    _ call: MacroCallStmtSyntax,
    outer: [String: ExprSyntax]?,
    depth: Int
  ) -> [PlusCalStep] {
    guard let macro = macros[call.macro.text] else {
      error(call, "Macro \(call.macro.text) undefined")
      return []
    }
    guard macro.parameters.count == call.arguments.count else {
      error(call, "Macro \(call.macro.text) called with wrong number of arguments")
      return []
    }
    // A macro that calls itself would expand forever; pcal overflows its
    // stack, which it reports as an unknown error.
    guard depth < 100 else {
      error(call, "Unknown error at or before")
      return []
    }
    var substitution: [String: ExprSyntax] = [:]
    for (parameter, argument) in zip(macro.parameters, call.arguments) {
      substitution[parameter.name.text] = argument.expression
    }
    var steps = expand(macro.statements, inMacro: substitution, depth: depth + 1)
    if let outer {
      // An expansion inside another expansion substitutes again.
      for index in steps.indices {
        for (id, name) in steps[index].substitutions {
          if let argument = outer[name], let first = argument.firstToken(viewMode: .sourceAccurate) {
            steps[index].substitutions[id] = first.text
          }
        }
      }
    }
    for index in steps.indices {
      steps[index].location = Syntax(call)
    }
    return steps
  }

  // MARK: InnerAddLabels

  /// The variable names a step assigns.
  func assignedVariables(_ step: PlusCalStep) -> Set<String> {
    guard let assignment = step.statement.as(AssignmentStmtSyntax.self) else { return [] }
    return Set(assignment.assignments.map { step.substitutions[$0.variable.id] ?? $0.variable.text })
  }

  mutating func needsLabel(_ step: PlusCalStep) {
    if step.label == nil {
      // AddedMessagesError uses stmt.location(), which reports the
      // statement inside the macro and the location of its invocation.
      let statement = Syntax(step.statement)
      let call = statement.id == step.location.id ? nil : step.location
      missingLabels.append(PlusCalIssue(location: statement, message: "Missing label", call: call))
    }
  }

  /// `InnerAddLabels`: which statements need a label. Returns whether the
  /// statement after `steps` needs one.
  mutating func innerAddLabels(
    _ steps: [PlusCalStep],
    firstLabeled: Bool,
    inWith: Bool,
    inAssigned: Set<String>,
    outAssigned: inout Set<String>
  ) -> Bool {
    outAssigned = inAssigned
    var nextStepNeedsLabel = firstLabeled
    var hadOrAddedLabel = false
    for step in steps {
      if step.label != nil {
        hadOrAddedLabel = true
        outAssigned = []
        if inWith {
          error(step.location, "Label in `with' statement")
        }
      }
      if nextStepNeedsLabel {
        if inWith {
          error(step.location, "Statement follows `call' or `return' inside a `with' statement.")
        } else {
          needsLabel(step)
        }
        nextStepNeedsLabel = false
        hadOrAddedLabel = true
        outAssigned = []
      }
      let statement = step.statement
      if let ifStmt = statement.as(IfStmtSyntax.self) {
        var thenAssigned: Set<String> = []
        var elseAssigned: Set<String> = []
        nextStepNeedsLabel = innerAddLabels(
          expand(ifStmt.statements, inMacro: nil, depth: 0),
          firstLabeled: false,
          inWith: inWith,
          inAssigned: outAssigned,
          outAssigned: &thenAssigned
        )
        nextStepNeedsLabel =
          innerAddLabels(
            elseSteps(ifStmt),
            firstLabeled: false,
            inWith: inWith,
            inAssigned: outAssigned,
            outAssigned: &elseAssigned
          ) || nextStepNeedsLabel
        outAssigned = thenAssigned.union(elseAssigned)
      } else if let either = statement.as(EitherStmtSyntax.self) {
        var newOutAssigned: Set<String> = []
        for clause in [either.statements] + either.orClauses.map(\.statements) {
          var orAssigned: Set<String> = []
          nextStepNeedsLabel =
            innerAddLabels(
              expand(clause, inMacro: nil, depth: 0),
              firstLabeled: false,
              inWith: inWith,
              inAssigned: outAssigned,
              outAssigned: &orAssigned
            ) || nextStepNeedsLabel
          newOutAssigned.formUnion(orAssigned)
        }
        outAssigned = newOutAssigned
      } else if let loop = statement.as(WhileStmtSyntax.self) {
        if inWith {
          error(step.location, "`while' inside a `with' statement")
        } else {
          needsLabel(step)
        }
        hadOrAddedLabel = true
        outAssigned = []
        var newOutAssigned: Set<String> = []
        _ = innerAddLabels(
          expand(loop.statements, inMacro: nil, depth: 0),
          firstLabeled: false,
          inWith: false,
          inAssigned: outAssigned,
          outAssigned: &newOutAssigned
        )
        nextStepNeedsLabel = false
      } else if let with = statement.as(WithStmtSyntax.self) {
        var newOutAssigned: Set<String> = []
        nextStepNeedsLabel = innerAddLabels(
          expand(with.statements, inMacro: nil, depth: 0),
          firstLabeled: false,
          inWith: true,
          inAssigned: inWith ? inAssigned : [],
          outAssigned: &newOutAssigned
        )
        let previouslyAssigned = outAssigned
        outAssigned = newOutAssigned
        if !inWith {
          // pcal compares with the variables assigned before the whole
          // sequence (`inAssigned`), not before this statement.
          if !inAssigned.isDisjoint(with: outAssigned) {
            needsLabel(step)
            hadOrAddedLabel = true
            outAssigned = []
          } else if let variable = previouslyAssigned.intersection(outAssigned).sorted().first {
            // The translator (PcalTLAGen) then finds the variable assigned
            // twice in one step.
            let assignment = expand(with.statements, inMacro: nil, depth: 0).first {
              assignedVariables($0).contains(variable)
            }
            error(assignment?.location ?? step.location, "Multiple assignment to \(variable)")
          }
        }
      } else if statement.is(AssignmentStmtSyntax.self) {
        let assigned = assignedVariables(step)
        if outAssigned.isDisjoint(with: assigned) {
          outAssigned.formUnion(assigned)
        } else {
          if inWith {
            error(step.location, "Second assignment to same variable inside a `with' statement")
          } else {
            needsLabel(step)
          }
          hadOrAddedLabel = true
          outAssigned = assigned
        }
        nextStepNeedsLabel = false
      } else {
        nextStepNeedsLabel = false
        var assigned: Set<String> = []
        var isCallOrReturn = false
        var setsProcedureVariables = false
        if let call = statement.as(CallStmtSyntax.self) {
          isCallOrReturn = true
          if step.callContinuation?.is(ReturnStmtSyntax.self) == true || call.procedure.text == currentProcedure {
            setsProcedureVariables = true
          }
        } else if statement.is(ReturnStmtSyntax.self) {
          isCallOrReturn = true
          setsProcedureVariables = true
        } else if statement.is(GotoStmtSyntax.self) {
          nextStepNeedsLabel = true
        }
        if isCallOrReturn {
          nextStepNeedsLabel = true
          assigned.insert("stack")
          if setsProcedureVariables {
            assigned.formUnion(procedureVariables)
          }
        }
        if outAssigned.isDisjoint(with: assigned) {
          outAssigned.formUnion(assigned)
        } else {
          if inWith {
            error(step.location, "Call or return makes second assignment to a variable inside a `with' statement")
          } else {
            needsLabel(step)
          }
          hadOrAddedLabel = true
          outAssigned = assigned
        }
      }
    }
    return hadOrAddedLabel || nextStepNeedsLabel
  }

  /// The `else` part of an `if`: the `else` body, or the `elsif` as one
  /// nested `if` statement.
  mutating func elseSteps(_ ifStmt: IfStmtSyntax) -> [PlusCalStep] {
    switch ifStmt.elseBody {
    case .else(let clause)?:
      return expand(clause.statements, inMacro: nil, depth: 0)
    case .elsif(let elsif)?:
      return [PlusCalStep(statement: StmtSyntax(elsif), location: Syntax(elsif))]
    case nil:
      return []
    }
  }

  // MARK: ClassifyStmtSeq

  /// `ClassifyStmtSeq`: a `return` outside a procedure.
  mutating func classify(_ steps: [PlusCalStep]) {
    for step in steps {
      let statement = step.statement
      if statement.is(ReturnStmtSyntax.self) || step.callContinuation?.is(ReturnStmtSyntax.self) == true {
        if currentProcedure == nil {
          error(step.location, "return statement not in a procedure")
        } else if !inProcedureBody {
          // PcalTranslate's check, for a uniprocess body after procedures.
          error(step.location, "`return' statement not in procedure")
        }
      } else if let ifStmt = statement.as(IfStmtSyntax.self) {
        classify(expand(ifStmt.statements, inMacro: nil, depth: 0))
        classify(elseSteps(ifStmt))
      } else if let either = statement.as(EitherStmtSyntax.self) {
        for clause in [either.statements] + either.orClauses.map(\.statements) {
          classify(expand(clause, inMacro: nil, depth: 0))
        }
      } else if let loop = statement.as(WhileStmtSyntax.self) {
        classify(expand(loop.statements, inMacro: nil, depth: 0))
      } else if let with = statement.as(WithStmtSyntax.self) {
        classify(expand(with.statements, inMacro: nil, depth: 0))
      }
    }
  }
}

private struct MacroCallNote: ParserNote {
  let message = "macro called here"
}

extension ParseDiagnosticsGenerator {
  /// pcal's checks on an algorithm that matched the grammar.
  func plusCalDiagnostics(_ node: AlgorithmSyntax, options: PlusCalOptions) -> [Diagnostic] {
    var checker = PlusCalChecker(algorithm: node, options: options)
    checker.check()
    var seen: Set<PlusCalIssue> = []
    var result: [Diagnostic] = []
    for issue in checker.diagnostics {
      // Statements inside if, either, while and with are expanded more than
      // once; report each problem once.
      guard seen.insert(issue).inserted else { continue }
      let notes = issue.call.map { [Note(node: $0, message: MacroCallNote())] } ?? []
      result.append(Diagnostic(node: issue.location, message: PlusCalError(issue.message), notes: notes))
    }
    return result
  }
}
