import PlusCalSyntax
import TLAPlusParser

/// A translation belongs to the innermost module enclosing the algorithm.
/// Standalone headerless inputs use the first footer or the end of the source.
func translationRegion(
  in source: [UInt8], owning algorithm: Range<Int>, blockComments: [Range<Int>],
  moduleBoundaries: [TLAPlusParser.Parser.ModuleBoundary]
) -> PlusCalSyntax.SourceFileSyntax.TranslationRegion? {
  guard let sections = owningSections(of: algorithm, in: moduleBoundaries, sourceEnd: source.count) else { return nil }

  let begin = Array("BEGIN TRANSLATION".utf8)
  let end = Array("END TRANSLATION".utf8)

  func isNewline(_ byte: UInt8) -> Bool { byte == 10 || byte == 13 }
  func isSpace(_ byte: UInt8) -> Bool { byte == 32 || byte == 9 }
  func hasMarker(_ marker: [UInt8], in line: ArraySlice<UInt8>) -> Bool {
    guard line.starts(with: [92, 42]) else { return false }
    let rest = line.dropFirst(2).drop(while: { $0 == 42 })
    guard let first = rest.first, isSpace(first) else { return false }
    let words = rest.drop(while: isSpace)
    return words.starts(with: marker) && (words.dropFirst(marker.count).first.map(isSpace) ?? true)
  }

  var nextBlock = blockComments.startIndex
  var result: PlusCalSyntax.SourceFileSyntax.TranslationRegion?
  for section in sections {
    var lineStart = section.lowerBound
    // A resumed section can begin immediately after a nested module's footer.
    // Marker-shaped text on the rest of that line is not a standalone marker.
    if lineStart > 0, !isNewline(source[lineStart - 1]) {
      lineStart = source[section].firstIndex(where: isNewline) ?? section.upperBound
    }

    var opening: Range<Int>?
    while lineStart < section.upperBound {
      let lineEnd = source[lineStart..<section.upperBound].firstIndex(where: isNewline) ?? section.upperBound
      var nextLine = lineEnd
      if nextLine < section.upperBound {
        nextLine += 1
        if source[lineEnd] == 13, nextLine < section.upperBound, source[nextLine] == 10 {
          nextLine += 1
        }
      }

      let line = source[lineStart..<lineEnd].drop(while: isSpace)
      while nextBlock < blockComments.endIndex, blockComments[nextBlock].upperBound <= line.startIndex {
        nextBlock += 1
      }
      if nextBlock == blockComments.endIndex || !blockComments[nextBlock].contains(line.startIndex) {
        if hasMarker(begin, in: line) {
          guard opening == nil, result == nil else { return nil }
          opening = lineStart..<nextLine
        } else if hasMarker(end, in: line) {
          guard let marker = opening else { return nil }
          result = PlusCalSyntax.SourceFileSyntax.TranslationRegion(
            openingMarkerRange: marker, closingMarkerRange: lineStart..<nextLine
          )
          opening = nil
        }
      }
      lineStart = nextLine
    }
    // A valid translation cannot span a nested module's declaration.
    guard opening == nil else { return nil }
  }
  guard let result, result.range.lowerBound >= algorithm.upperBound else { return nil }
  return result
}

private struct ModuleSections {
  let opening: Int
  var sectionStart: Int
  var sections: [Range<Int>] = []

  init(opening: Int) {
    self.opening = opening
    self.sectionStart = opening
  }

  mutating func excludeNestedModule(from opening: Int, through end: Int) {
    sections.append(sectionStart..<opening)
    sectionStart = end
  }
}

private func owningSections(
  of algorithm: Range<Int>, in boundaries: [TLAPlusParser.Parser.ModuleBoundary], sourceEnd: Int
) -> [Range<Int>]? {
  var modules: [ModuleSections] = []
  var hasModuleHeader = false
  var headerlessEnd = sourceEnd
  for boundary in boundaries {
    switch boundary {
    case .opening(let offset):
      hasModuleHeader = true
      modules.append(ModuleSections(opening: offset))
    case .closing(let footer):
      guard let module = modules.popLast() else {
        headerlessEnd = min(headerlessEnd, footer.lowerBound)
        continue
      }
      if module.opening <= algorithm.lowerBound, algorithm.upperBound <= footer.lowerBound {
        return module.sections + [module.sectionStart..<footer.lowerBound]
      }
      if !modules.isEmpty {
        modules[modules.count - 1].excludeNestedModule(from: module.opening, through: footer.upperBound)
      }
    }
  }

  guard !hasModuleHeader, algorithm.upperBound <= headerlessEnd else { return nil }
  return [0..<headerlessEnd]
}
