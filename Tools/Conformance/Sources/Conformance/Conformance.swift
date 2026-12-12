import Foundation
import TLAPlusParser
import TLAPlusSyntax

struct ConformanceError: Error, CustomStringConvertible {
  let description: String

  init(_ description: String) {
    self.description = description
  }
}

private struct ReferenceResult: Decodable {
  let projection: String
  let hasError: Bool
}

@main
struct Conformance {
  static func main() {
    do {
      try run(Array(CommandLine.arguments.dropFirst()))
    } catch {
      FileHandle.standardError.write(Data("Conformance: \(error)\n".utf8))
      exit(EXIT_FAILURE)
    }
  }

  private static func run(_ arguments: [String]) throws {
    guard (3...4).contains(arguments.count) else {
      throw ConformanceError(
        "Usage: Conformance corpus-directory original-Counter.tla edited-Counter.tla [TreeSitterConformance]"
      )
    }
    let paths = arguments.map { URL(fileURLWithPath: $0).standardizedFileURL }
    let reference = paths.count == 4 ? paths[3] : nil
    let inputs = try paths[1...2].map { try Data(contentsOf: $0) }
    let samples = try counterSamples(inputs) + localSamples() + [finiteSample()] + readCorpus(paths[0])
    var counts: [String: Int] = [:]
    var nativeFailures = 0
    var referenceFailures = 0
    if reference == nil { print("Tree-sitter unavailable — optional comparison executable was omitted") }
    for sample in samples {
      let native = try checkNative(sample)
      counts[native.status, default: 0] += 1
      if !native.passed { nativeFailures += 1 }
      print("\(sample.name): native \(native.status), \(sample.input.count) input bytes")
      for detail in native.details { print("  \(detail)") }
      if let reference {
        do {
          let result = try runReference(reference, sample.input)
          let status: String
          if sample.expectsSyntaxError {
            status = result.hasError ? "expected rejection" : "tool disagreement"
          } else if let expected = sample.expectedTree {
            status = !result.hasError && matches(actual: result.projection, expected: expected)
              ? "correct structure" : "tool disagreement"
          } else {
            status = "observed"
          }
          print("  Tree-sitter \(status)")
          if status == "tool disagreement" {
            print("  reference tree \(result.projection)")
            if let expected = sample.expectedTree { print("  expected tree \(expected)") }
          }
        } catch {
          referenceFailures += 1
          print("  Tree-sitter harness error — \(error)")
        }
      }
    }
    for status in counts.keys.sorted() { print("Native \(status): \(counts[status, default: 0])") }
    let modelFailures = checkGrammarModels()
    guard nativeFailures == 0, referenceFailures == 0, modelFailures == 0 else {
      throw ConformanceError(
        "\(nativeFailures) native corpus failures, \(referenceFailures) reference harness failures, "
          + "and \(modelFailures) grammar model failures"
      )
    }
  }
}

private func checkNative(_ sample: Sample) throws -> (status: String, passed: Bool, details: [String]) {
  let input = Array(sample.input)
  let file = Parser.parse(source: input)
  if let issue = sourceFidelityIssue(in: file, input: input) {
    return ("recovery mismatch", false, [issue])
  }
  let complete = (try? file.requireSingleCompleteModule()) != nil
  let diagnostics = file.diagnostics.map { "\($0.code) at bytes \($0.range)" }
  if sample.expectsSyntaxError {
    let passed = !complete && file.diagnostics.contains { sample.nativeDiagnostics.contains($0.code) }
    let expected = sample.nativeDiagnostics.joined(separator: " or ")
    return (
      passed ? "expected rejection" : "recovery mismatch", passed,
      passed ? diagnostics : ["Expected strict rejection with \(expected)"] + diagnostics
    )
  }
  guard complete, let expected = sample.expectedTree else {
    return ("wrong tree", false, diagnostics)
  }
  let projection = try project(Syntax(file))
  guard matches(actual: projection, expected: expected) else {
    return ("wrong tree", false, ["observed \(projection)", "expected \(expected)"])
  }
  return ("correct structure", true, [])
}

func sourceFidelityIssue(in file: SourceFileSyntax, input: [UInt8]) -> String? {
  let tokens = file.tokens(viewMode: .sourceAccurate)
  var cursor = 0
  for token in tokens {
    let expectedStart = cursor + token.leadingTrivia.count
    let expectedEnd = expectedStart + token.spelling.count
    guard token.position.utf8Offset == cursor,
      token.trimmedRange.lowerBound.utf8Offset == expectedStart,
      token.trimmedRange.upperBound.utf8Offset == expectedEnd
    else {
      return "Token range mismatch at byte \(cursor)"
    }
    cursor = expectedEnd
  }
  guard tokens.flatMap({ $0.leadingTrivia + $0.spelling }) == input,
    file.syntaxTextBytes == input, cursor == input.count,
    tokens.last?.tokenKind == .endOfFile, tokens.filter({ $0.tokenKind == .endOfFile }).count == 1
  else {
    return "Token and printer bytes must both equal the input"
  }
  return nil
}

