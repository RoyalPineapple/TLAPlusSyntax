import Foundation
import Testing

@testable import ExamplesCorpus

@Test func corpusSANYReportsAnUnresolvedImportedModule() throws {
  let output = """
    Parsing file /tmp/modules/MCBakery.tla
    Parsing file /tmp/modules/Bakery.tla
    Fatal errors while parsing TLA+ spec in file MCBakery.tla
    *** Abort messages: 1
    Cannot find source file for module TLAPS imported in module Bakery.
    """
  let rejection = try #require(
    classifySANYOutput(output, module: "MCBakery", filename: "MCBakery.tla", exit: 255, endedNormally: true)
  )
  #expect(rejection == SANYRejection(reason: .missingModule, missingModule: "TLAPS"))
  let encoded = try JSONEncoder().encode(
    SANYReport(status: .baselineRejected, baselineExit: 255, reason: rejection.reason, missingModule: rejection.missingModule)
  )
  let fields = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
  #expect(fields["status"] as? String == "baselineRejected")
  #expect(fields["reason"] as? String == "missingModule")
  #expect(fields["missingModule"] as? String == "TLAPS")
}

@Test(arguments: [
  (failed: "Root", reason: SANYReport.RejectionReason.rootSyntax),
  (failed: "Imported", reason: SANYReport.RejectionReason.dependencySyntax),
])
func corpusSANYAttributesSyntaxRejectionToTheReportedFile(_ fixture: (
  failed: String, reason: SANYReport.RejectionReason
)) {
  let output = """
    Parsing file /tmp/modules/Root.tla
    Parsing file /tmp/modules/\(fixture.failed).tla
    ***Parse Error***
    Encountered "====" at line 6, column 1 and token ","
    Fatal errors while parsing TLA+ spec in file Root.tla
    Could not parse module \(fixture.failed) from file \(fixture.failed).tla
    """
  let rejection = classifySANYOutput(output, module: "Root", filename: "Root.tla", exit: 255, endedNormally: true)
  #expect(rejection == SANYRejection(reason: fixture.reason))
}

@Test func corpusSANYPreservesTheAcceptanceGate() {
  let root = "Semantic processing of module APChameneos"
  let accepted = root + "\n*** Warnings: 1"
  let semantic = root + "\nSemantic errors:\n*** Errors: 1"
  #expect(classifySANYOutput(
    accepted, module: "APChameneos", filename: "APChameneos.tla", exit: 0, endedNormally: true
  ) == nil)
  #expect(classifySANYOutput(
    semantic, module: "APChameneos", filename: "APChameneos.tla", exit: 0, endedNormally: true
  ) == SANYRejection(reason: .semantic))
  #expect(classifySANYOutput(
    accepted, module: "APChameneos", filename: "APChameneos.tla", exit: 1, endedNormally: true
  ) == SANYRejection(reason: .unknown))
  #expect(classifySANYOutput(
    semantic, module: "APChameneos", filename: "APChameneos.tla", exit: 9, endedNormally: false
  ) == SANYRejection(reason: .unknown))
}

@Test func corpusSANYLeavesAmbiguousDiagnosticsUnknown() {
  let incomplete = """
    Parsing file /tmp/modules/Root.tla
    ***Parse Error***
    Could not parse module Other from file Other.tla
    """
  #expect(classifySANYOutput(
    incomplete, module: "Root", filename: "Root.tla", exit: 255, endedNormally: true
  ) == SANYRejection(reason: .unknown))
  #expect(classifySANYOutput(
    "Cannot find the specified file Root.tla", module: "Root", filename: "Root.tla", exit: 255, endedNormally: true
  ) == SANYRejection(reason: .unknown))
}
