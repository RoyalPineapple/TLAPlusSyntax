import Foundation
import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax

private struct ControlError: Error, CustomStringConvertible {
  let description: String
  init(_ description: String) { self.description = description }
}

private func singleIndex(of assignment: AssignmentStmtSyntax) -> ExprSyntax? {
  guard let path = assignment.path, path.components.count == 1,
    case .index(let selector) = path.components[0], selector.indices.count == 1
  else { return nil }
  return selector.indices.first
}

private final class StatementVisitor: SyntaxVisitor {
  var ids: [SyntaxIdentifier] = []
  var previousValues: [SyntaxIdentifier] = []
  var localValues: [SyntaxIdentifier] = []
  var guards: [SyntaxIdentifier] = []
  var assertions: [SyntaxIdentifier] = []
  var sequentialDomains: [SyntaxIdentifier] = []
  var processDomains: [SyntaxIdentifier] = []
  var conditions: [SyntaxIdentifier] = []

  override func visit(_ node: ExprSyntax) -> SyntaxVisitorContinueKind {
    if node.expressionKind == .previousValue { previousValues.append(node.id) }
    if node.parent?.kind == .plusCalVariableBinding,
      node.parent?.parent?.parent?.parent?.kind == .plusCalProcessDecl {
      localValues.append(node.id)
    }
    if node.parent?.kind == .plusCalGuardStmt { guards.append(node.id) }
    if node.parent?.kind == .plusCalAssertStmt { assertions.append(node.id) }
    if node.parent?.kind == .plusCalAssignmentStmt || node.parent?.kind == .plusCalGuardStmt {
      ids.append(node.id)
    }
    if node.parent?.kind == .plusCalVariableBinding,
      node.parent?.parent?.parent?.kind == .plusCalWithStmt {
      var ancestor = node.parent
      while let current = ancestor {
        if current.kind == .plusCalAlgorithm {
          sequentialDomains.append(node.id)
          break
        }
        if current.kind == .plusCalProcessDecl {
          processDomains.append(node.id)
          break
        }
        ancestor = current.parent
      }
    }
    if node.parent?.kind == .plusCalIfStmt { conditions.append(node.id) }
    return .visitChildren
  }
}

/// Physical anchors in the pinned files, independent of the parser and its ranges.
private enum Fixture: String {
  case increase = "AddTwo.tla", highest = "FindHighest.tla", consensus = "Consensus.tla"
  case simple = "Simple.tla", simpleRegular = "SimpleRegular.tla"
  case sum = "SumSequence.tla", lock = "Lock.tla", peterson = "Peterson.tla"
  case reachable = "Reachable.tla", barriers = "Barriers.tla", quicksort = "Quicksort.tla"
  case binarySearch = "BinarySearch.tla"

  case bpcon = "BPConProof.tla", pcon = "PConProof.tla", voting = "VoteProof.tla"

  case slush = "Slush.tla", dining = "DiningPhilosophers.tla", paxos = "MultiPaxos.tla"
  case queens = "QueensPluscal.tla", least = "LeastCircularSubstring.tla"
  case modelChecker = "TLCMC.tla", sailfish = "Sailfish.tla", transaction = "2PCwithBTM.tla"
  case bakery = "Bakery.tla", boulanger = "Boulanger.tla", mutex = "DijkstraMutex.tla"
  case ring = "ChangRoberts.tla"
  case kv = "KVsnap.tla", parallel = "ParReach.tla", echo = "Echo.tla"
  case ack = "EWD687aPlusCal.tla", token = "EWD998PCal.tla"

  var editsLocal: Bool { self == .kv || self == .token }
  var verifiesProcessLocals: Bool { editsLocal || self == .parallel || self == .echo || self == .ack }

  var pProcesses: Bool { self == .slush || self == .dining || self == .paxos }
  var isPStyle: Bool { self == .queens || self == .least }
  var checksBodies: Bool { self == .modelChecker || self == .sailfish || self == .transaction }
  var checksTransfer: Bool { self == .bakery || self == .boulanger || self == .mutex }
  var epilogue: String? {
    switch self {
    case .bakery, .boulanger: "    this ends the comment containing the PlusCal code"
    case .mutex: "Notes on the PlusCal version:"
    case .transaction: " .'"
    case .consensus: "The PlusCal translator"
    case .bpcon: "Below is the TLA+ translation, as produced by the translator."
    case .pcon: "The translator produces the following TLA+ specification"
    case .voting: "The following is the TLA+ specification produced by the translation."
    default: nil
    }
  }

  var editsDomain: Bool { self == .bpcon || self == .pcon || self == .voting }
  var editsCondition: Bool { self == .reachable || self == .barriers || self == .quicksort || self == .binarySearch }
  var isFair: Bool { self == .modelChecker || self == .sum || self == .reachable || self == .quicksort || self == .binarySearch }

