//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
// The checks are TLC's ModelConfig.java at tlaplus 5e4bb0c (MIT License,
// LICENSES/TLAPlus.txt): the errors `parse` and `parseValue` report beyond
// the grammar, with TLC's wording where it has one.
//
//===----------------------------------------------------------------------===//

#if compiler(>=6)
internal import TLAPlusDiagnostics
internal import TLAPlusSyntax
#else
import TLAPlusDiagnostics
import TLAPlusSyntax
#endif

/// An error that TLC's `ModelConfig` reports, in TLC's words.
public struct ConfigError: ParserError {
  public let message: String

  public init(_ message: String) {
    self.message = message
  }
}

extension ParseDiagnosticsGenerator {
  /// TLC's checks on a configuration file that matched the grammar.
  func configDiagnostics(_ node: ConfigFileSyntax) -> [Diagnostic] {
    var result: [Diagnostic] = []
    func error(_ node: some SyntaxProtocol, _ message: String) {
      result.append(Diagnostic(node: node, message: ConfigError(message)))
    }
    // CFG_TWICE_KEYWORD: a directive that names one definition appears once.
    var seen: Set<String> = []
    for directive in node.directives {
      let keyword: TokenSyntax
      switch directive {
      case .configNameDirective(let named): keyword = named.directiveSpecifier
      case .configCheckDeadlockDirective(let check):
        keyword = check.keyword
        if check.value.text != "TRUE" && check.value.text != "FALSE" {
          error(check.value, "It was expecting TRUE or FALSE, but did not find it.")
        }
      default: continue
      }
      if !seen.insert(keyword.text).inserted {
        error(keyword, "The keyword \(keyword.text) appeared twice.")
      }
    }
    // parseValue: integers are Java ints, strings have no escapes.
    final class Values: SyntaxVisitor {
      var literals: [TokenSyntax] = []
      override func visit(_ node: ConfigLiteralValueSyntax) -> SyntaxVisitorContinueKind {
        // The value of `c <- d` is a name, not a value.
        if node.parent?.as(ConfigConstantBindingSyntax.self)?.binder.text != "<-" {
          literals.append(node.literal)
        }
        return .skipChildren
      }
    }
    let values = Values(viewMode: .sourceAccurate)
    values.walk(node)
    for literal in values.literals {
      switch literal.tokenKind {
      case .integerLiteral:
        if Int32(literal.text) == nil {
          error(literal, "Integer \(literal.text) is not an int TLC can read (Integer.parseInt)")
        }
      case .stringLiteral:
        if literal.text.dropFirst().dropLast().contains("\\") {
          error(literal, "escape sequences are not supported in strings")
        }
      default:
        break
      }
    }
    return result
  }
}
