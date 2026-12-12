import Dispatch
import Foundation

func writeStrictScan(
  _ files: [CorpusFile], sany: SANY?, jobs: Int, write: (Data) throws -> Void
) throws {
  let encoder = JSONEncoder()
  encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
  var summary = Summary()

  func emit(_ value: some Encodable) throws {
    var line = try encoder.encode(value)
    line.append(10)
    try write(line)
  }

  func consume(_ validation: FileValidation) throws {
    summary.add(validation.record, source: validation.source)
    try emit(validation.record)
  }

  if jobs == 1 {
    for file in files {
      try consume(validate(file, sany: sany))
    }
  } else {
    for start in stride(from: 0, to: files.count, by: jobs) {
      let count = min(jobs, files.count - start)
      let batch = ValidationBatch(count: count)
      DispatchQueue.concurrentPerform(iterations: count) { index in
        batch.store(validate(files[start + index], sany: sany), at: index)
      }
      // Preserve path order for both JSONL and each ranked failure's first path.
      for index in 0..<count {
        try consume(batch.result(at: index))
      }
    }
  }
  try emit(summary.report)
}

private struct FileValidation: Sendable {
  let record: FileRecord
  let source: Data?
}

private func validate(_ file: CorpusFile, sany: SANY?) -> FileValidation {
  var record = FileRecord(path: file.path, sany: sany == nil ? .disabled : .notAttempted)
  let source = try? Data(contentsOf: file.url)
  if let source {
    let edited = inspect(Array(source), record: &record)
    if let sany, let edited, let module = record.module {
      record.sany = sany.validate(file, original: source, edited: Data(edited), module: module)
    }
  } else {
    record.readFailed = true
  }
  return FileValidation(record: record, source: source)
}

/// Concurrent workers publish one result per slot. The caller reads the batch
/// after all workers return, and only the caller writes to the report.
private final class ValidationBatch: @unchecked Sendable {
  private let lock = NSLock()
  private var results: [FileValidation?]

  init(count: Int) {
    results = Array(repeating: nil, count: count)
  }

  func store(_ result: FileValidation, at index: Int) {
    lock.lock()
    defer { lock.unlock() }
    results[index] = result
  }

  func result(at index: Int) -> FileValidation {
    lock.lock()
    defer { lock.unlock() }
    // concurrentPerform has returned, so every slot contains one result.
    return results[index]!
  }
}
