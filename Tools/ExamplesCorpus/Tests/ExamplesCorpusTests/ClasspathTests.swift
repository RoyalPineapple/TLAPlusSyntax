import Foundation
import Testing

@testable import ExamplesCorpus

@Test func corpusSANYDefaultClasspathUsesOnlyTheToolsJar() throws {
  try withClasspathFiles { _, jar in
    let classpath = try SANYClasspath(toolsJar: jar, tlapsLibraryPath: nil, communityModulesPath: nil)
    #expect(classpath.argument == jar.path)
    #expect(classpath.evidence == nil)
  }
}

@Test func corpusSANYClasspathRecordsOnlyExplicitReferenceLibraries() throws {
  try withClasspathFiles { root, jar in
    let tlaps = root.appendingPathComponent("Proof library")
    let community = root.appendingPathComponent("Community modules")
    let archive = root.appendingPathComponent("CommunityModules-deps.jar")
    for directory in [tlaps, community] {
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    }
    try Data().write(to: archive)
    try Data().write(to: community.appendingPathComponent("Functions.tla"))
    try Data().write(to: tlaps.appendingPathComponent("TLAPS.tla"))

    for provider in [archive, community] {
      let classpath = try SANYClasspath(
        toolsJar: jar, tlapsLibraryPath: tlaps.path, communityModulesPath: provider.path
      )
      let expected = [jar.path, provider.path, tlaps.path]
      #expect(classpath.argument == expected.joined(separator: ":"))
      #expect(classpath.evidence == expected)
      let encoded = try JSONEncoder().encode(SANYReport(status: .accepted, referenceClasspath: classpath.evidence))
      let fields = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
      #expect(fields["referenceClasspath"] as? [String] == expected)
    }
  }
}

@Test func corpusSANYClasspathRejectsAmbiguousPathsAndEmptyLibraries() throws {
  try withClasspathFiles { root, jar in
    for invalid in ["relative.jar", root.path + ":/other.jar", root.path + "/*"] {
      #expect(throws: CorpusError.self) {
        try SANYClasspath(toolsJar: jar, tlapsLibraryPath: nil, communityModulesPath: invalid)
      }
    }
    #expect(throws: CorpusError.self) {
      try SANYClasspath(toolsJar: jar, tlapsLibraryPath: root.path, communityModulesPath: nil)
    }
    #expect(throws: CorpusError.self) {
      try SANYClasspath(toolsJar: jar, tlapsLibraryPath: nil, communityModulesPath: root.path)
    }
    #expect(throws: CorpusError.self) {
      try SANYClasspath(toolsJar: jar, tlapsLibraryPath: jar.path, communityModulesPath: nil)
    }
  }
}

private func withClasspathFiles(_ check: (URL, URL) throws -> Void) throws {
  let files = FileManager.default
  let root = files.temporaryDirectory.resolvingSymlinksInPath()
    .appendingPathComponent("CorpusClasspath-\(UUID().uuidString)")
  try files.createDirectory(at: root, withIntermediateDirectories: false)
  defer { try? files.removeItem(at: root) }
  let jar = root.appendingPathComponent("tla2tools.jar")
  try Data().write(to: jar)
  try check(root, jar)
}
