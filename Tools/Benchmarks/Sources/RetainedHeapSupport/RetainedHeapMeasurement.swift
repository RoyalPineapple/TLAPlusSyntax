#if os(macOS)
import Darwin
import Foundation
#endif

package enum RetainedHeapMeasurement {
  package struct Readings {
    package static let csvHeader = "before_live_bytes,held_live_bytes,after_live_bytes,held_delta_bytes,released_delta_bytes,residual_delta_bytes"

    let before: Int64
    let held: Int64
    let after: Int64

    package var csv: String {
      [before, held, after, held - before, held - after, after - before].map { String($0) }.joined(separator: ",")
    }
  }

  private enum Failure: Error, CustomStringConvertible {
    case requiresMacOS
    case retainedHolder

    var description: String {
      switch self {
      case .requiresMacOS: "--retained-memory requires macOS malloc zone statistics."
      case .retainedHolder: "The syntax holder escaped the measured scope."
      }
    }
  }

  package static func requireAvailable() throws {
    #if !os(macOS)
    throw Failure.requiresMacOS
    #endif
  }

  package static func measure<Value>(
    building build: () throws -> Value, checking check: (Value) throws -> Void
  ) throws -> Readings {
    #if os(macOS)
    let probe = ReleaseProbe<Value>()
    let before = liveBytes()
    let held = try readWhileHeld(building: build, checking: check, probe: probe)
    let after = liveBytes()
    guard probe.owner == nil else { throw Failure.retainedHolder }
    return Readings(before: before, held: held, after: after)
    #else
    throw Failure.requiresMacOS
    #endif
  }

  #if os(macOS)
  private final class Holder<Value> {
    let value: Value
    init(_ value: Value) { self.value = value }
  }

  private final class ReleaseProbe<Value> {
    weak var owner: Holder<Value>?
  }

  // Return only an integer so the caller samples after the holder's release.
  @inline(never)
  private static func readWhileHeld<Value>(
    building build: () throws -> Value, checking check: (Value) throws -> Void, probe: ReleaseProbe<Value>
  ) throws -> Int64 {
    let owner = try autoreleasepool { Holder(try build()) }
    probe.owner = owner
    let live = withExtendedLifetime(owner) { liveBytes() }
    try check(owner.value)
    return live
  }

  @inline(never)
  private static func liveBytes() -> Int64 {
    var stats = malloc_statistics_t()
    malloc_zone_statistics(nil, &stats)
    return Int64(stats.size_in_use)
  }
  #endif
}