private func runReference(_ executable: URL, _ input: Data) throws -> ReferenceResult {
  let process = Process()
  process.executableURL = executable
  let stdin = Pipe()
  let stdout = Pipe()
  process.standardInput = stdin
  process.standardOutput = stdout
  try process.run()
  try stdin.fileHandleForWriting.write(contentsOf: input)
  try stdin.fileHandleForWriting.close()
  let data = stdout.fileHandleForReading.readDataToEndOfFile()
  process.waitUntilExit()
  guard process.terminationStatus == 0 else {
    throw ConformanceError("Reference executable exited \(process.terminationStatus)")
  }
  return try JSONDecoder().decode(ReferenceResult.self, from: data)
}

private func counterSamples(_ inputs: [Data]) throws -> [Sample] {
  let source = #"""
    ---- MODULE Counter ----
    EXTENDS Naturals
    VARIABLES count

    Init == count = 0
    Next == (count < 3) /\ (count' = count + 1)
    TypeOK == count \in 0..3
    ====

    """#
  let edited = source.replacingOccurrences(of: "count < 3", with: "count < 4")
  guard inputs == [Data(source.utf8), Data(edited.utf8)] else {
    throw ConformanceError("Counter inputs differ from the documented baseline or its guard-only edit")
  }
  let count = "(identifier_ref)"
  let integer = "(nat_number)"
  let prime = "(bound_postfix_op lhs: (identifier_ref) symbol: (prime))"
  let expected = moduleTree([
    "(extends (identifier_ref))",
    "(variable_declaration (identifier))",
    definition(infix("eq", count, integer)),
    definition(infix("land",
      tree("parentheses", [infix("lt", count, integer)]),
      tree("parentheses", [infix("eq", prime, infix("plus", count, integer))]))),
    definition(infix("in", count, infix("dots_2", integer, integer))),
  ])
  return zip(["Counter · original", "Counter · guard edit"], inputs).map { name, input in
    Sample(
      name: name, input: input, expectedTree: expected, expectsSyntaxError: false,
      nativeDiagnostics: []
    )
  }
}

private func localSamples() -> [Sample] {
  let name = "(identifier_ref)"
  let integer = "(nat_number)"
  let prime = "(bound_postfix_op lhs: (identifier_ref) symbol: (prime))"
  let previous = "(prev_func_val)"
  let namedComponent = tree("subexpr_component", [name])
  let indexedComponent = "(subexpr_tree_nav (child_id))"
  let field = "(except_update_record_field (identifier_ref))"
  let nestedUpdate = tree("except", [
    "expr_to_update: " + name,
    exceptUpdate([tree("except_update_fn_appl", [integer])], value: infix("plus", previous, integer)),
  ])
  let compoundUpdate = tree("except", [
    "expr_to_update: " + name,
    exceptUpdate([field], value: nestedUpdate),
    exceptUpdate([tree("except_update_fn_appl", [infix("plus", name, integer)]), field], value: previous),
  ])
  let expressions: [(label: String, body: String, tree: String)] = [
    ("Natural with leading zeros", "0003", integer),
    ("Infix precedence", "a + b * c", infix("plus", name, infix("mul", name, name))),
    ("Explicit left grouping", "(a + b) * c",
      infix("mul", tree("parentheses", [infix("plus", name, name)]), name)),
    ("Explicit right grouping", "a - (b - c)",
      infix("minus", name, tree("parentheses", [infix("minus", name, name)]))),
    ("Explicit subtraction on the left", "(a - b) - c",
      infix("minus", tree("parentheses", [infix("minus", name, name)]), name)),
    ("Postfix on a group", "(a + 1)'",
      tree("bound_postfix_op", ["lhs: " + tree("parentheses", [infix("plus", name, integer)]), "symbol: (prime)"])),
    ("Prefix negation", "-a", "(bound_prefix_op symbol: (negative) rhs: (identifier_ref))"),
    ("Prime on an application", "f[x]'",
      "(bound_postfix_op lhs: (function_evaluation (identifier_ref) (identifier_ref)) symbol: (prime))"),
    ("Prime in an application argument", "f[x']", tree("function_evaluation", [name, prime])),
    ("LET-scoped definition", "LET X == x IN X",
      tree("let_in", ["definitions: " + definition(name), "expression: " + name])),
    ("Qualified operator application", "A!B(x)", tree("prefixed_op", [
      "prefix: (subexpr_prefix (subexpr_component (identifier_ref)))",
      "op: (bound_op name: (identifier_ref) parameter: (identifier_ref))",
    ])),
    ("Parameterized qualified operator application", "Root!P(x, f[2])!At(3)", tree("prefixed_op", [
      "prefix: " + tree("subexpr_prefix", [
        tree("subexpr_component", [name]),
        tree("subexpr_component", [tree("bound_op", [
          "name: " + name, "parameter: " + name, "parameter: " + tree("function_evaluation", [name, integer]),
        ])]),
      ]),
      "op: " + tree("bound_op", ["name: " + name, "parameter: " + integer]),
    ])),
    ("Numeric subexpression selector", "Inv!02", tree("subexpression", [
      tree("subexpr_prefix", [namedComponent]), indexedComponent,
    ])),
    ("Subexpression selector arguments", "Inv!2!1!(q, f[3])", tree("subexpression", [
      tree("subexpr_prefix", [namedComponent, indexedComponent, indexedComponent]),
      tree("subexpr_tree_nav", [tree("operator_args", [name, tree("function_evaluation", [name, integer])])]),
    ])),
    ("Named subexpression after numeric selector", "Inv!2!Label", tree("prefixed_op", [
      "prefix: " + tree("subexpr_prefix", [namedComponent, indexedComponent]), "op: " + name,
    ])),
    ("Nested EXCEPT and mixed update path", "[r EXCEPT !.a = [s EXCEPT ![2] = @ + 1], ![i + 1].x = @]",
      compoundUpdate),
  ]
  let matchingCases = expressions.map {
    Sample(
      name: $0.label, input: expressionSource($0.body), expectedTree: moduleTree([definition($0.tree)]),
      expectsSyntaxError: false, nativeDiagnostics: []
    )
  }
  let malformedCases = [
    Sample(name: "Non-associative equality chain", input: expressionSource("a = b = c"), expectedTree: nil,
      expectsSyntaxError: true, nativeDiagnostics: ["precedenceConflict"]),
    Sample(name: "Missing definition body", input: expressionSource(""), expectedTree: nil,
      expectsSyntaxError: true, nativeDiagnostics: ["missingExpression"]),
    Sample(name: "Extra trailing token", input: expressionSource("1") + Data("Extra\n".utf8), expectedTree: nil,
      expectsSyntaxError: true, nativeDiagnostics: ["unexpectedAfterModule"]),
    Sample(name: "Unterminated comment", input: expressionSource("1") + Data("(* λ (* inner *)\n".utf8),
      expectedTree: nil, expectsSyntaxError: true, nativeDiagnostics: ["lexer.unterminatedBlockComment"]),
  ]
  return matchingCases + malformedCases
}

private func finiteSample() -> Sample {
  let input = #"""
    ---- MODULE Finite ----
    EXTENDS Naturals
    CONSTANTS left, right
    ASSUME left = left
    ASSUMPTION FiniteSet == {left, {3, {}}, right} = {left, {3, {}}, right}
    AXIOM EmptyMember == {} \in {{}}
    ====

    """#
  let identifier = "(identifier_ref)"
  let empty = tree("finite_set_literal")
  let nested = tree("finite_set_literal", ["(nat_number)", empty])
  let set = tree("finite_set_literal", [identifier, nested, identifier])
  let expected = moduleTree([
    "(extends (identifier_ref))",
    "(constant_declaration (identifier) (identifier))",
    tree("assumption", [infix("eq", identifier, identifier)]),
    tree("assumption", ["name: (identifier)", "(def_eq)", infix("eq", set, set)]),
    tree("assumption", [
      "name: (identifier)", "(def_eq)", infix("in", empty, tree("finite_set_literal", [empty])),
    ]),
  ])
  return Sample(
    name: "Finite · constants, assumptions and nested sets", input: Data(input.utf8), expectedTree: expected,
    expectsSyntaxError: false, nativeDiagnostics: []
  )
}

private func expressionSource(_ expression: String) -> Data {
  Data("---- MODULE Test ----\nOp == \(expression)\n====\n".utf8)
}

private func moduleTree(_ declarations: [String]) -> String {
  tree("source_file", [
    tree("module", ["(header_line)", "name: (identifier)", "(header_line)"] + declarations + ["(double_line)"])
  ])
}

private func definition(_ expression: String) -> String {
  tree("operator_definition", ["name: (identifier)", "(def_eq)", "definition: " + expression])
}

private func infix(_ symbol: String, _ left: String, _ right: String) -> String {
  tree("bound_infix_op", ["lhs: " + left, "symbol: (\(symbol))", "rhs: " + right])
}

private func exceptUpdate(_ components: [String], value: String) -> String {
  tree("except_update", [
    "update_specifier: " + tree("except_update_specifier", components),
    "new_val: " + value,
  ])
}
