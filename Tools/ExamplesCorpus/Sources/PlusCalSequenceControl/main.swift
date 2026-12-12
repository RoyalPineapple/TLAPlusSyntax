import Foundation
import PlusCalParser
import PlusCalSyntax
import TLAPlusSyntax

private struct ControlError: Error, CustomStringConvertible {
  let description: String
  init(_ description: String) { self.description = description }
}

private final class StatementVisitor: SyntaxVisitor {
  var ids: [SyntaxIdentifier] = []
  var processDomains: [SyntaxIdentifier] = []
  var conditions: [SyntaxIdentifier] = []

  override func visit(_ node: ExprSyntax) -> SyntaxVisitorContinueKind {
    if node.parent?.kind == .plusCalAssignmentStmt || node.parent?.kind == .plusCalGuardStmt {
      ids.append(node.id)
    }
    if node.parent?.kind == .plusCalVariableBinding,
      node.parent?.parent?.parent?.kind == .plusCalWithStmt {
      var ancestor = node.parent
      while let current = ancestor {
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

  var epilogue: String? {
    switch self {
    case .consensus: "The PlusCal translator"
    case .bpcon: "Below is the TLA+ translation, as produced by the translator."
    case .pcon: "The translator produces the following TLA+ specification"
    case .voting: "The following is the TLA+ specification produced by the translation."
    default: nil
    }
  }

  var editsDomain: Bool { self == .bpcon || self == .pcon || self == .voting }
  var editsCondition: Bool { self == .reachable || self == .barriers || self == .quicksort || self == .binarySearch }
  var isFair: Bool { self == .sum || self == .reachable || self == .quicksort || self == .binarySearch }

  var name: String {
    switch self {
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
    guard writes.map(\.target.text) == (self == .simple ? ["x", "y"] : ["x", "x", "y"]),
      writes.allSatisfy({ $0.index?.trimmedDescription == "self" }),
      Set(writes.compactMap { $0.index?.id }).count == writes.count,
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
      case .assignment(let start) = labels[0].statement, start.index?.trimmedDescription == "self",
      case .assignment(let turn) = labels[1].statement, turn.target.text == "turn",
      case .guardStatement(let wait) = labels[2].statement, wait.keyword.text == "await",
      case .skip(let second) = labels[3].statement, first.id != second.id,
      case .assignment(let end) = labels[4].statement, end.index?.trimmedDescription == "self"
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
        group.bindings.last?.initialValue.trimmedDescription == "seq[mid]",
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
        group.bindings.map(\.initializerOperator.text) == [#"\in"#, "=", "=", #"\in"#],
        group.bindings.map(\.trailingSeparator?.text) == [",", ",", ",", nil],
        group.bindings.last?.initialValue.trimmedDescription == "Partitions(I, p, seq)",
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
      guard strict.diagnostics.first?.code == "plusCal.trailingAlgorithmSource",
        let boundary = data.range(of: Data("\n}\n\n\(epilogue)".utf8), in: site.upperBound..<closer.lowerBound)
      else { throw ControlError("Missing independent \(name) prose boundary") }
      file = Parser.parseDocument(source: bytes, algorithmEnd: AbsolutePosition(utf8Offset: boundary.lowerBound + 2))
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

    let target: ExprSyntax
    let expectedIDs: [SyntaxIdentifier]
    if editsDomain {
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
      let assignments = loop.assignments
      let targets = self == .sum ? ["sum", "n"] : (self == .highest ? ["h", "i"] : ["x"])
      guard assignments.map(\.target.text) == targets,
        let last = assignments.last
      else { throw ControlError("Unexpected assignment list for \(name)") }
      target = last.value
      expectedIDs = assignments.map(\.value.id)
    }
    let visitor = StatementVisitor()
    visitor.walk(algorithm)
    let visited = editsDomain ? visitor.processDomains : (editsCondition ? visitor.conditions : visitor.ids)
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
    if editsDomain { return try file.replacingWithDomain(id, with: replacement) }
    if editsCondition { return try file.replacingIfCondition(id, with: replacement) }
    if self == .consensus || self == .lock || self == .peterson {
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
