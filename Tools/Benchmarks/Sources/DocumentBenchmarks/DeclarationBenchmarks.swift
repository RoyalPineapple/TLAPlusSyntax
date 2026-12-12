import Dispatch
import TLAPlusParser
import TLAPlusSyntax

enum DeclarationBenchmarks {
  private static let definitionCount = 10_000

  private enum Mode: String, CaseIterable {
    case full
    case moduleOnly = "module-only"
    case declarations = "declaration-reuse"
  }

  private struct Reused: Equatable {
    var modules = 0
    var declarations = 0
    var other = 0

    mutating func record(_ node: Syntax) {
      switch node.kind {
      case .module: modules += 1
      case .operatorDeclaration: declarations += 1
      default: other += 1
      }
    }
  }

  private struct Failure: Error, CustomStringConvertible {
    let description: String
  }

  static func run(arguments: ArraySlice<String>) throws {
    guard arguments.count <= 1, let samples = Int(arguments.first ?? "5"), samples > 0 else {
      throw Failure(description: "Usage: DocumentBenchmarks --declarations [positive-sample-count]")
    }

    let definitions = (0..<definitionCount).map { index in
      let comment = index.isMultiple(of: 256) ? "\\* Generated section \(index)\r\n" : ""
      return comment + "Value\(index) == IF Ready THEN <<\(index), Base>> ELSE <<0, Base>>"
    }.joined(separator: "\r\n")
    let original = Array(("---- MODULE Expansion ----\r\nCONSTANTS Ready, Base\r\n" + definitions + "\r\n====\r\n").utf8)
    let previous = Parser.parseDocumentIncrementally(source: original)
    let modules = previous.tree.modules
    guard let declarations = modules.first?.operatorDeclarations, declarations.count == definitionCount,
      previous.tree.syntaxTextBytes == original, previous.tree.diagnostics.isEmpty, modules.count == 1
    else { throw Failure(description: "Could not parse the generated module") }

    print("edit,definition_index,definitions,sample,mode,reused_modules,reused_declarations,parse_ns,source_bytes")
    for (name, index) in [("early", 0), ("middle", definitionCount / 2), ("end", definitionCount - 1)] {
      let declaration = declarations[index]
      guard let target = declaration.body.as(IfThenElseExprSyntax.self)?.thenExpression.operands.first,
        target.expressionKind == .integer, target.trimmedDescription == String(index)
      else { throw Failure(description: "Unexpected edit target for \(name)") }
      let edit = SourceEdit(range: target.trimmedRange, replacement: "9000000000")
      var source = original
      source.replaceSubrange(edit.range.lowerBound.utf8Offset..<edit.range.upperBound.utf8Offset, with: edit.replacementBytes)
      try runEdit(name, index: index, source: source, previous: previous, edit: edit, samples: samples)
    }
  }

  private static func runEdit(
    _ name: String, index: Int, source: [UInt8], previous: IncrementalParseResult, edit: SourceEdit, samples: Int
  ) throws {
    let clean = Parser.parseDocument(source: source)
    guard let declarations = clean.modules.first?.operatorDeclarations, declarations.count == definitionCount,
      clean.syntaxTextBytes == source, clean.diagnostics.isEmpty,
      declarations[index].body.as(IfThenElseExprSyntax.self)?.thenExpression.operands.first?.trimmedDescription
        == edit.replacement
    else { throw Failure(description: "Clean parse did not retain the \(name) edit") }

    var moduleReuse = Reused()
    var declarationReuse = Reused()
    let moduleOnly = IncrementalParseTransition(previousIncrementalParseResult: previous, edits: ConcurrentEdits(edit)) {
      moduleReuse.record($0)
    }
    let reuseDeclarations = IncrementalParseTransition(previousIncrementalParseResult: previous, edits: ConcurrentEdits(edit),
      reuseUnchangedDeclarations: true) { declarationReuse.record($0) }
    let expectedDeclarationReuse = definitionCount - index - 1
    let modes = Mode.allCases

    for sample in 0...samples {
      let offset = sample % modes.count
      for mode in Array(modes[offset...]) + Array(modes[..<offset]) {
        moduleReuse = Reused()
        declarationReuse = Reused()
        let start = DispatchTime.now().uptimeNanoseconds
        let tree: SourceFileSyntax
        switch mode {
        case .full: tree = Parser.parseDocument(source: source)
        case .moduleOnly: tree = Parser.parseDocumentIncrementally(source: source, parseTransition: moduleOnly).tree
        case .declarations: tree = Parser.parseDocumentIncrementally(source: source, parseTransition: reuseDeclarations).tree
        }
        let elapsed = DispatchTime.now().uptimeNanoseconds - start
        let reuse = mode == .declarations ? declarationReuse : moduleReuse
        let expected = Reused(declarations: mode == .declarations ? expectedDeclarationReuse : 0)
        guard reuse == expected else {
          throw Failure(description: "\(name)/\(mode.rawValue) callback counts \(reuse) differ from expected \(expected)")
        }
        guard tree.syntaxTextBytes == source, tree.diagnostics == clean.diagnostics, sameShape(tree, clean) else {
          throw Failure(description: "\(name)/\(mode.rawValue) differs from the clean parse")
        }
        if sample != 0 {
          print("\(name),\(index),\(definitionCount),\(sample),\(mode.rawValue),\(reuse.modules),\(reuse.declarations),\(elapsed),\(source.count)")
        }
      }
    }
  }

  private static func sameShape(_ result: SourceFileSyntax, _ clean: SourceFileSyntax) -> Bool {
    var pending = [(Syntax(result), Syntax(clean))]
    while let (actual, expected) = pending.popLast() {
      let actualToken = TokenSyntax(actual)
      let expectedToken = TokenSyntax(expected)
      guard actual.kind == expected.kind, actual.range == expected.range, actual.trimmedRange == expected.trimmedRange,
        actualToken?.presence == expectedToken?.presence, actualToken?.spelling == expectedToken?.spelling,
        actualToken?.leadingTrivia == expectedToken?.leadingTrivia
      else { return false }
      let actualChildren = actual.children(viewMode: .all)
      let expectedChildren = expected.children(viewMode: .all)
      guard actualChildren.count == expectedChildren.count else { return false }
      pending.append(contentsOf: zip(actualChildren, expectedChildren))
    }
    return true
  }
}
