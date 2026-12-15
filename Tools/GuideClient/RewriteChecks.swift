
// Appended to the README's Guide snippets by check.sh.
final class NumberCollector: SyntaxVisitor {
  var numbers: [String] = []

  override func visit(_ node: NumberLiteralExprSyntax) -> SyntaxVisitorContinueKind {
    numbers.append(node.literal.text)
    return .skipChildren
  }
}

func checkRewrite(_ before: String, _ after: String, numbers: [String], newline: String = "\n") {
  func wrapped(_ body: String) -> String {
    ["---- MODULE Test ----", body, "====", ""].joined(separator: newline)
  }
  let original = Parser.parse(source: wrapped(before))
  precondition(!original.hasError, before)
  let edited = RaiseBound(viewMode: .sourceAccurate).rewrite(original)
  precondition(edited.syntaxTextBytes == Array(wrapped(after).utf8), "Unexpected rewrite of \(before): \(edited)")
  let reparsed = Parser.parse(source: edited.description)
  precondition(!reparsed.hasError, after)
  let collector = NumberCollector(viewMode: .sourceAccurate)
  collector.walk(reparsed)
  precondition(collector.numbers == numbers, "Unexpected number literals in \(after)")
}

checkRewrite(#"X == 3 \* preserve me"#, #"X == 10 \* preserve me"#, numbers: ["10"])
checkRewrite("X == (* π *)\t3\t(* 3 *)", "X == (* π *)\t10\t(* 3 *)", numbers: ["10"], newline: "\r\n")
checkRewrite("X == <<3,13,3>>", "X == <<10,13,10>>", numbers: ["10", "13", "10"])
checkRewrite(#"X == <<"3",30>>"#, #"X == <<"3",30>>"#, numbers: ["30"])
