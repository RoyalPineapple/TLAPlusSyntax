// Prints the spans of TLAPlusSyntax's tree in the coordinates SANYSpans.java uses,
// so compare.py can check that neither tree brackets the source in a way the other
// contradicts. Output per file: "FILE <path>", then "REJECT" or one
// "N <kind> <line> <col> <endLine> <endCol>" line per node with present tokens.

import Foundation
import TLAPlusParser
import TLAPlusSyntax

/// SANY's positions, as computed by JavaCC's SimpleCharStream.UpdateLineColumn:
/// lines and columns are 1-based, a column counts UTF-16 code units, a tab
/// advances to the next multiple of 8, and CR, LF and CRLF each end one line.
struct SANYCoordinates {
  private var line: [Int32]
  private var column: [Int32]

  init(_ bytes: [UInt8]) {
    line = Array(repeating: 0, count: bytes.count + 1)
    column = Array(repeating: 0, count: bytes.count + 1)
    var currentLine = 1
    var currentColumn = 0
    var previousCR = false
    var previousLF = false
    var offset = 0
    let text = String(decoding: bytes, as: UTF8.self)
    for scalar in text.unicodeScalars {
      let width = UTF8.width(scalar)
      // JavaCC updates per char; a scalar outside the BMP is two chars.
      let units = scalar.value > 0xFFFF ? 2 : 1
      for unit in 0..<units {
        currentColumn += 1
        if previousLF {
          previousLF = false
          currentLine += 1
          currentColumn = 1
        } else if previousCR {
          previousCR = false
          if scalar == "\n" {
            previousLF = true
          } else {
            currentLine += 1
            currentColumn = 1
          }
        }
        switch scalar {
        case "\r": previousCR = true
        case "\n": previousLF = true
        case "\t":
          currentColumn -= 1
          currentColumn += 8 - (currentColumn % 8)
        default: break
        }
        if unit == 0 {
          line[offset] = Int32(currentLine)
          column[offset] = Int32(currentColumn)
        }
      }
      // Bytes inside a multi-byte scalar share its position.
      for extra in 1..<max(width, 1) where offset + extra < line.count {
        line[offset + extra] = line[offset]
        column[offset + extra] = column[offset]
      }
      offset += width
    }
  }

  /// The position of the character that starts at this UTF-8 offset.
  func position(_ offset: Int) -> (Int32, Int32) { (line[offset], column[offset]) }

  /// The position of the last character before this UTF-8 offset.
  func lastPosition(before offset: Int, in bytes: [UInt8]) -> (Int32, Int32) {
    var start = offset - 1
    while start > 0, bytes[start] & 0xC0 == 0x80 { start -= 1 }
    return position(start)
  }
}

let output = FileHandle.standardOutput
var buffer = ""
for path in CommandLine.arguments.dropFirst() {
  buffer += "FILE \(path)\n"
  guard let data = FileManager.default.contents(atPath: path) else {
    buffer += "REJECT\n"
    continue
  }
  let bytes = [UInt8](data)
  let file = TLAPlusParser.Parser.parseDocument(source: bytes)
  if !file.diagnostics.isEmpty {
    buffer += "REJECT\n"
    continue
  }
  let coordinates = SANYCoordinates(bytes)
  // Post-order walk computing each node's first and last present token.
  enum Step { case enter(Syntax), leave(Syntax) }
  var pending: [Step] = [.enter(Syntax(file))]
  var spans: [(first: Int, last: Int)?] = []
  while let step = pending.popLast() {
    switch step {
    case .enter(let node):
      if let token = TokenSyntax(node) {
        if token.presence == .present, !token.spelling.isEmpty {
          spans.append((token.positionAfterSkippingLeadingTrivia.utf8Offset, token.endPosition.utf8Offset))
        } else {
          spans.append(nil)
        }
        continue
      }
      let children = node.children(viewMode: .sourceAccurate)
      pending.append(.leave(node))
      spans.append(nil)  // Marker: children's results follow it.
      for child in children.reversed() { pending.append(.enter(child)) }
    case .leave(let node):
      // Pop children's spans down to this node's marker.
      var first: Int?
      var last: Int?
      let count = node.children(viewMode: .sourceAccurate).count
      let childSpans = Array(spans.suffix(count))
      spans.removeLast(count)
      for case let span? in childSpans {
        first = min(first ?? span.first, span.first)
        last = max(last ?? span.last, span.last)
      }
      _ = spans.removeLast()
      // A junction list alternates bullets and items. SANY gives each bullet and
      // its item a node (N_ConjItem, N_DisjItem); emit the same pairs so that a
      // different alignment decision shows up as a crossing.
      if case .expression(.junctionList) = node.kind {
        for index in stride(from: 0, to: childSpans.count - 1, by: 2) {
          if let bullet = childSpans[index], let item = childSpans[index + 1] {
            let start = coordinates.position(bullet.first)
            let end = coordinates.lastPosition(before: item.last, in: bytes)
            buffer += "N junctionItem \(start.0) \(start.1) \(end.0) \(end.1)\n"
          }
        }
      }
      if let first, let last {
        let start = coordinates.position(first)
        let end = coordinates.lastPosition(before: last, in: bytes)
        buffer += "N \(kindName(node.kind)) \(start.0) \(start.1) \(end.0) \(end.1)\n"
        spans.append((first, last))
      } else {
        spans.append(nil)
      }
    }
  }
  if buffer.utf8.count > 1 << 20 {
    output.write(Data(buffer.utf8))
    buffer = ""
  }
}
output.write(Data(buffer.utf8))

func kindName(_ kind: SyntaxKind) -> String {
  "\(kind)"
    .replacingOccurrences(of: "TLAPlusSyntax.ExprSyntax.Kind.", with: "")
    .replacingOccurrences(of: "TLAPlusSyntax.ExprSyntax.Operator.", with: "")
    .replacingOccurrences(of: "TLAPlusSyntax.ExprSyntax.PrefixOperator.", with: "")
    .replacingOccurrences(of: " ", with: "")
}
