import Dispatch
import Foundation
import TLAPlusSyntax

private enum Workload: String, CaseIterable {
  case nestedGroups
  case wideDeclarations

  func makeModule(size: Int) throws -> ModuleSyntax {
    let name = try IdentifierSyntax(validating: "Benchmark")
    let declarations: [DeclSyntax]
    switch self {
    case .nestedGroups:
      var body = ExprSyntax.integer(0)
      for _ in 0..<size {
        body = .parentheses(body)
      }
      declarations = [.definition(try OperatorDeclSyntax("Value", body: body))]
    case .wideDeclarations:
      // Give every definition the same spelling to exercise occurrence identity.
      let value = ExprSyntax.integer(0)
      declarations = try (0..<size).map {
        .definition(try OperatorDeclSyntax("Value\($0)", body: value))
      }
    }
    return try ModuleSyntax(name: name, declarations: declarations)
  }

  func targetLiteralIndex(size: Int) -> Int {
    self == .nestedGroups ? 0 : size / 2
  }

  func expectedExpressionCount(size: Int) -> Int {
    self == .nestedGroups ? size + 1 : size
  }

  func expectedTokenCount(size: Int) -> Int {
    self == .nestedGroups ? 2 * size + 9 : 3 * size + 6
  }

  func expectedEditedBytes(size: Int) -> [UInt8] {
    let body: String
    switch self {
    case .nestedGroups:
      let opening = String(repeating: "(", count: size)
      let closing = String(repeating: ")", count: size)
      body = "Value == \(opening)9\(closing)"
    case .wideDeclarations:
      let target = self.targetLiteralIndex(size: size)
      body = (0..<size).map { index in
        let value = index == target ? 9 : 0
        return "Value\(index) == \(value)"
      }.joined(separator: "\n")
    }
    return Array("---- MODULE Benchmark ----\n\n\(body)\n====\n".utf8)
  }
}

private final class CountingVisitor: SyntaxVisitor {
  private let targetLiteralIndex: Int
  private var literalCount = 0
  private(set) var target: SyntaxIdentifier?
  private(set) var expressionCount = 0
  private(set) var tokenCount = 0

  init(targetLiteralIndex: Int) {
    self.targetLiteralIndex = targetLiteralIndex
    super.init()
  }

  override func visit(_ node: ExprSyntax) -> SyntaxVisitorContinueKind {
    self.expressionCount += 1
    if node.expressionKind == .integer {
      if self.literalCount == self.targetLiteralIndex {
        self.target = node.id
      }
      self.literalCount += 1
    }
    return .visitChildren
  }

  override func visit(_ node: TokenSyntax) -> SyntaxVisitorContinueKind {
    self.tokenCount += 1
    return .visitChildren
  }
}

private struct BenchmarkError: Error, CustomStringConvertible {
  let description: String
}

@inline(never)
private func measure(_ operation: () throws -> Void) rethrows -> UInt64 {
  let start = DispatchTime.now().uptimeNanoseconds
  try operation()
  return DispatchTime.now().uptimeNanoseconds - start
}

@inline(never)
private func release(_ module: inout ModuleSyntax?) {
  module = nil
}

@main
struct SyntaxBenchmarks {
  static func main() {
    do {
      let arguments = CommandLine.arguments.dropFirst()
      guard arguments.count <= 1, let samples = Int(arguments.first ?? "3"), samples > 0 else {
        throw BenchmarkError(description: "Usage: SyntaxBenchmarks [positive-sample-count]")
      }
      print(
        "workload,size,sample,construction_ns,traversal_ns,parent_20_ns,edit_ns,printing_ns,release_ns,expressions,tokens,output_bytes"
      )
      for workload in Workload.allCases {
        for size in [1_000, 10_000] {
          for sample in 1...samples {
            try self.run(workload, size: size, sample: sample)
          }
        }
      }
    } catch {
      FileHandle.standardError.write(Data("SyntaxBenchmarks: \(error)\n".utf8))
      exit(EXIT_FAILURE)
    }
  }

  private static func run(_ workload: Workload, size: Int, sample: Int) throws {
    var module: ModuleSyntax?
    let construction = try measure { module = try workload.makeModule(size: size) }

    let visitor = CountingVisitor(targetLiteralIndex: workload.targetLiteralIndex(size: size))
    let traversal = measure { visitor.walk(module!) }
    guard let target = visitor.target, visitor.expressionCount == workload.expectedExpressionCount(size: size),
      visitor.tokenCount == workload.expectedTokenCount(size: size)
    else {
      throw BenchmarkError(description: "\(workload.rawValue)/\(size): traversal did not reach the expected nodes")
    }

    let parentTime: UInt64
    do {
      guard let leaf = module!.node(at: target), let expected = leaf.parent?.id else {
        throw BenchmarkError(description: "Missing positioned leaf or parent")
      }
      parentTime = try measure {
        for _ in 0..<20 {
          guard leaf.parent?.id == expected else {
            throw BenchmarkError(description: "Inconsistent parent identity")
          }
        }
      }
    }

    var edited: ModuleSyntax?
    let edit = try measure { edited = try module!.replacing(target, with: .integer(9)) }
    guard edited?.node(at: target) == nil else {
      throw BenchmarkError(description: "\(workload.rawValue)/\(size): the edited tree accepts the prior occurrence")
    }

    var bytes: [UInt8] = []
    let printing = measure { bytes = edited!.syntaxTextBytes }
    guard bytes == workload.expectedEditedBytes(size: size) else {
      throw BenchmarkError(description: "\(workload.rawValue)/\(size): edited bytes differ from the expected module")
    }

    let releaseTime = measure {
      release(&module)
      release(&edited)
    }
    let columns = [
      workload.rawValue, String(size), String(sample), String(construction), String(traversal), String(parentTime), String(edit),
      String(printing), String(releaseTime), String(visitor.expressionCount), String(visitor.tokenCount),
      String(bytes.count),
    ]
    print(columns.joined(separator: ","))
  }
}
