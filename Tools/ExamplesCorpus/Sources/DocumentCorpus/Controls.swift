import TLAPlusParser
import TLAPlusSyntax

func checkControls() throws {
  try checkSingleModule()
  try checkExteriorAndSiblings()
  try checkRecoverableBody()
  try checkAbandonedBody()
  try checkTextWithoutModule()
  print("DocumentCorpus: 5 controls passed.")
}

private func checkSingleModule() throws {
  let bytes = utf8("---- MODULE Solo ----\nValue == 42\n====\n\\* final comment\n")
  let file = Parser.parseDocument(source: bytes)
  let result = auditDocument(file, bytes: bytes)
  guard result.integrity, result.typedDocument, result.moduleNames == ["Solo"], result.extramodularCount == 0,
    result.items.map(\.kind) == [.module],
    file.modules.first?.operatorDeclarations.first?.body.as(IntegerLiteralExprSyntax.self)?.literal.text == "42"
  else { throw ProbeError("Single module or trailing trivia failed.") }
  let strict = Parser.parse(source: bytes)
  let module = try strict.requireSingleCompleteModule()
  guard module.name.text == "Solo", strict.syntaxTextBytes == bytes else {
    throw ProbeError("The strict single-module control changed.")
  }
}

private func checkExteriorAndSiblings() throws {
  let prefix = utf8("Notes λ $ ") + [0xFF]
  let first = utf8("\r\n---- MODULE Outer ----\r\n---- MODULE Inner ----\r\nFlag == TRUE\r\n====\r\n====")
  let gap = utf8("\r\n---- CONFIG Example ----\r\nSPECIFICATION Spec\r\n====")
  let second = utf8("\r\n---- MODULE Peer ----\r\nValue == <<1, 2>>\r\n====")
  let suffix = utf8("\r\nMore prose with an unmatched quote \"")
  let finalTrivia = utf8("\r\n(* end *)\r\n")
  let bytes = [prefix, first, gap, second, suffix, finalTrivia].flatMap { $0 }
  let file = Parser.parseDocument(source: bytes)
  let result = auditDocument(file, bytes: bytes)
  guard result.integrity, result.typedDocument, result.moduleNames == ["Outer", "Peer"],
    result.items.map(\.kind) == [.extramodularText, .module, .extramodularText, .module, .extramodularText],
    result.items[1].nestedModules == ["Inner"],
    result.items[3].range.start == prefix.count + first.count + gap.count,
    file.extramodularText.map(\.syntaxTextBytes) == [prefix, gap, suffix],
    file.modules.last?.operatorDeclarations.first?.body.expressionKind == .tuple,
    file.endOfFileToken?.leadingTrivia == finalTrivia
  else { throw ProbeError("Document item structure, opaque bytes, or absolute positions failed.") }
  let strict = Parser.parse(source: bytes)
  guard (try? strict.requireSingleCompleteModule()) == nil, strict.syntaxTextBytes == bytes else {
    throw ProbeError("The strict parser unexpectedly accepted the document as one complete module.")
  }
}

private func checkRecoverableBody() throws {
  let prefix = utf8("---- MODULE Broken ----\nValue ==")
  let bytes = prefix + utf8("\n====\n---- MODULE Good ----\nFlag == FALSE\n====")
  let file = Parser.parseDocument(source: bytes)
  let result = auditDocument(file, bytes: bytes)
  guard result.integrity, !result.typedDocument, result.moduleNames == ["Broken", "Good"],
    result.diagnostics.map(\.code) == ["missingExpression"],
    result.diagnostics.first?.range == ByteSpan(prefix.count..<prefix.count),
    file.modules.first?.operatorDeclarations.first?.body.expressionKind == .missing,
    file.modules.last?.operatorDeclarations.first?.body.as(BooleanLiteralExprSyntax.self)?.literal.text == "FALSE"
  else { throw ProbeError("Recoverable body diagnostic or following module failed.") }
}

private func checkAbandonedBody() throws {
  let prefix = utf8("Preface\r\n---- MODULE Broken ----\r\n")
  let bytes = prefix + [0xFF] + utf8("\r\n====\r\n")
  let result = auditDocument(bytes)
  guard result.integrity, !result.typedDocument,
    result.items.map(\.kind) == [.extramodularText, .module, .unexpectedNodes],
    result.diagnostics.contains(where: {
      $0.code == "lexer.invalidUTF8" && $0.range == ByteSpan(prefix.count..<(prefix.count + 1))
    })
  else { throw ProbeError("Invalid body bytes were lost or misclassified as exterior text.") }
}

private func checkTextWithoutModule() throws {
  let bytes = utf8("A note λ\r\n---- CONFIG Sample ----\r\n====")
  let result = auditDocument(bytes)
  guard result.integrity, !result.typedDocument, result.moduleNames.isEmpty,
    result.items.map(\.kind) == [.extramodularText], result.diagnostics.map(\.code) == ["missingModule"]
  else { throw ProbeError("A configuration-only document was misclassified.") }
}

private func utf8(_ text: String) -> [UInt8] { Array(text.utf8) }
