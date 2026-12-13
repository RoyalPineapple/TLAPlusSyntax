import Dispatch
import Foundation
import TLAPlusParser
import TLAPlusSyntax

private struct Counts: Equatable {
  var declarations = 0
  var expressions = 0
  var tokens = 0
}

private final class CountingVisitor: SyntaxVisitor {
  var counts = Counts()

  override func visit(_ node: ExprSyntax) -> SyntaxVisitorContinueKind {
    counts.expressions += 1
    return .visitChildren
  }

  override func visit(_ node: TokenSyntax) -> SyntaxVisitorContinueKind {
    counts.tokens += 1
    return .visitChildren
  }

  func count(in module: ModuleSyntax) -> Counts {
    counts = Counts(declarations: module.declarations.count)
    walk(module)
    return counts
  }
}

private struct Input {
  let workload: String
  let depth: Int?
  let bytes: [UInt8]
  let expectedCounts: Counts?

  static func nested(depth: Int) -> Self {
    let opening = String(repeating: "(", count: depth)
    let closing = String(repeating: ")", count: depth)
    let source = "---- MODULE Deep ----\n\\* Keep the opening comment\nValue == \(opening)0\(closing)\n====\n"
    return Self(workload: "nestedModule", depth: depth, bytes: Array(source.utf8),
      expectedCounts: Counts(declarations: 1, expressions: depth + 1, tokens: 2 * depth + 9))
  }

  static func wide(definitions: Int) -> Self {
    let body = (0..<definitions).map { "Value\($0) == 0" }.joined(separator: "\r\n")
    let source = "---- MODULE Wide ----\r\nEXTENDS Naturals, Sequences\r\n\(body)\r\n===="
    return Self(workload: "wideModule", depth: nil, bytes: Array(source.utf8),
      expectedCounts: Counts(declarations: definitions + 1, expressions: definitions, tokens: 3 * definitions + 10))
  }

  static func file(_ path: String) throws -> Self {
    let bytes = try Data(contentsOf: URL(fileURLWithPath: path))
    return Self(workload: "file", depth: nil, bytes: Array(bytes), expectedCounts: nil)
  }
}

struct BenchmarkError: Error, CustomStringConvertible {
  let description: String
}

@inline(never)
func measure<Value>(_ operation: () throws -> Value) rethrows -> (Value, UInt64) {
  let start = DispatchTime.now().uptimeNanoseconds
  let value = try operation()
  return (value, DispatchTime.now().uptimeNanoseconds - start)
}

@main
struct ModuleBenchmarks {
  static func main() {
    do {
      let arguments = Array(CommandLine.arguments.dropFirst())
      if arguments.first == "--module-visitor" {
        guard arguments.count <= 3,
          let samples = Int(arguments.dropFirst().first ?? "3"), samples > 0
        else { throw BenchmarkError(description: "Usage: ModuleBenchmarks --module-visitor [samples] [module-path]") }
        try runModuleVisitor(samples: samples, file: arguments.dropFirst(2).first)
        return
      }
      if arguments.first == "--positioned-declarations" {
        guard arguments.count <= 2, let samples = Int(arguments.dropFirst().first ?? "3"), samples > 0 else {
          throw BenchmarkError(description: "Usage: ModuleBenchmarks --positioned-declarations [positive-sample-count]")
        }
        try runPositionedDeclarations(samples: samples)
        return
      }
      guard arguments.count <= 2, let samples = Int(arguments.first ?? "3"), samples > 0 else {
        throw BenchmarkError(description: "Usage: ModuleBenchmarks [positive-sample-count] [module-path]")
      }
      let inputs = if arguments.count == 2 {
        [try Input.file(arguments[1])]
      } else {
        [Input.nested(depth: 120), Input.wide(definitions: 1_000), Input.wide(definitions: 10_000)]
      }
      print("workload,depth,declarations,sample,parse_ns,traversal_ns,assembly_ns,edit_ns,printing_ns,expressions,tokens,input_bytes,output_bytes")
      for input in inputs {
        for sample in 0...samples {
          try run(input, sample: sample)
        }
      }
    } catch {
      FileHandle.standardError.write(Data("ModuleBenchmarks: \(error)\n".utf8))
      exit(EXIT_FAILURE)
    }
  }

