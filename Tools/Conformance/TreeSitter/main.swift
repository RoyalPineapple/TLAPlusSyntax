import CTreeSitter
import Foundation

private struct ReferenceError: Error, CustomStringConvertible {
  let description: String

  init(_ description: String) {
    self.description = description
  }
}

private struct Report: Encodable {
  let projection: String
  let hasError: Bool
}

private func project(_ node: TSNode, within bytes: Range<UInt32>) throws -> String {
  let start = ts_node_start_byte(node)
  let end = ts_node_end_byte(node)
  guard bytes.lowerBound <= start, start <= end, end <= bytes.upperBound else {
    throw ReferenceError("Invalid reference span \(start)..<\(end) within \(bytes)")
  }
  let kind = String(cString: ts_node_type(node))
  if ts_node_is_missing(node) { return "(MISSING \(kind))" }
  var parts = [kind]
  for index in 0..<ts_node_named_child_count(node) {
    let child = ts_node_named_child(node, index)
    if ts_node_is_extra(child), !ts_node_has_error(child) { continue }
    if let field = ts_node_field_name_for_named_child(node, index) {
      parts.append(String(cString: field) + ":")
    }
    parts.append(try project(child, within: start..<end))
  }
  return "(" + parts.joined(separator: " ") + ")"
}

private func parse(_ bytes: Data) throws -> Report {
  guard let length = UInt32(exactly: bytes.count), let parser = ts_parser_new() else {
    throw ReferenceError("Unable to create reference parser for \(bytes.count) bytes")
  }
  defer { ts_parser_delete(parser) }
  guard let language = tree_sitter_tlaplus(), ts_parser_set_language(parser, language) else {
    throw ReferenceError("TLA+ grammar ABI is incompatible with the Tree-sitter runtime")
  }
  ts_parser_set_timeout_micros(parser, 5_000_000)
  let tree = bytes.withUnsafeBytes { source in
    ts_parser_parse_string(parser, nil, source.bindMemory(to: CChar.self).baseAddress, length)
  }
  guard let tree else { throw ReferenceError("Reference parser did not return a tree") }
  defer { ts_tree_delete(tree) }
  let root = ts_tree_root_node(tree)
  return try Report(projection: project(root, within: 0..<length), hasError: ts_node_has_error(root))
}

do {
  let input = FileHandle.standardInput.readDataToEndOfFile()
  let report = try JSONEncoder().encode(parse(input))
  try FileHandle.standardOutput.write(contentsOf: report)
} catch {
  FileHandle.standardError.write(Data("TreeSitterConformance: \(error)\n".utf8))
  exit(EXIT_FAILURE)
}
