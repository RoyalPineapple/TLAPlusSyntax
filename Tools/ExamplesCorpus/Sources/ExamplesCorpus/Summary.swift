import Foundation

struct Summary {
  struct EditCounts: Encodable {
    var verified = 0
    var failed = 0
    var noCandidate = 0
    var notAttempted = 0
  }

  struct RankedFailure: Encodable {
    let family: String
    let tokenKind: String?
    let token: String?
    let firstPath: String
    var count: Int
  }

  struct RankedFamily: Encodable {
    let family: String
    let firstPath: String
    var count: Int
  }

  struct RankedDetail: Encodable {
    let family: String
    let detail: String
    let firstPath: String
    var count: Int
  }

  struct Report: Encodable {
    let record = "summary"
    let files: Int
    let readFailures: Int
    let noDiagnostics: Int
    let strictTypedModules: Int
    let byteEquality: Int
    let tokenByteEquality: Int
    let tokenPositions: Int
    let traversal: Int
    let edit: EditCounts
    let sany: [String: Int]
    let rankedFailures: [RankedFailure]
    let rankedFailureFamilies: [RankedFamily]
    let rankedFailureDetails: [RankedDetail]
  }

  private struct FailureKey: Hashable {
    let family: String
    let tokenKind: String?
    let token: String?
  }

  private struct DetailKey: Hashable {
    let family: String
    let detail: String
  }

  private var files = 0
  private var readFailures = 0
  private var noDiagnostics = 0
  private var strictTypedModules = 0
  private var byteEquality = 0
  private var tokenByteEquality = 0
  private var tokenPositions = 0
  private var traversal = 0
  private var edit = EditCounts()
  private var sany = Dictionary(uniqueKeysWithValues: SANYReport.Status.allCases.map { ($0.rawValue, 0) })
  private var failures: [FailureKey: RankedFailure] = [:]
  private var families: [String: RankedFamily] = [:]
  private var details: [DetailKey: RankedDetail] = [:]

  mutating func add(_ result: FileRecord, source: Data? = nil) {
    files += 1
    if result.readFailed { readFailures += 1 }
    if result.noDiagnostics { noDiagnostics += 1 }
    if result.strictTypedModule { strictTypedModules += 1 }
    if result.byteEquality { byteEquality += 1 }
    if result.tokenByteEquality { tokenByteEquality += 1 }
    if result.tokenPositions { tokenPositions += 1 }
    if result.traversal { traversal += 1 }
    switch result.edit.status {
    case .verified: edit.verified += 1
    case .failed: edit.failed += 1
    case .noCandidate: edit.noCandidate += 1
    case .notAttempted: edit.notAttempted += 1
    }
    sany[result.sany.status.rawValue, default: 0] += 1
    if let failure = result.firstFailure {
      let key = FailureKey(family: failure.family, tokenKind: failure.tokenKind, token: failure.token)
      failures[key, default: RankedFailure(
        family: failure.family, tokenKind: failure.tokenKind, token: failure.token, firstPath: result.path, count: 0
      )].count += 1
      let family = failureFamily(failure, diagnostics: result.diagnostics, source: source)
      families[family, default: RankedFamily(family: family, firstPath: result.path, count: 0)].count += 1
      let detail = failureDetail(failure, family: family, source: source)
      let detailKey = DetailKey(family: family, detail: detail)
      details[detailKey, default: RankedDetail(
        family: family, detail: detail, firstPath: result.path, count: 0
      )].count += 1
    }
  }

  var report: Report {
    let ranks = failures.values.sorted {
      if $0.count != $1.count { return $0.count > $1.count }
      return ($0.family, $0.tokenKind ?? "", $0.token ?? "", $0.firstPath)
        < ($1.family, $1.tokenKind ?? "", $1.token ?? "", $1.firstPath)
    }
    let familyRanks = families.values.sorted {
      if $0.count != $1.count { return $0.count > $1.count }
      return $0.family < $1.family
    }
    let detailRanks = details.values.sorted {
      if $0.count != $1.count { return $0.count > $1.count }
      return ($0.family, $0.detail) < ($1.family, $1.detail)
    }
    return Report(
      files: files, readFailures: readFailures, noDiagnostics: noDiagnostics, strictTypedModules: strictTypedModules,
      byteEquality: byteEquality, tokenByteEquality: tokenByteEquality, tokenPositions: tokenPositions,
      traversal: traversal, edit: edit, sany: sany, rankedFailures: ranks, rankedFailureFamilies: familyRanks,
      rankedFailureDetails: detailRanks
    )
  }
}