  private static func run(_ input: Input, sample: Int) throws {
    let (source, parse) = measure { Parser.parse(source: input.bytes) }
    let original = try source.requireSingleCompleteModule()
    guard source.syntaxTextBytes == input.bytes else { throw failure(input, "parser changed source bytes") }

    let visitor = CountingVisitor(viewMode: .sourceAccurate)
    let (counts, traversal) = measure { visitor.count(in: original) }
    if let expected = input.expectedCounts, counts != expected { throw failure(input, "unexpected node counts: \(counts)") }

    let (assembled, assembly) = try measure {
      let declarations = try DeclListSyntax(reusing: original.declarations.positionedElements)
      return try ModuleSyntax(openingDashes: original.openingDashes, moduleKeyword: original.moduleKeyword,
        nameToken: original.nameToken, closingDashes: original.closingDashes, declarations: declarations,
        terminator: original.terminator, endOfFileToken: original.endOfFileToken)
    }
    guard assembled.declarations.count == counts.declarations, assembled.syntaxTextBytes == input.bytes else {
      throw failure(input, "typed assembly changed original bytes or declaration count")
    }

    let members = assembled.declarations.positionedElements
    let middle = members.count / 2
    let anchor = members.indices.contains(middle) ? members[middle] : nil
    let target = anchor.flatMap { member in
      // An operator definition on a new line leaves EXTENDS and existing leading trivia alone.
      let trivia = input.bytes[member.position.utf8Offset..<member.positionAfterSkippingLeadingTrivia.utf8Offset]
      return member.kind == .operatorDeclaration && (trivia.contains(10) || trivia.contains(13)) ? member : nil
    }
    let insertionIndex = target == nil ? members.count : middle
    let insertionOffset = (target?.position ?? assembled.terminator.position).utf8Offset
    let declaration = try OperatorDeclSyntax("BenchmarkInserted", body: .parentheses(.integer(9)))
    let (edited, edit) = try measure {
      if let target {
        return try assembled.inserting(.definition(declaration), before: target.id, leadingTrivia: .newline)
      }
      return try assembled.inserting(.definition(declaration), at: insertionIndex, leadingTrivia: .newline)
    }
    let (printed, printing) = measure { edited.syntaxTextBytes }
    var expectedBytes = input.bytes
    expectedBytes.insert(contentsOf: "\nBenchmarkInserted == (9)".utf8, at: insertionOffset)
    guard printed == expectedBytes, assembled.syntaxTextBytes == input.bytes else {
      throw failure(input, "edit changed more than the expected byte range")
    }
    if let target, edited.node(at: target.id) != nil { throw failure(input, "edit accepted the prior occurrence ID") }

    let reparsed = try Parser.parse(source: printed).requireSingleCompleteModule()
    let revisedCounts = visitor.count(in: reparsed)
    let expectedCounts = Counts(declarations: counts.declarations + 1, expressions: counts.expressions + 2, tokens: counts.tokens + 5)
    let revisedMembers = reparsed.declarations.positionedElements
    guard revisedCounts == expectedCounts, revisedMembers.indices.contains(insertionIndex),
      revisedMembers[insertionIndex].trimmedDescription == "BenchmarkInserted == (9)",
      reparsed.syntaxTextBytes == printed
    else { throw failure(input, "edited module did not reparse with the expected structure and bytes") }

    if sample != 0 {
      let columns = [
        input.workload, input.depth.map { String($0) } ?? "", String(counts.declarations), String(sample),
        String(parse), String(traversal), String(assembly), String(edit), String(printing), String(counts.expressions),
        String(counts.tokens), String(input.bytes.count), String(printed.count),
      ]
      print(columns.joined(separator: ","))
    }
  }

  private static func failure(_ input: Input, _ description: String) -> BenchmarkError {
    BenchmarkError(description: "\(input.workload)/\(input.bytes.count) bytes: \(description)")
  }
}
