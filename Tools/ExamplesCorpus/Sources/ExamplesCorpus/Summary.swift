import Foundation

/// The last JSONL line: counts over all files, and the files' first
/// diagnostics ranked by message (family) and by message and token (detail).
struct Summary {
  struct EditCounts: Encodable {
    var notAttempted = 0
    var noCandidate = 0
    var failed = 0
    var verified = 0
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
    let formatRoundTrip: Int
    let sourceFormatRoundTrip: Int
    let formatStable: Int
    let edit: EditCounts
    let sany: [String: Int]
    let rankedFailureFamilies: [RankedFamily]
    let rankedFailureDetails: [RankedDetail]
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
  private var formatRoundTrip = 0
  private var sourceFormatRoundTrip = 0
  private var formatStable = 0
  private var edit = EditCounts()
  private var sany = Dictionary(uniqueKeysWithValues: SANYReport.Status.allCases.map { ($0.rawValue, 0) })
  private var families: [String: RankedFamily] = [:]
  private var details: [DetailKey: RankedDetail] = [:]

  mutating func add(_ result: FileRecord) {
    files += 1
    if result.readFailed { readFailures += 1 }
    if result.noDiagnostics { noDiagnostics += 1 }
    if result.strictTypedModule { strictTypedModules += 1 }
    if result.byteEquality { byteEquality += 1 }
    if result.tokenByteEquality { tokenByteEquality += 1 }
    if result.tokenPositions { tokenPositions += 1 }
    if result.traversal { traversal += 1 }
    if result.formatRoundTrip { formatRoundTrip += 1 }
    if result.sourceFormatRoundTrip { sourceFormatRoundTrip += 1 }
    if result.formatStable { formatStable += 1 }
    switch result.edit.status {
    case .verified: edit.verified += 1
    case .failed: edit.failed += 1
    case .noCandidate: edit.noCandidate += 1
    case .notAttempted: edit.notAttempted += 1
    }
    sany[result.sany.status.rawValue, default: 0] += 1
    if let failure = result.firstFailure {
      families[failure.family, default: RankedFamily(family: failure.family, firstPath: result.path, count: 0)]
        .count += 1
      let detail = failure.token ?? ""
      details[
        DetailKey(family: failure.family, detail: detail),
        default: RankedDetail(family: failure.family, detail: detail, firstPath: result.path, count: 0)
      ].count += 1
    }
  }

  var report: Report {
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
      traversal: traversal, formatRoundTrip: formatRoundTrip,
      sourceFormatRoundTrip: sourceFormatRoundTrip, formatStable: formatStable, edit: edit, sany: sany,
      rankedFailureFamilies: familyRanks, rankedFailureDetails: detailRanks
    )
  }
}
