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
  }

  private struct FailureKey: Hashable {
    let family: String
    let tokenKind: String?
    let token: String?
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

  mutating func add(_ result: FileRecord) {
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
    }
  }

  var report: Report {
    let ranks = failures.values.sorted {
      if $0.count != $1.count { return $0.count > $1.count }
      return ($0.family, $0.tokenKind ?? "", $0.token ?? "", $0.firstPath)
        < ($1.family, $1.tokenKind ?? "", $1.token ?? "", $1.firstPath)
    }
    return Report(
      files: files, readFailures: readFailures, noDiagnostics: noDiagnostics, strictTypedModules: strictTypedModules,
      byteEquality: byteEquality, tokenByteEquality: tokenByteEquality, tokenPositions: tokenPositions,
      traversal: traversal, edit: edit, sany: sany, rankedFailures: ranks
    )
  }
}
