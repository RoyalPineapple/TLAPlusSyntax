import Foundation
import TLAPlusParser
import TLAPlusSyntax

private struct ModuleVisitorCounts: Equatable {
  var frames = 0
  var members = 0
  var tokens = 0
}

private final class FrameVisitor: SyntaxVisitor {
  var entered = ModuleVisitorCounts()
  var exitedFrames = 0
  var exitedLists = 0
  var lists = 0

  override func visit(_ node: ModuleSyntax) -> SyntaxVisitorContinueKind {
    entered.frames += 1
    return .visitChildren
  }

  override func visitPost(_ node: ModuleSyntax) { exitedFrames += 1 }

  override func visit(_ node: DeclListSyntax) -> SyntaxVisitorContinueKind {
    lists += 1
    entered.members += node.count
    return .visitChildren
  }

  override func visitPost(_ node: DeclListSyntax) { exitedLists += 1 }

  override func visit(_ node: TokenSyntax) -> SyntaxVisitorContinueKind {
    entered.tokens += 1
    return .visitChildren
  }
}

private struct ModuleVisitorInput {
  let name: String
  let bytes: [UInt8]
  let expected: ModuleVisitorCounts?

  static func nested(_ depth: Int) -> Self {
    let frames = (0..<depth).flatMap { ["---- MODULE Layer\($0) ----", "Value\($0) == 0"] }
    let source = (frames + Array(repeating: "====", count: depth)).joined(separator: "\n")
    return Self(name: "nested-\(depth)", bytes: Array(source.utf8),
      expected: ModuleVisitorCounts(frames: depth, members: 2 * depth - 1, tokens: 8 * depth + 1))
  }

  static func wide(_ definitions: Int) -> Self {
    let body = (0..<definitions).map { "Value\($0) == 0" }
    let source = (["---- MODULE Wide ----"] + body + ["===="]).joined(separator: "\n")
    return Self(name: "wide-\(definitions)", bytes: Array(source.utf8),
      expected: ModuleVisitorCounts(frames: 1, members: definitions, tokens: 3 * definitions + 6))
  }
}

func runModuleVisitor(samples: Int, file: String?) throws {
  let inputs = if let file {
    [try ModuleVisitorInput(name: "file", bytes: Array(Data(contentsOf: URL(fileURLWithPath: file))), expected: nil)]
  } else {
    [ModuleVisitorInput.nested(20), .nested(60), .nested(120), .wide(10_000)]
  }
  print("workload,root,sample,traversal_ns,modules,declarations,tokens,input_bytes")
  for input in inputs {
    let parsed = Parser.parse(source: input.bytes)
    let typed = try parsed.requireSingleCompleteModule()
    guard typed.syntaxTextBytes == input.bytes else { throw BenchmarkError(description: "Reader changed the source bytes") }
    let expected: ModuleVisitorCounts
    if let authored = input.expected {
      expected = authored
    } else {
      var frames = 0
      var members = 0
      var pending = [typed]
      while let module = pending.popLast() {
        frames += 1
        members += module.declarations.count
        pending.append(contentsOf: module.nestedModules)
      }
      expected = ModuleVisitorCounts(frames: frames, members: members, tokens: typed.tokens().count)
    }
    let raw = Syntax(typed)
    for sample in 0...samples {
      // Measure both modes with the same validated tree and alternate their order.
      for useTypedRoot in [sample.isMultiple(of: 2), !sample.isMultiple(of: 2)] {
        let visitor = FrameVisitor()
        let (_, wall) = measure {
          if useTypedRoot { visitor.walk(typed) } else { visitor.walk(raw) }
        }
        guard visitor.entered == expected, visitor.lists == expected.frames,
          visitor.exitedFrames == expected.frames, visitor.exitedLists == expected.frames
        else { throw BenchmarkError(description: "Unexpected positioned visitor counts for \(input.name)") }
        if sample != 0 {
          let root = useTypedRoot ? "typed" : "erased"
          print("\(input.name),\(root),\(sample),\(wall),\(expected.frames),\(expected.members),\(expected.tokens),\(input.bytes.count)")
        }
      }
    }
  }
}