  var name: String {
    switch self {
    case .slush: "Slush"
    case .dining: "DiningPhilosophers"
    case .paxos: "MultiPaxos"
    case .queens: "Queens"
    case .least: "LeastCircularSubstring"
    case .modelChecker: "ModelChecker"
    case .sailfish: "Sailfish"
    case .transaction: "TransactionCommit"
    case .bakery: "Bakery"
    case .boulanger: "Boulanger"
    case .mutex: "Mutex"
    case .ring: "ChangRoberts"
    case .kv: "KVsnap"
    case .parallel: "ParallelReachability"
    case .echo: "Echo"
    case .ack: "DS"
    case .token: "ewd998"
    case .bpcon: "BPCon"
    case .pcon: "PCon"
    case .voting: "Voting"
    case .increase: "Increase"
    case .highest: "Highest"
    case .consensus: "Consensus"
    case .simple: "Simple"
    case .simpleRegular: "SimpleRegular"
    case .sum: "SumSequence"
    case .lock: "Lock"
    case .peterson: "Peterson"
    case .reachable: "Reachable"
    case .barriers: "Barriers"
    case .quicksort: "Quicksort"
    case .binarySearch: "BinarySearch"
    }
  }

  var anchor: (prefix: String, expression: String) {
    switch self {
    case .slush: ("if ", "Terminate")
    case .dining: ("if ", "hungry")
    case .paxos: ("await ", "node[r].leader # r")
    case .queens: (#"with queens \in "#, "todo")
    case .least: ("L7:     if ", "b[j % n] < b[(k + i + 1) % n]")
    case .modelChecker: ("if (", #"state \in ViolationStates"#)
    case .sailfish: ("if (", "r > 2")
    case .transaction: ("F1: if (", "TMMAYFAIL")
    case .bakery: ("if (", "num[i] > max")
    case .boulanger: ("await ", "~ flag[nxt]")
    case .mutex: ("if (", "k # self")
    case .ring: ("msgs[succ(self)] := ", #"@ \cup {Id[self]}"#)
    case .kv: ("snapshotStore = ", #"[k \in Key |-> NoVal]"#)
    case .parallel: ("if (", #"u \notin marked"#)
    case .echo: ("if (", #"self # initiator /\ rcvd = 1"#)
    case .ack: ("when ", "pendingAck(network, self)")
    case .token: (#"variables active \in "#, "BOOLEAN")
    case .bpcon: (#"with (b \in "#, "Ballot")
    case .pcon: (#"or     with (S \in "#, "SUBSET Value")
    case .voting: (#"or     with (v \in "#, "Value")
    case .increase: ("x := ", "x + 2")
    case .highest: ("i := ", "i + 1")
    case .consensus: ("when ", "chosen = {}")
    case .simple: ("a: x[self] := ", "1")
    case .simpleRegular: ("a1: x[self] := ", "{0,1}")
    case .sum: ("n := ", "n+1")
    case .reachable: ("if (", #"v \notin marked"#)
    case .barriers: ("if (", "rdv = N")
    case .quicksort: ("if (", "Cardinality(I) = 1")
    case .binarySearch: ("if (", "mval = val")
    case .lock: ("await ", "l = 1")
    case .peterson: ("await ", #"~c[Other(self)] \/ turn = self"#)
    }
  }

  var originalKind: ExprSyntax.Kind {
    switch self {
    case .slush, .dining, .queens: .reference
    case .least: .infix(.lessThan)
    case .modelChecker: .infix(.member)
    case .transaction: .reference
    case .bakery, .sailfish: .infix(.greaterThan)
    case .boulanger: .prefix(.not)
    case .paxos, .mutex: .infix(.notEqual)
    case .ring: .infix(.union)
    case .kv: .functionConstructor
    case .parallel: .infix(.notMember)
    case .echo: .infix(.and)
    case .ack: .operatorApplication
    case .token: .builtinSet
    case .bpcon, .voting: .reference
    case .pcon: .prefix(.subset)
    case .increase, .highest, .sum: .infix(.add)
    case .consensus, .lock, .barriers, .quicksort, .binarySearch: .infix(.equal)
    case .reachable: .infix(.notMember)
    case .peterson: .infix(.or)
    case .simple: .integer
    case .simpleRegular: .setEnumeration
    }
  }

  private func processWrites(_ algorithm: AlgorithmSyntax) throws -> [AssignmentStmtSyntax] {
    guard algorithm.loop == nil, let processes = algorithm.processes, processes.count == 1,
      processes[0].name.text == "proc", processes[0].bindingOperator.text == #"\in"#,
      processes[0].domain.trimmedDescription == "0..N-1"
    else { throw ControlError("Expected the indexed process declaration") }
    let items = processes[0].statements
    let labels = items.compactMap { $0.as(LabeledStmtSyntax.self) }
    guard labels.count == items.count,
      labels.map(\.label.text) == (self == .simple ? ["a", "b"] : ["a1", "a2", "b"])
    else { throw ControlError("Unexpected process labels") }
    let writes = try labels.map { item -> AssignmentStmtSyntax in
      if self == .simpleRegular && item.label.text == "b" {
        guard case .with(let binding) = item.statement, binding.name.text == "v",
          binding.domain.trimmedDescription == "x[(self-1) % N]", binding.statements.count == 1,
          case .assignment(let write) = binding.statements[0], write.value.trimmedDescription == "v"
        else { throw ControlError("Expected the labeled read and nested write") }
        return write
      }
      guard case .assignment(let write) = item.statement else { throw ControlError("Expected a labeled write") }
      return write
    }
    let indices = writes.compactMap { singleIndex(of: $0) }
    guard writes.map(\.target.text) == (self == .simple ? ["x", "y"] : ["x", "x", "y"]),
      indices.allSatisfy({ $0.trimmedDescription == "self" }),
      Set(indices.map(\.id)).count == writes.count,
      self != .simple || writes.last?.value.trimmedDescription == "x[(self-1) % N]"
    else { throw ControlError("Incorrect indexed assignment occurrences") }
    return writes
  }

  private func processLoop(_ algorithm: AlgorithmSyntax) throws -> (ExprSyntax, [SyntaxIdentifier]) {
    guard algorithm.loop == nil, let processes = algorithm.processes, processes.count == 1,
      processes[0].domain.trimmedDescription == "1..2", processes[0].statements.count == 1,
      case .labeled(let head) = processes[0].statements[0], head.label.text == (self == .lock ? "l0" : "a0"),
      case .whileLoop(let loop) = head.statement, loop.condition.trimmedDescription == "TRUE",
      case .skip(let first)? = loop.statements.first
    else { throw ControlError("Expected a labeled process loop beginning with skip") }
    let labels = loop.statements.dropFirst().compactMap { $0.as(LabeledStmtSyntax.self) }
    guard labels.count == loop.statements.count - 1 else { throw ControlError("Missing process label") }
    if self == .lock {
      guard labels.map(\.label.text) == ["l1", "cs", "l2"],
        case .macroCall(let enter) = labels[0].statement, enter.name.text == "Lock",
        case .skip(let second) = labels[1].statement, first.id != second.id,
        case .macroCall(let leave) = labels[2].statement, leave.name.text == "Unlock",
        let macros = algorithm.macros, macros.map(\.name.text) == ["Lock", "Unlock"],
        macros[0].statements.count == 2, case .guardStatement(let wait) = macros[0].statements[0],
        case .assignment(let take) = macros[0].statements[1],
        case .assignment(let release)? = macros[1].statements.first
      else { throw ControlError("Unexpected Lock macros or loop body") }
      return (wait.condition, [wait.condition.id, take.value.id, release.value.id])
    }
    guard labels.map(\.label.text) == ["a1", "a2", "a3", "cs", "a4"],
      case .assignment(let start) = labels[0].statement, singleIndex(of: start)?.trimmedDescription == "self",
      case .assignment(let turn) = labels[1].statement, turn.target.text == "turn",
      case .guardStatement(let wait) = labels[2].statement, wait.keyword.text == "await",
      case .skip(let second) = labels[3].statement, first.id != second.id,
      case .assignment(let end) = labels[4].statement, singleIndex(of: end)?.trimmedDescription == "self"
    else { throw ControlError("Unexpected Peterson loop body") }
    return (wait.condition, [start.value.id, turn.value.id, wait.condition.id, end.value.id])
  }

  private func conditions(_ algorithm: AlgorithmSyntax) throws -> [ExprSyntax] {
    if self == .barriers {
      guard case .labeled(let first)? = algorithm.processes?.first?.statements.first,
        case .whileLoop(let loop) = first.statement
      else { throw ControlError("Expected the process loop") }
      let branches = loop.statements.compactMap { statement -> LabeledStmtSyntax? in
        guard case .labeled(let label) = statement, case .ifStatement = label.statement else { return nil }
        return label
      }
      guard branches.map(\.label.text) == ["a3", "a9"] else { throw ControlError("Missing conditional labels") }
      return try zip(branches, ["a4", "a10"]).map { label, inner in
        guard case .ifStatement(let branch) = label.statement, branch.elseStatements == nil,
          branch.trailingSemicolon != nil, branch.thenStatements.count == 1,
          case .labeled(let signal) = branch.thenStatements[0], signal.label.text == inner,
          case .macroCall(let call) = signal.statement, call.name.text == "Signal"
        else { throw ControlError("Missing labeled Signal call") }
        return branch.condition
      }
    }
    if self == .binarySearch {
      guard case .with(let group)? = algorithm.loop?.statements.first,
        group.bindings.map(\.name.text) == ["mid", "mval"],
        group.bindings.last?.initialValue?.trimmedDescription == "seq[mid]",
        case .ifStatement(let first)? = group.statements.first,
        let second = first.elseIf, first.elseStatements == nil,
        second.condition.trimmedDescription == "val < mval",
        case .assignment(let low)? = second.elseStatements?.first, low.target.text == "low"
      else { throw ControlError("Expected grouped bindings and BinarySearch else-if chain") }
      return [first.condition, second.condition]
    }
    guard case .with(let outer)? = algorithm.loop?.statements.first, outer.bindings.count == 1,
      case .ifStatement(let branch)? = outer.statements.first, let alternative = branch.elseStatements
    else { throw ControlError("Expected both arms inside a with statement") }
    if self == .quicksort {
      guard case .with(let group)? = alternative.first,
        group.bindings.map(\.name.text) == ["p", "I1", "I2", "newseq"],
        group.bindings.compactMap(\.initializerOperator?.text) == [#"\in"#, "=", "=", #"\in"#],
        group.bindings.map(\.trailingSeparator?.text) == [",", ",", ",", nil],
        group.bindings.last?.initialValue?.trimmedDescription == "Partitions(I, p, seq)",
        group.statements.count == 2, branch.thenStatements.count == 1
      else { throw ControlError("Unexpected Quicksort binding order, separators or branch statements") }
    } else {
      guard branch.thenStatements.count == 2, alternative.count == 1,
        case .assignment(let update) = alternative[0], update.target.text == "vroot"
      else { throw ControlError("Unexpected Reachable branch statements") }
    }
    return [branch.condition]
  }

  private func choiceDomains(_ algorithm: AlgorithmSyntax) throws -> (ExprSyntax, [SyntaxIdentifier]) {
    let names = self == .voting ? ["acceptor"] : (self == .pcon ? ["acceptor", "leader"] : ["acceptor", "leader", "facceptor"])
    guard let processes = algorithm.processes, processes.map(\.name.text) == names,
      case .labeled(let acc)? = processes[0].statements.first, acc.label.text == "acc",
      case .whileLoop(let loop) = acc.statement, case .with(let ballot)? = loop.statements.first,
      ballot.name.text == "b", let choice = ballot.statements.first?.as(EitherStmtSyntax.self)
    else { throw ControlError("Expected ballot choice in the acceptor loop") }
    var domains = [ballot.domain]
    func check(_ either: EitherStmtSyntax, calls: [String], bindings: [Int: String]) throws {
      guard either.clauses.count == calls.count else { throw ControlError("Incorrect choice count") }
      for (index, clause) in either.clauses.enumerated() {
        guard !clause.isBraced, clause.orKeyword?.text == (index == 0 ? nil : "or"),
          clause.statements.count == 1, var statement = clause.statements.first
        else { throw ControlError("Invalid choice clause") }
        if let name = bindings[index] {
          guard case .with(let binding) = statement, binding.name.text == name,
            binding.bindingOperator.text == #"\in"#, binding.statements.count == 1
          else { throw ControlError("Expected membership binding in choice") }
          domains.append(binding.domain)
          statement = binding.statements[0]
        }
        guard case .macroCall(let call) = statement, call.name.text == calls[index]
        else { throw ControlError("Unexpected macro in choice") }
      }
    }
    if self == .voting {
      try check(choice, calls: ["IncreaseMaxBal", "VoteFor"], bindings: [1: "v"])
    } else {
      try check(choice, calls: self == .pcon ? ["Phase1b", "Phase2b"] : ["Phase1b", "Phase2av", "Phase2b", "LearnsSent"], bindings: [:])
      guard case .labeled(let ldr)? = processes[1].statements.first, ldr.label.text == "ldr",
        case .whileLoop(let leader) = ldr.statement, let options = leader.statements.first?.as(EitherStmtSyntax.self)
      else { throw ControlError("Expected a second choice in the leader loop") }
      if self == .pcon {
        try check(options, calls: ["Phase1a", "Phase1c", "Phase2a"], bindings: [1: "S", 2: "v"])
      } else {
        try check(options, calls: ["Phase1a", "Phase1c"], bindings: [:])
      }
    }
    return (domains[self == .bpcon ? 0 : 1], domains.map(\.id))
  }

  private func processTarget(
    _ algorithm: AlgorithmSyntax, visitor: StatementVisitor
  ) throws -> (ExprSyntax, [SyntaxIdentifier]) {
    guard let processes = algorithm.processes, processes.count == 1, let process = processes.first,
      process.fairness == (self == .echo ? nil : .weak), process.plusToken == nil,
      process.fairKeyword?.text == (self == .echo ? nil : "fair"),
      let locals = process.localVariables, locals.keyword.text == "variables",
      let initial = locals.bindings.first?.initialValue,
      visitor.localValues == locals.bindings.compactMap(\.initialValue?.id),
      Set(visitor.localValues).count == locals.bindings.count
    else { throw ControlError("Unexpected process fairness or local initializer traversal in \(name)") }
    let names = locals.bindings.map(\.name.text)
    if self == .kv {
      guard names == ["snapshotStore", "read_keys", "write_keys", "ops"],
        process.statements.compactMap({ $0.as(LabeledStmtSyntax.self)?.label.text }) == ["START", "READ", "UPDATE", "COMMIT"]
      else { throw ControlError("Incorrect snapshot labels or process locals") }
      return (initial, visitor.localValues)
    }
    if self == .echo {
      guard names == ["parent", "children", "rcvd", "nbrs"], process.statements.count == 3,
        case .labeled(let start) = process.statements[0], case .ifStatement(let first) = start.statement,
        case .labeled(let read) = process.statements[1], case .whileLoop(let loop) = read.statement,
        case .with(let binding)? = loop.statements.first, binding.statements.count == 3,
        case .ifStatement(let receive) = binding.statements[1], case .ifStatement(let child) = binding.statements[2],
        case .assertStatement(let message)? = receive.thenStatements.first,
        case .labeled(let end) = process.statements[2], case .ifStatement(let send) = end.statement,
        case .assertStatement(let parent)? = send.thenStatements.first,
        message.condition.trimmedDescription == #"(msg.kind = "m")"#,
        parent.condition.trimmedDescription == #"(parent \in nbrs)"#,
        visitor.assertions == [message.condition.id, parent.condition.id]
      else { throw ControlError("Unexpected Echo assertions or conditionals") }
      return (receive.condition, [first, receive, child, send].map(\.condition.id))
    }
    guard case .labeled(let label)? = process.statements.first, case .whileLoop(let loop) = label.statement
    else { throw ControlError("Expected labeled process loop") }
    if self == .parallel {
      guard names == ["u", "toVroot"], label.label.text == "a",
        case .labeled(let middle)? = loop.statements.last, middle.label.text == "b",
        case .ifStatement(let branch) = middle.statement,
        case .labeled(let inner)? = branch.thenStatements.last, inner.label.text == "c",
        case .whileLoop = inner.statement
      else { throw ControlError("Unexpected parallel reachability loop structure") }
      return (branch.condition, [branch.condition.id])
    }
    guard case .either(let choice)? = loop.statements.first, choice.clauses.count == 5,
      choice.clauses.allSatisfy(\.isBraced)
    else { throw ControlError("Expected five braced process alternatives") }
    if self == .token {
      guard names == ["active", "color", "counter"], locals.bindings[0].initializerOperator?.text == #"\in"#
      else { throw ControlError("Expected local membership initializer") }
      return (initial, visitor.localValues)
    }
    guard names == ["active", "parent", "activeSons"],
      case .guardStatement(let send)? = choice.clauses[0].statements.first,
      case .guardStatement(let finish)? = choice.clauses[1].statements.first,
      case .with(let binding)? = choice.clauses[2].statements.first,
      case .guardStatement(let receive)? = binding.statements.first,
      case .guardStatement(let ack)? = choice.clauses[3].statements.first,
      case .guardStatement(let detach)? = choice.clauses[4].statements.first
    else { throw ControlError("Expected the five message guards") }
    return (ack.condition, [send, finish, receive, ack, detach].map(\.condition.id))
  }

  private func pProcessTarget(_ algorithm: AlgorithmSyntax) throws -> (ExprSyntax, [SyntaxIdentifier]) {
    guard algorithm.dialect == .p, algorithm.statements == nil, let processes = algorithm.processes,
      processes.allSatisfy({ $0.dialect == .p && $0.beginKeyword?.text == "begin" && $0.endProcessKeyword?.text == "process" })
    else { throw ControlError("Expected P-style process bodies in \(name)") }
    var conditions: [IfStmtSyntax] = []
    var guards: [ExprSyntax] = []
    var groups: [MultipleAssignmentStmtSyntax] = []
    var pending = [Syntax(algorithm)]
    while let node = pending.popLast() {
      if let branch = IfStmtSyntax(node) { conditions.append(branch) }
      if let guardStmt = GuardStmtSyntax(node) { guards.append(guardStmt.condition) }
      if let group = MultipleAssignmentStmtSyntax(node) { groups.append(group) }
      pending.append(contentsOf: node.children(viewMode: .all).reversed())
    }
    switch self {
    case .slush:
      guard processes.map(\.name.text) == ["SlushQuery", "SlushLoop", "ClientRequest"],
        processes[1].localVariables != nil, processes[2].bindingOperator.text == "=",
        conditions.count == 3, conditions[1].elsifClauses.count == 1,
        conditions[1].elsifClauses[0].condition.trimmedDescription == "blueTally >= PickFlipThreshold"
      else { throw ControlError("Expected three Slush processes with an elsif threshold") }
      return (conditions[0].condition, conditions.map(\.condition.id))
    case .dining:
      guard processes.count == 1, processes[0].fairness == .weak, processes[0].name.text == "Philosopher",
        conditions.count == 3, conditions[0].elsifClauses.count == 1, groups.count == 1,
        groups[0].assignments.map({ $0.path?.trimmedDescription }) == ["forks[LeftFork(self)].clean", "forks[RightFork(self)].clean"],
        groups[0].assignments.allSatisfy({ $0.value.trimmedDescription == "FALSE" })
      else { throw ControlError("Expected both fork updates in a single simultaneous statement") }
      return (conditions[1].condition, conditions.map(\.condition.id))
    case .paxos:
      guard processes.count == 1, processes[0].name.text == "Replica",
        case .labeled(let head)? = processes[0].statements.first, case .whileLoop(let loop) = head.statement,
        case .either(let choice)? = loop.statements.first, choice.clauses.count == 7,
        let macros = algorithm.macros, macros.count == 10, macros[3].name.text == "BecomeLeader",
        macros.allSatisfy({ $0.dialect == .p }), groups.map(\.assignments.count) == [4, 3, 2, 4, 6, 3, 3],
        groups[3].assignments.last?.path?.trimmedDescription == "node[r].insts[s].voted.cmd",
        let first = guards.first, first.parent?.parent?.parent?.id == macros[3].id
      else { throw ControlError("Expected Replica's seven choices and the first guard inside BecomeLeader") }
      return (first, guards.map(\.id))
    default: throw ControlError("Unexpected process fixture")
    }
  }

  private func pStyleTarget(_ algorithm: AlgorithmSyntax) throws -> (ExprSyntax, [SyntaxIdentifier]) {
    guard algorithm.dialect == .p, let loop = algorithm.loop,
      let label = algorithm.statements?.first?.as(LabeledStmtSyntax.self)
    else { throw ControlError("Expected a labeled P-style while") }
    if self == .queens {
      guard label.label.text == "nxtQ", case .with(let group)? = loop.statements.first,
        group.bindings.map(\.name.text) == ["queens", "nxtQ", "cols", "exts"],
        group.bindings.compactMap(\.initializerOperator?.text) == [#"\in"#, "=", "=", "="],
        case .ifStatement(let branch)? = group.statements.first,
        branch.thenStatements.count == 2, branch.elseStatements?.count == 1
      else { throw ControlError("Expected the four Queens bindings and both branches") }
      return (group.domain, group.bindings.compactMap(\.initialValue?.id))
    }
    guard label.label.text == "L3", algorithm.definitionBlock?.definitions.map(\.nameToken?.text) == ["Corpus", "nil"],
      loop.statements.count == 4, case .labeled(let head) = loop.statements[1], head.label.text == "L6",
      case .whileLoop(let inner) = head.statement,
      case .labeled(let first)? = inner.statements.first, first.label.text == "L7",
      case .ifStatement(let target) = first.statement,
      case .labeled(let outer) = loop.statements[2], outer.label.text == "L10",
      case .ifStatement(let alternative) = outer.statement,
      case .labeled(let next)? = alternative.thenStatements.first, next.label.text == "L11",
      case .ifStatement(let repeated) = next.statement, repeated.condition.trimmedDescription == anchor.expression
    else { throw ControlError("Expected the two distinct comparison occurrences in LeastCircularSubstring") }
    return (target.condition, [target.condition.id, alternative.condition.id, repeated.condition.id])
  }

  private func bodyTarget(_ algorithm: AlgorithmSyntax) throws -> (ExprSyntax, [SyntaxIdentifier]) {
    var pending = [Syntax(algorithm)]
    var branches: [IfStmtSyntax] = []
    while let node = pending.popLast() {
      if let branch = IfStmtSyntax(node) { branches.append(branch) }
      pending.append(contentsOf: node.children(viewMode: .all).reversed())
    }
    let chosen: IfStmtSyntax
    if self == .modelChecker {
      guard let statements = algorithm.statements, algorithm.loop == nil, algorithm.processes == nil,
        statements.compactMap({ $0.as(LabeledStmtSyntax.self)?.label.text }) == ["init", "initPost", "scsr", "trc"],
        case .labeled(let first)? = statements.first, case .whileLoop(let search) = first.statement,
        case .ifStatement(let violation)? = search.statements.last,
        case .gotoStatement(let jump)? = violation.thenStatements.last, jump.target.text == "trc"
      else { throw ControlError("Expected multiple labeled loops and trace jump") }
      chosen = violation
    } else if self == .transaction {
      guard algorithm.processes?.map(\.name.text) == ["RManager", "TManager", "BTManager"],
        branches.count == 3, branches[1].parent?.as(LabeledStmtSyntax.self)?.label.text == "F1",
        branches[2].parent?.as(LabeledStmtSyntax.self)?.label.text == "F2",
        branches[2].condition.trimmedDescription == "TMMAYFAIL",
        case .assignment(let hide)? = branches[1].thenStatements.first, hide.target.text == "tmState"
      else { throw ControlError("Expected separately labeled bare conditional arms") }
      chosen = branches[1]
    } else {
      guard algorithm.processes?.map(\.name.text) == ["correctNode", "byzantineNode"],
        let branch = branches.first(where: { $0.thenStatements.first?.as(WithStmtSyntax.self)?.name.text == "votesForLeader" }),
        case .with(let votes)? = branch.thenStatements.first,
        case .ifStatement(let quorum)? = votes.statements.first,
        case .assignment(let update)? = quorum.thenStatements.first, update.target.text == "log"
      else { throw ControlError("Expected the nested bare if, with and if bodies") }
      chosen = branch
    }
    return (chosen.condition, branches.map(\.condition.id))
  }

  private func transferTarget(_ algorithm: AlgorithmSyntax) throws -> (ExprSyntax, [SyntaxIdentifier]) {
    guard let processes = algorithm.processes, processes.count == 1, let process = processes.first,
      let locals = process.localVariables, case .labeled(let start)? = process.statements.first,
      case .whileLoop(let loop) = start.statement, loop.condition.trimmedDescription == "TRUE"
    else { throw ControlError("Expected a labeled outer process loop") }
    if self == .mutex {
      guard start.label.text == "Li0", start.modifier == nil, locals.bindings.count == 1,
        locals.name.text == "temp", locals.initialValue == nil, locals.bindings[0].initializerOperator == nil,
        locals.semicolon != nil
      else { throw ControlError("Expected uninitialized local temp in Mutex") }
    } else {
      guard start.label.text == "ncs", start.modifier?.text == "-", process.fairness == .weak,
        locals.bindings.first?.name.text == "unchecked"
      else { throw ControlError("Expected weak process fairness with an excluded noncritical section") }
    }
    var pending = [Syntax(loop)]
    var jumps: [GotoStmtSyntax] = []
    var expressions: [ExprSyntax] = []
    while let current = pending.popLast() {
      if let jump = GotoStmtSyntax(current) { jumps.append(jump) }
      if self == .boulanger, let guardStmt = GuardStmtSyntax(current) {
        expressions.append(guardStmt.condition)
      } else if self != .boulanger, let branch = IfStmtSyntax(current) {
        expressions.append(branch.condition)
      }
      pending.append(contentsOf: current.children(viewMode: .all).reversed())
    }
    let labels: [String]
    switch self {
    case .mutex: labels = ["Li1", "Li1"]
    case .bakery: labels = ["e1", "e3", "e4", "exit"]
    default: labels = ["e1", "e3", "e4", "cs", "w1", "w2", "exit"]
    }
    guard jumps.map(\.target.text) == labels, Set(jumps.map(\.targetToken.id)).count == labels.count,
      jumps.allSatisfy({ algorithm.root.node(at: $0.targetToken.id) == Syntax($0.targetToken) }),
      let selected = expressions.first
    else { throw ControlError("Unexpected control transfers in \(name)") }
    return (selected, expressions.map(\.id))
  }

  // Some examples contain nested comments, others place additional comments
  // between the algorithm and translation. Match the physical delimiter directly.
  private func commentCloser(in data: Data, after start: Int) -> Range<Int>? {
    var depth = 1
    var i = start
    while i + 1 < data.count {
      switch (data[i], data[i + 1]) {
      case (40, 42):
        depth += 1
        i += 2
      case (42, 41):
        depth -= 1
        if depth == 0 { return i..<(i + 2) }
        i += 2
      default:
        i += 1
      }
    }
    return nil
  }

  func parse(_ data: Data, edited: Bool) throws -> (PlusCalSyntax.SourceFileSyntax, ExprSyntax, Range<Int>) {
    let spelling = edited ? "(\(anchor.expression))" : anchor.expression
    let directive = isFair ? "--fair algorithm" : "--algorithm"
    guard let marker = data.range(of: Data("\(directive) \(name)".utf8)),
      let opener = data.range(of: Data("(*".utf8), options: .backwards, in: 0..<marker.lowerBound),
      let closer = commentCloser(in: data, after: marker.upperBound),
      let site = data.range(of: Data((anchor.prefix + spelling).utf8), in: marker.upperBound..<closer.lowerBound)
    else { throw ControlError("Missing physical anchors in \(rawValue)") }
    let region = opener.lowerBound..<closer.upperBound
    let range = (site.lowerBound + anchor.prefix.utf8.count)..<site.upperBound
    let bytes = Array(data)
    let strict = Parser.parse(source: bytes)
    let file: PlusCalSyntax.SourceFileSyntax
    if let epilogue {
      let closingLine = self == .mutex ? "\n }\n" : (self == .transaction ? "\n}\n" : "\n}\n\n")
      guard strict.diagnostics.first?.code == "plusCal.trailingAlgorithmSource",
        let boundary = data.range(of: Data((closingLine + epilogue).utf8), in: site.upperBound..<closer.lowerBound)
      else { throw ControlError("Missing independent \(name) prose boundary") }
      file = Parser.parseDocument(source: bytes, algorithmEnd: AbsolutePosition(utf8Offset: boundary.lowerBound + (self == .mutex ? 3 : 2)))
    } else {
      file = strict
    }
    let algorithm = try file.requireSingleCompleteAlgorithm()
    guard file.syntaxTextBytes == bytes, algorithm.name.text == name, file.algorithmRange == region,
      algorithm.marker.text == directive, algorithm.isFair == isFair,
      bytes[region].elementsEqual(algorithm.syntaxTextBytes), file.translationRange != nil
    else { throw ControlError("Physical comment, translation or file bytes differ for \(name)") }
    var offset = region.lowerBound
    for token in algorithm.tokens() {
      guard token.position.utf8Offset == offset,
        bytes[offset..<token.endPosition.utf8Offset].elementsEqual(token.leadingTrivia + token.spelling)
      else { throw ControlError("Incorrect token position or trivia at \(offset)") }
      offset = token.endPosition.utf8Offset
    }
    guard offset == region.upperBound else { throw ControlError("Incomplete token coverage") }

    let visitor = StatementVisitor()
    visitor.walk(algorithm)
    let target: ExprSyntax
    let expectedIDs: [SyntaxIdentifier]
    if pProcesses {
      (target, expectedIDs) = try pProcessTarget(algorithm)
    } else if isPStyle {
      (target, expectedIDs) = try pStyleTarget(algorithm)
    } else if checksBodies {
      (target, expectedIDs) = try bodyTarget(algorithm)
    } else if checksTransfer {
      (target, expectedIDs) = try transferTarget(algorithm)
    } else if self == .ring {
      guard let process = algorithm.processes?.first, process.fairness == .weak,
        process.localVariables?.bindings.map(\.name.text) == ["initiator", "state"],
        case .labeled(let head)? = process.statements.first, head.label.text == "n0",
        case .ifStatement(let start) = head.statement,
        case .assignment(let send)? = start.thenStatements.first,
        send.target.text == "msgs", singleIndex(of: send)?.trimmedDescription == "succ(self)",
        let union = edited ? send.value.operands.first : send.value,
        let previous = union.operands.first?.as(PreviousValueExprSyntax.self),
        visitor.previousValues.count == 4, visitor.previousValues.first == previous.id,
        Set(visitor.previousValues).count == 4
      else { throw ControlError("Expected indexed write followed by three EXCEPT updates") }
      target = send.value
      expectedIDs = [previous.id]
    } else if verifiesProcessLocals {
      (target, expectedIDs) = try processTarget(algorithm, visitor: visitor)
    } else if editsDomain {
      (target, expectedIDs) = try choiceDomains(algorithm)
    } else if editsCondition {
      let selected = try conditions(algorithm)
      guard let first = selected.first else { throw ControlError("Missing condition") }
      target = first
      expectedIDs = selected.map(\.id)
    } else if self == .lock || self == .peterson {
      (target, expectedIDs) = try processLoop(algorithm)
    } else if self == .simple || self == .simpleRegular {
      let writes = try processWrites(algorithm)
      target = writes[0].value
      expectedIDs = writes.map(\.value.id)
    } else if self == .consensus {
      guard let loop = algorithm.loop, let macros = algorithm.macros, macros.count == 1, macros[0].name.text == "Choose",
        macros[0].parameters.isEmpty, macros[0].statements.count == 2,
        case .guardStatement(let condition) = macros[0].statements[0], condition.keyword.text == "when",
        case .with(let binding) = macros[0].statements[1], binding.name.text == "v",
        binding.bindingOperator.text == #"\in"#, binding.domain.trimmedDescription == "Value",
        binding.statements.count == 1, case .assignment(let write) = binding.statements[0],
        write.target.text == "chosen", write.value.trimmedDescription == "{v}",
        loop.statements.count == 1, case .macroCall(let call) = loop.statements[0],
        call.name.text == "Choose", call.arguments.isEmpty, call.nameToken.id != macros[0].nameToken.id
      else { throw ControlError("Expected Choose declaration, guard, binding, assignment and call") }
      target = condition.condition
      expectedIDs = [target.id, write.value.id]
    } else {
      guard let loop = algorithm.loop else { throw ControlError("Missing loop") }
      let assignments = loop.statements.compactMap { $0.as(AssignmentStmtSyntax.self) }
      let targets = self == .sum ? ["sum", "n"] : (self == .highest ? ["h", "i"] : ["x"])
      guard assignments.map(\.target.text) == targets,
        let last = assignments.last
      else { throw ControlError("Unexpected assignment list for \(name)") }
      target = last.value
      expectedIDs = assignments.map(\.value.id)
    }
    let visited: [SyntaxIdentifier]
    if pProcesses { visited = self == .paxos ? visitor.guards : visitor.conditions }
    else if isPStyle { visited = self == .queens ? visitor.sequentialDomains : visitor.conditions }
    else if checksTransfer { visited = self == .boulanger ? visitor.guards : visitor.conditions }
    else if self == .ring { visited = Array(visitor.previousValues.prefix(1)) }
    else if editsLocal { visited = visitor.localValues }
    else if self == .ack { visited = visitor.guards }
    else if editsDomain { visited = visitor.processDomains }
    else if editsCondition || self == .echo || self == .parallel || checksBodies { visited = visitor.conditions }
    else { visited = visitor.ids }
    guard visited == expectedIDs, Set(expectedIDs).count == expectedIDs.count,
      algorithm.root.node(at: target.id) == Syntax(target), target.trimmedDescription == spelling,
      target.trimmedRange.lowerBound.utf8Offset == range.lowerBound,
      target.trimmedRange.upperBound.utf8Offset == range.upperBound,
      target.expressionKind == (edited ? .parentheses : originalKind),
      !edited || target.operands.first?.expressionKind == originalKind,
      !edited || target.operands.first?.trimmedDescription == anchor.expression
    else { throw ControlError("Unexpected traversal, range or expression for \(name)") }
    return (file, target, range)
  }

  func edit(_ file: PlusCalSyntax.SourceFileSyntax, at target: ExprSyntax) throws -> PlusCalSyntax.SourceFileSyntax {
    let id = target.id
    let replacement = ExprSyntax.parentheses(target.trimmed)
    if checksTransfer {
      if self == .boulanger { return try file.replacingGuardCondition(id, with: replacement) }
      return try file.replacingIfCondition(id, with: replacement)
    }
    if self == .paxos { return try file.replacingGuardCondition(id, with: replacement) }
    if self == .least || self == .slush || self == .dining { return try file.replacingIfCondition(id, with: replacement) }
    if editsDomain || self == .queens { return try file.replacingWithDomain(id, with: replacement) }
    if editsLocal { return try file.replacingVariableInitializer(id, with: replacement) }
    if editsCondition || self == .echo || self == .parallel || checksBodies { return try file.replacingIfCondition(id, with: replacement) }
    if self == .consensus || self == .lock || self == .peterson || self == .ack {
      return try file.replacingGuardCondition(id, with: replacement)
    }
    return try file.replacingAssignmentValue(id, with: replacement)
  }
}

@main struct PlusCalSequenceControl {
  static func main() {
    do {
      try run()
    } catch {
      FileHandle.standardError.write(Data("PlusCal sequence check failed: \(error)\n".utf8))
      exit(EXIT_FAILURE)
    }
  }

  private static func run() throws {
    guard CommandLine.arguments.count == 3 else {
      throw ControlError("usage: PlusCalSequenceControl source.tla edited/source.tla")
    }
    let input = URL(fileURLWithPath: CommandLine.arguments[1])
    let output = URL(fileURLWithPath: CommandLine.arguments[2])
    guard let fixture = Fixture(rawValue: input.lastPathComponent) else { throw ControlError("Unknown fixture") }
    let data = try Data(contentsOf: input)
    let (file, target, range) = try fixture.parse(data, edited: false)
    let edited = try fixture.edit(file, at: target)
    var expected = data
    expected.replaceSubrange(range, with: "(\(fixture.anchor.expression))".utf8)
    guard edited.syntaxTextBytes.elementsEqual(expected), edited.translationStatus == .stale,
      let before = file.translationRange, let after = edited.translationRange,
      data[before].elementsEqual(edited.syntaxTextBytes[after])
    else { throw ControlError("Edit changed unrelated bytes or failed to retain the stale translation") }
    do {
      _ = try fixture.edit(edited, at: target)
      throw ControlError("Previous occurrence ID remained valid after edit")
    } catch SyntaxError.staleOccurrence {}
    let bytes = Data(edited.syntaxTextBytes)
    _ = try fixture.parse(bytes, edited: true)
    try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
    try bytes.write(to: output, options: .withoutOverwriting)
    print("Verified \(fixture.name) physical range, traversal, edit, stale ID, reparse and retained translation")
  }
}
