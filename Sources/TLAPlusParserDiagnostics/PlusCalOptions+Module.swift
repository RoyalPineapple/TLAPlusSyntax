//===----------------------------------------------------------------------===//
//
// This source file is part of the TLAPlusSyntax open source project.
//
//===----------------------------------------------------------------------===//

internal import TLAPlusParser

extension PlusCalOptions {
  /// Use the module's `PlusCal options (label)` setting for label diagnostics.
  public init(in module: String) {
    self.init(addsLabels: Parser.plusCalOptions(in: module).addsLabels)
  }
}
