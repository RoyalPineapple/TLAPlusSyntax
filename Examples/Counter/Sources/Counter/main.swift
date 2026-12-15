// Builds the Counter specification and its refinement with
// TLAPlusSyntaxBuilder, the way swift-syntax's
// CodeGenerationUsingSwiftSyntaxBuilder example builds Swift source.
//
//   Counter                 prints Counter.tla
//   Counter --change-guard  prints Counter.tla with the guard bound changed to 4
//   Counter --abstract      prints AbstractCounter.tla
//   Counter --concrete      prints ConcreteCounter.tla
//   Counter --shifted       prints ConcreteCounter.tla with `n <- count + 1`

import TLAPlusSyntax
import TLAPlusSyntaxBuilder

let limit = NumberLiteralExprSyntax(3)

let counter: SourceFileSyntax = """
  ---- MODULE Counter ----
  EXTENDS Naturals
  VARIABLE count
  Init == count = 0
  Next == /\\ count < \(limit)
          /\\ count' = count + 1
  TypeOK == count \\in 0..\(limit)
  ====

  """

/// Changes the bound of every `count < bound` guard, keeping the bound's
/// trivia, as swift-syntax's AddOneToIntegerLiterals example rewrites
/// integer literals.
final class GuardRewriter: SyntaxRewriter {
  let bound: Int

  init(bound: Int) {
    self.bound = bound
    super.init(viewMode: .sourceAccurate)
  }

  override func visit(_ node: InfixOperatorExprSyntax) -> ExprSyntax {
    guard node.operator.text == "<", node.leftOperand.trimmedDescription == "count",
      let literal = node.rightOperand.as(NumberLiteralExprSyntax.self)
    else {
      return super.visit(node)
    }
    let changed = literal.with(\.literal, literal.literal.with(\.tokenKind, .integerLiteral(String(bound))))
    return ExprSyntax(node.with(\.rightOperand, ExprSyntax(changed)))
  }
}

func refinementModules(shifted: Bool) -> (abstract: SourceFileSyntax, concrete: SourceFileSyntax) {
  let abstract: SourceFileSyntax = """
    ---- MODULE AbstractCounter ----
    EXTENDS Naturals
    VARIABLE n
    Init == n = 0
    Next == n' = n + 1
    Spec == Init /\\ [][Next]_n
    ====

    """
  let mapped: ExprSyntax = shifted ? "count + 1" : "count"
  let concrete: SourceFileSyntax = """
    ---- MODULE ConcreteCounter ----
    EXTENDS Naturals
    VARIABLES count, noise
    Init == /\\ count = 0
            /\\ noise = 0
    Next == /\\ count < 3
            /\\ count' = count + 1
            /\\ noise' = noise
    vars == <<count, noise>>
    Spec == Init /\\ [][Next]_vars
    A == INSTANCE AbstractCounter WITH n <- \(mapped)
    Refines == A!Spec
    ====

    """
  return (abstract, concrete)
}

for file in [counter, refinementModules(shifted: false).abstract, refinementModules(shifted: true).concrete] {
  precondition(!file.hasError, "Counter's TLA+ templates must parse without errors")
}

switch Array(CommandLine.arguments.dropFirst()) {
case ["--abstract"]:
  print(refinementModules(shifted: false).abstract, terminator: "")
case ["--concrete"]:
  print(refinementModules(shifted: false).concrete, terminator: "")
case ["--shifted"]:
  print(refinementModules(shifted: true).concrete, terminator: "")
case ["--change-guard"]:
  print(GuardRewriter(bound: 4).rewrite(counter), terminator: "")
case []:
  print(counter, terminator: "")
default:
  fatalError("Unknown Counter argument")
}