private func failureFamily(_ failure: Failure, diagnostics: [Diagnostic], source: Data?) -> String {
  let token = failure.token ?? ""
  let kind = failure.tokenKind ?? ""
  switch (failure.family, kind) {
  case ("unexpectedModuleMember", "delimiter") where token.utf8.count >= 4 && token.utf8.allSatisfy({ $0 == 45 }):
    return "moduleDividers"
  case ("unsupportedDeclaration", "identifier"), ("unsupportedLetDefinition", "identifier"):
    switch followingByte(of: failure, in: source) {
    case 40: return "operatorParameters"
    case 91: return "functionDefinitionBinders"
    default: return failure.family
    }
  case ("precedenceConflict", "punctuation") where token == "<" && isProofStep(failure, in: source):
    return "proofSteps"
  case ("unsupportedDeclaration", "keyword") where ["LEMMA", "PROOF", "USE"].contains(token):
    return "proofDeclarations"
  case ("unsupportedExpression", "punctuation"):
    let message = diagnostics.first { $0.code == failure.family && $0.range.start == failure.offset }?.message
    switch (message, token) {
    case ("This bracket expression is outside the supported grammar.", ":"),
      ("This bracket expression is outside the supported grammar.", "->"),
      ("This bracket expression is outside the supported grammar.", "|->"):
      return "bracketExpressions"
    case ("This postfix expression is outside the supported grammar.", "."):
      return "memberAccess"
    case ("Set comprehensions and filters are outside the supported grammar.", ":"):
      return "setComprehensions"
    default:
      return failure.family
    }
  default:
    return failure.family
  }
}

private func failureDetail(_ failure: Failure, family: String, source: Data?) -> String {
  if family == "proofSteps" {
    return "structured proof step"
  }
  if failure.family == "missingProofQed" { return "missing QED" }
  if failure.family == "unsupportedProof" {
    if failure.token == "BY" || failure.token == "PROOF" && failure.followingToken?.text == "BY" {
      return "BY"
    }
    if failure.token == "<", hasProofMarker(at: failure.offset, in: source) {
      return "structured proof step"
    }
    if failure.token == "PROOF", let next = failure.followingToken, next.text == "<",
      hasProofMarker(at: next.offset, in: source)
    {
      return "structured proof step"
    }
  }
  if failure.family == "unsupportedLetDefinition", failure.tokenKind == "identifier" {
    if failure.followingToken?.text == "[" || followingByte(of: failure, in: source) == 91 {
      return "LET indexed definition"
    }
    if failure.followingToken?.text == "(" || followingByte(of: failure, in: source) == 40 {
      return "LET parameterized definition"
    }
  }
  if let token = failure.token, failure.tokenKind == "keyword" || failure.tokenKind == "punctuation" {
    return token
  }
  return "other"
}

private func hasProofMarker(at offset: Int?, in source: Data?) -> Bool {
  guard let source, let offset, offset >= 0, offset < source.count, source.dropFirst(offset).first == 60 else {
    return false
  }
  let suffix = source.dropFirst(offset + 1)
  let digits = suffix.prefix(while: { (48...57).contains($0) })
  if !digits.isEmpty {
    return suffix.dropFirst(digits.count).first == 62
  }
  return suffix.starts(with: [42, 62]) || suffix.starts(with: [43, 62])
}

private func followingByte(of failure: Failure, in source: Data?) -> UInt8? {
  guard let source, let offset = failure.offset, let token = failure.token,
    offset >= 0, offset < source.count
  else { return nil }
  let suffix = source.dropFirst(offset)
  guard suffix.starts(with: token.utf8) else { return nil }
  return suffix.dropFirst(token.utf8.count).drop(while: isHorizontalSpace).first
}

private func isProofStep(_ failure: Failure, in source: Data?) -> Bool {
  guard let source, let offset = failure.offset, offset >= 0, offset < source.count,
    source.dropFirst(offset).first == 60
  else { return false }
  let suffix = source.dropFirst(offset + 1)
  let level = suffix.prefix(while: { (48...57).contains($0) })
  guard !level.isEmpty, suffix.dropFirst(level.count).first == 62 else { return false }
  return source.prefix(offset).reversed().prefix(while: { $0 != 10 && $0 != 13 }).allSatisfy(isHorizontalSpace)
}

private func isHorizontalSpace(_ byte: UInt8) -> Bool {
  byte == 32 || byte == 9
}
