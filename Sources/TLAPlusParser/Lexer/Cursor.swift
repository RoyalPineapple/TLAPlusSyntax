//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2014 - 2023 Apple Inc. and the Swift project authors
// Licensed under Apache License v2.0 with Runtime Library Exception
//
// See https://swift.org/LICENSE.txt for license information
// See https://swift.org/CONTRIBUTORS.txt for the list of Swift project authors
//
// Adapted for TLAPlusSyntax from swift-syntax 604.0.0.
//
//===----------------------------------------------------------------------===//

#if compiler(>=6)
@_spi(RawSyntax) @_spi(BumpPtrAllocator) internal import TLAPlusSyntax
#else
@_spi(RawSyntax) @_spi(BumpPtrAllocator) import TLAPlusSyntax
#endif

// The lexer follows the token rules of SANY's tla+.jj at tlaplus 5e4bb0c.
// JavaCC picks the longest match among all token rules and breaks ties by
// declaration order (keywords before identifiers); `lexNormal` does the same.
// Upstream's Swift-specific lexing (string interpolation, regex literals, raw
// strings, editor placeholders, conflict markers, operator boundness) is not
// taken.

extension Lexer.Cursor {
  /// Because the lexer lexes tokens lazily it doesn't carry any state in its
  /// current call stack. Instead, we model the lexer state by an explicit state
  /// stack.
  ///
  /// SANY lexes in two modes: before the first `---- MODULE` header it skips
  /// every character (DEFAULT mode), inside the module it lexes TLA+ (SPEC
  /// mode). Text outside the module is module prose.
  enum State: Equatable {
    /// Normal top-level lexing mode
    case normal

    /// Before the module header: the leading trivia of the next token is all
    /// text up to `----` `-`* ` `* `MODULE`, as one module prose piece.
    case beforeModule

    /// At the outermost module's closing `====`, which has no trailing trivia.
    /// The parser enters this state; the lexer then moves to `afterModule`.
    case closingModule

    /// After the outermost module: the rest of the file is the leading trivia
    /// of the end-of-file token, as one module prose piece.
    case afterModule

    /// Inside a PlusCal algorithm, which the parser enters at `--algorithm`.
    /// Tokens are TLA+ tokens, plus `;`, `:=` and `||`, and pcal's reserved
    /// words are keywords (see `lexPlusCal`).
    case plusCal

    /// The mode in which leading trivia should be lexed for this state or `nil`
    /// if no trivia should be lexed.
    func leadingTriviaLexingMode(cursor: Lexer.Cursor) -> TriviaLexingMode? {
      switch self {
      case .normal, .closingModule, .plusCal: return .normal
      case .beforeModule: return .moduleProse
      case .afterModule: return .restOfFile
      }
    }

    /// The mode in which trailing trivia should be lexed for this state or `nil`
    /// if no trivia should be lexed.
    func trailingTriviaLexingMode(cursor: Lexer.Cursor) -> TriviaLexingMode? {
      switch self {
      case .normal, .beforeModule, .plusCal: return .noNewlines
      case .closingModule, .afterModule: return nil
      }
    }
  }

  /// A data structure that holds the state stack entries in the lexer. It is
  /// optimized for situations where there's at most one state on the stack
  /// (in addition to the bottom `normal` mode) and to not create any ARC
  /// traffic.
  ///
  /// It does this by representing the bottom `normal` state implicitly and
  /// storing one additional state inline. If the stack needs to contain more
  /// entries, the required memory is allocated in a bump allocator that is
  /// expected to outlive the stack.
  struct StateStack {
    private var topState: State? = nil
    private var stateStack: UnsafeBufferPointer<State>? = nil

    var currentState: State {
      return topState ?? .normal
    }

    mutating func perform(stateTransition: Lexer.StateTransition, stateAllocator: BumpPtrAllocator) {
      switch stateTransition {
      case .push(let newState):
        if let topState {
          if let stateStack = stateStack {
            let newStateStack = stateAllocator.allocate(State.self, count: stateStack.count + 1)
            let (_, existingStateStackEndIndex) = newStateStack.initialize(from: stateStack)
            newStateStack[existingStateStackEndIndex] = topState
            self.stateStack = UnsafeBufferPointer(newStateStack)
          } else {
            let newStateStack = stateAllocator.allocate(State.self, count: 1)
            newStateStack[0] = topState
            self.stateStack = UnsafeBufferPointer(newStateStack)
          }
        }
        topState = newState
      case .replace(let newState):
        topState = newState
      case .pop:
        if let stateStack {
          topState = stateStack.last!
          if stateStack.count == 1 {
            self.stateStack = nil
          } else {
            self.stateStack = UnsafeBufferPointer(start: stateStack.baseAddress, count: stateStack.count - 1)
          }
        } else {
          topState = nil
        }
      }
    }

    /// See `Lexer.Cursor.hasProgressed(comparedTo:)`.
    fileprivate func hasProgressed(comparedTo other: StateStack) -> Bool {
      return currentState != other.currentState || stateStack?.count != other.stateStack?.count
    }
  }

  /// An error that was discovered in a lexeme while lexing it.
  struct LexingDiagnostic {
    let kind: TokenDiagnostic.Kind
    /// The position in the token at which the diagnostic is.
    let position: Lexer.Cursor.Position

    init(_ kind: TokenDiagnostic.Kind, position: Lexer.Cursor.Position) {
      self.kind = kind
      self.position = position
    }

    init(_ kind: TokenDiagnostic.Kind, position: Lexer.Cursor) {
      self.init(kind, position: position.position)
    }

    func tokenDiagnostic(tokenStart: Lexer.Cursor) -> TokenDiagnostic {
      return TokenDiagnostic(kind, byteOffset: tokenStart.position.distance(to: position))
    }
  }
}

extension Lexer {
  /// A pointer into the input source text.
  ///
  /// A ``Lexer/Cursor`` contains the lexer's scanning and analysis interface.
  /// Lexing is afforded a single byte of look-behind that is carried by the
  /// cursor and updated when the cursor advances. A cursor is a safe interface
  /// to reading bytes from an input buffer: all accesses to its input are
  /// bounds-checked.
  struct Cursor {
    struct Position {
      var input: UnsafeBufferPointer<UInt8>
      var previous: UInt8
    }
    var position: Position

    var experimentalFeatures: Parser.ExperimentalFeatures

    /// If we have already lexed a token, the kind of the previously lexed token
    var previousTokenKind: RawTokenKind?

    /// If we have already lexed a token, stores whether the previous lexeme‘s ending contains a newline.
    var previousLexemeTrailingNewlinePresence: NewlinePresence?

    /// If the `previousTokenKind` is `.keyword`, the keyword kind. Otherwise
    /// `nil`.
    var previousKeyword: Keyword?

    private var stateStack: StateStack = StateStack()

    init(input: UnsafeBufferPointer<UInt8>, previous: UInt8, experimentalFeatures: Parser.ExperimentalFeatures) {
      self.position = Position(input: input, previous: previous)
      self.experimentalFeatures = experimentalFeatures
    }

    /// Returns `true` if this cursor is sufficiently different to `other` in a way that indicates that the lexer has
    /// made progress.
    ///
    /// This is the case if the lexer advanced its position in the source file or if it has performed a state
    /// transition.
    func hasProgressed(comparedTo other: Cursor) -> Bool {
      return position.input.baseAddress != other.position.input.baseAddress
        || stateStack.hasProgressed(comparedTo: other.stateStack)
    }

    var input: UnsafeBufferPointer<UInt8> { position.input }
    var previous: UInt8 { position.previous }

    var currentState: State {
      stateStack.currentState
    }

    mutating func perform(stateTransition: Lexer.StateTransition, stateAllocator: BumpPtrAllocator) {
      self.stateStack.perform(stateTransition: stateTransition, stateAllocator: stateAllocator)
    }

    func starts(with possiblePrefix: SyntaxText) -> Bool {
      return self.input.starts(with: possiblePrefix)
    }

    var pointer: UnsafePointer<UInt8> {
      self.position.pointer
    }
    func distance(to other: Self) -> Int {
      self.position.distance(to: other.position)
    }

    var isAtEndOfFile: Bool {
      self.position.isAtEndOfFile
    }

    var isAtStartOfFile: Bool {
      self.position.isAtStartOfFile
    }

    /// Debug function to print the remaining source text to be lexed.
    var debugRemainingText: SyntaxText {
      return SyntaxText(baseAddress: input.baseAddress, count: input.count)
    }
  }

  enum StateTransition {
    /// Push a new state onto the state stack
    case push(newState: Cursor.State)

    /// Replace the current state on the state stack by `newState`
    case replace(newState: Cursor.State)
    /// Pop a single state from the state stack.
    case pop
  }

  struct Result {
    let tokenKind: RawTokenKind
    let flags: Lexer.Lexeme.Flags
    /// The error kind and the cursor pointing to the character at which the
    /// diagnostic occurred.
    let error: Cursor.LexingDiagnostic?
    let stateTransition: StateTransition?
    /// If set, overrides the trailing trivia lexing mode of the current state
    /// for this lexeme.
    let trailingTriviaLexingMode: Lexer.Cursor.TriviaLexingMode?

    /// If `tokenKind` is `.keyword`, the kind of keyword produced, otherwise
    /// `nil`.
    let keywordKind: Keyword?
    /// Indicates whether the end of the lexed token text contains a newline.
    let trailingNewlinePresence: Lexer.Cursor.NewlinePresence

    private init(
      _ tokenKind: RawTokenKind,
      flags: Lexer.Lexeme.Flags,
      error: Cursor.LexingDiagnostic?,
      stateTransition: StateTransition?,
      trailingTriviaLexingMode: Lexer.Cursor.TriviaLexingMode?,
      keywordKind: Keyword?,
      trailingNewlinePresence: Lexer.Cursor.NewlinePresence
    ) {
      self.tokenKind = tokenKind
      self.flags = flags
      self.error = error
      self.stateTransition = stateTransition
      self.trailingTriviaLexingMode = trailingTriviaLexingMode
      self.keywordKind = keywordKind
      self.trailingNewlinePresence = trailingNewlinePresence
    }

    /// Create a lexer result. Note that keywords should use `Result.keyword`
    /// instead.
    init(
      _ tokenKind: RawTokenKind,
      flags: Lexer.Lexeme.Flags = [],
      error: Cursor.LexingDiagnostic? = nil,
      stateTransition: StateTransition? = nil,
      trailingTriviaLexingMode: Lexer.Cursor.TriviaLexingMode? = nil,
      trailingNewlinePresence: Lexer.Cursor.NewlinePresence = .absent
    ) {
      precondition(tokenKind != .keyword, "Use Result.keyword instead")
      self.init(
        tokenKind,
        flags: flags,
        error: error,
        stateTransition: stateTransition,
        trailingTriviaLexingMode: trailingTriviaLexingMode,
        keywordKind: nil,
        trailingNewlinePresence: trailingNewlinePresence
      )
    }

    /// Produce a lexer result for a given keyword.
    static func keyword(_ kind: Keyword) -> Self {
      Self(
        .keyword,
        flags: [],
        error: nil,
        stateTransition: nil,
        trailingTriviaLexingMode: nil,
        keywordKind: kind,
        trailingNewlinePresence: .absent
      )
    }
  }
}

extension Lexer.Cursor.Position {
  var pointer: UnsafePointer<UInt8> {
    self.input.baseAddress!
  }

  func distance(to other: Self) -> Int {
    self.pointer.distance(to: other.pointer)
  }

  var isAtEndOfFile: Bool {
    self.input.isEmpty
  }

  var isAtStartOfFile: Bool {
    !self.input.isEmpty && self.previous == "\0"
  }
}

// MARK: - Entry point

extension Lexer.Cursor {
  mutating func nextToken(sourceBufferStart: Lexer.Cursor, stateAllocator: BumpPtrAllocator) -> Lexer.Lexeme {
    let cursor = self
    // Leading trivia.
    let leadingTriviaStart = self
    let newlineInLeadingTrivia: NewlinePresence
    var diagnostic: TokenDiagnostic? = nil
    var flags: Lexer.Lexeme.Flags = []
    if let leadingTriviaMode = self.currentState.leadingTriviaLexingMode(cursor: self) {
      let triviaResult = self.lexTrivia(mode: leadingTriviaMode)
      newlineInLeadingTrivia = triviaResult.newlinePresence
      diagnostic = TokenDiagnostic(combining: diagnostic, triviaResult.error?.tokenDiagnostic(tokenStart: cursor))
      if leadingTriviaMode == .moduleProse || leadingTriviaMode == .restOfFile {
        flags.insert(.leadingTriviaIsModuleProse)
      }
    } else {
      newlineInLeadingTrivia = .absent
    }

    // Token text.
    let textStart = self

    let result: Lexer.Result
    switch currentState {
    case .normal:
      result = lexNormal()
    case .beforeModule:
      // The header's dashes are lexed normally, then SPEC mode begins.
      result = lexNormal()
      self.stateStack.perform(stateTransition: .pop, stateAllocator: stateAllocator)
    case .closingModule:
      result = lexNormal()
      self.stateStack.perform(stateTransition: .replace(newState: .afterModule), stateAllocator: stateAllocator)
    case .afterModule:
      precondition(self.isAtEndOfFile)
      result = Lexer.Result(.endOfFile)
    case .plusCal:
      result = lexPlusCal()
    }

    flags.formUnion(result.flags)
    if newlineInLeadingTrivia == .present {
      flags.insert(.isAtStartOfLine)
    }
    if let previousLexemeTrailingNewlinePresence, previousLexemeTrailingNewlinePresence == .present {
      flags.insert(.isAtStartOfLine)
    }

    self.previousLexemeTrailingNewlinePresence = result.trailingNewlinePresence

    if let stateTransition = result.stateTransition {
      self.stateStack.perform(stateTransition: stateTransition, stateAllocator: stateAllocator)
    }

    // Trailing trivia.
    let trailingTriviaStart = self
    if let trailingTriviaMode = result.trailingTriviaLexingMode ?? currentState.trailingTriviaLexingMode(cursor: self) {
      let triviaResult = self.lexTrivia(mode: trailingTriviaMode)
      self.previousLexemeTrailingNewlinePresence = triviaResult.newlinePresence
      diagnostic = TokenDiagnostic(combining: diagnostic, triviaResult.error?.tokenDiagnostic(tokenStart: cursor))
    }

    diagnostic = TokenDiagnostic(combining: diagnostic, result.error?.tokenDiagnostic(tokenStart: cursor))

    let lexeme = Lexer.Lexeme(
      tokenKind: result.tokenKind,
      flags: flags,
      diagnostic: diagnostic,
      start: leadingTriviaStart.pointer,
      leadingTriviaLength: leadingTriviaStart.distance(to: textStart),
      textLength: textStart.distance(to: trailingTriviaStart),
      trailingTriviaLength: trailingTriviaStart.distance(to: self),
      cursor: cursor
    )
    self.previousTokenKind = result.tokenKind
    self.previousKeyword = result.keywordKind

    return lexeme
  }
}

// MARK: - Peeking

struct CharacterByte: ExpressibleByUnicodeScalarLiteral, ExpressibleByIntegerLiteral {
  let value: UInt8

  init(unicodeScalarLiteral value: Unicode.Scalar) {
    self.value = UInt8(ascii: value)
  }

  init(integerLiteral value: UInt8) {
    self.value = value
  }
}

extension Lexer.Cursor {
  func peek(at offset: Int = 0) -> UInt8? {
    precondition(offset >= 0)
    guard offset < self.input.count else {
      return nil
    }
    return self.input[offset]
  }

  /// Same as `advanceValidatingUTF8Character` but without advancing the cursor.
  func peekScalar() -> Unicode.Scalar? {
    var tmp = self
    return tmp.advanceValidatingUTF8Character()
  }

  /// Peeks back `offset` bytes.
  /// `bufferBegin` is the start of the source file buffer to guard that we are
  /// not dereferencing a pointer that points before the source buffer.
  func peekBack(by offset: Int, bufferBegin: Lexer.Cursor) -> UInt8? {
    guard let bufferBaseAddress = bufferBegin.input.baseAddress,
      let selfBaseAddress = self.input.baseAddress
    else {
      return nil
    }
    guard bufferBaseAddress <= selfBaseAddress - offset else {
      return nil
    }
    return selfBaseAddress.advanced(by: -offset).pointee
  }

  // MARK: Positive matches

  /// Returns `true` if we are not at the end of the file and the character at
  /// offset `offset` is `character`.
  func `is`(offset: Int = 0, at character: CharacterByte) -> Bool {
    guard let peeked = self.peek(at: offset) else {
      return false
    }
    return peeked == character.value
  }

  /// Returns `true` if we are not at the end of the file and the character at
  /// offset `offset` is `character1` or `character2`.
  func `is`(offset: Int = 0, at character1: CharacterByte, _ character2: CharacterByte) -> Bool {
    guard let peeked = self.peek(at: offset) else {
      return false
    }
    return peeked == character1.value || peeked == character2.value
  }

  /// Returns `true` if we are not at the end of the file and the character at
  /// offset `offset` is `character1`, `character2`, or `character3`.
  func `is`(
    offset: Int = 0,
    at character1: CharacterByte,
    _ character2: CharacterByte,
    _ character3: CharacterByte
  ) -> Bool {
    guard let peeked = self.peek(at: offset) else {
      return false
    }
    return peeked == character1.value || peeked == character2.value || peeked == character3.value
  }

  // MARK: Negative matches

  /// Returns `true` if we are not at the end of the file and the character at
  /// offset `offset` is not `character`.
  func `is`(offset: Int = 0, notAt character: CharacterByte) -> Bool {
    guard let peeked = self.peek(at: offset) else {
      return false
    }
    return peeked != character.value
  }

  /// Returns `true` if we are not at the end of the file and the character at
  /// offset `offset` is neither `character1` nor `character2`.
  func `is`(offset: Int = 0, notAt character1: CharacterByte, _ character2: CharacterByte) -> Bool {
    guard let peeked = self.peek(at: offset) else {
      return false
    }
    return peeked != character1.value && peeked != character2.value
  }

  /// Returns `true` if we are not at the end of the file and the character at
  /// offset `offset` is neither `character1` nor `character2` nor `character3`.
  func `is`(
    offset: Int = 0,
    notAt character1: CharacterByte,
    _ character2: CharacterByte,
    _ character3: CharacterByte
  ) -> Bool {
    guard let peeked = self.peek(at: offset) else {
      return false
    }
    return peeked != character1.value && peeked != character2.value && peeked != character3.value
  }

  // MARK: Misc

  /// Returns the text from `self` to `other`.
  func text(upTo other: Lexer.Cursor) -> SyntaxText {
    let count = other.input.baseAddress! - self.input.baseAddress!
    precondition(count >= 0)
    return SyntaxText(baseAddress: self.input.baseAddress, count: count)
  }
}

// MARK: - Advancing the cursor

extension Lexer.Cursor.Position {
  /// If there is a character in the input, and return it, advancing the cursor.
  /// If the end of the input is reached, return `nil`.
  mutating func advance() -> UInt8? {
    var input = self.input[...]
    guard let c = input.popFirst() else {
      return nil  // end of input
    }
    self.previous = c
    self.input = UnsafeBufferPointer(rebasing: input)
    return c
  }

  /// Advance the cursor position by `n` bytes. The offset must be valid.
  func advanced(by n: Int) -> Self {
    precondition(n > 0)
    precondition(n <= self.input.count)
    var input = self.input.dropFirst(n - 1)
    let c = input.removeFirst()
    return .init(input: UnsafeBufferPointer(rebasing: input), previous: c)
  }
}

extension Lexer.Cursor {
  /// If there is a character in the input, and return it, advancing the cursor.
  /// If the end of the input is reached, return `nil`.
  mutating func advance() -> UInt8? {
    self.position.advance()
  }

  /// If the current character is `matching`, advance the cursor and return `true`.
  /// Otherwise, this is a no-op and returns `false`.
  mutating func advance(matching: CharacterByte) -> Bool {
    if self.is(at: matching) {
      _ = self.advance()
      return true
    } else {
      return false
    }
  }

  /// If the current character is `matching`, advance the cursor and return `true`.
  /// Otherwise, this is a no-op and returns `false`.
  mutating func advance(matching character1: CharacterByte, _ character2: CharacterByte) -> Bool {
    if self.is(at: character1) || self.is(at: character2) {
      _ = self.advance()
      return true
    } else {
      return false
    }
  }

  /// If the current character is in `matching`, advance the cursor and return `true`.
  /// Otherwise, this is a no-op and returns `false`.
  @_disfavoredOverload  // favor the stamped out copies
  mutating func advance(matching characters: CharacterByte...) -> Bool {
    if characters.contains(where: { self.is(at: $0) }) {
      _ = self.advance()
      return true
    } else {
      return false
    }
  }

  /// If the current character matches `predicate`, consume it and return `true`.
  /// Otherwise, this is a no-op and returns `false`.
  mutating func advance(if predicate: (Unicode.Scalar) -> Bool) -> Bool {
    guard !self.isAtEndOfFile else {
      return false
    }

    var tmp = self
    guard let c = tmp.advanceValidatingUTF8Character() else {
      return false
    }

    if predicate(c) {
      self = tmp
      return true
    } else {
      return false
    }
  }

  /// Advance the cursor while `predicate` is satisfied.
  mutating func advance(while predicate: (Unicode.Scalar) -> Bool) {
    while self.advance(if: predicate) {}
  }

  mutating func advanceToEndOfLine() {
    while self.is(notAt: "\n", "\r") {
      _ = self.advance()
    }
  }

  /// Advances over a `(*` comment, which nests as in SANY (`bracketCount`).
  /// Assumes that the cursor is currently pointing at the `*` of the opening `(*`.
  mutating func advanceToEndOfParenStarComment(parenPosition: Lexer.Cursor) -> TriviaResult {
    precondition(self.previous == "(")
    // Advance over the * so that `(*)` does not close its own opener.
    let consumedStar = self.advance(matching: "*")
    precondition(consumedStar)

    var depth = 1
    var newlinePresence = NewlinePresence.absent
    var error: LexingDiagnostic? = nil

    LOOP: while true {
      switch self.advance() {
      case "*":
        // Check for a '*)'
        if self.advance(matching: ")") {
          depth -= 1
          if depth == 0 {
            break LOOP
          }
        }
      case "(":
        // Check for a '(*'
        if self.advance(matching: "*") {
          depth += 1
        }
      case "\n", "\r":
        newlinePresence = .present
        continue
      case nil:
        error = LexingDiagnostic(.unterminatedBlockComment, position: parenPosition)
        break LOOP
      case .some:
        continue
      }
    }

    return TriviaResult(newlinePresence: newlinePresence, error: error)
  }

  /// Read a single UTF-8 scalar, which may span multiple bytes.
  /// Returns `nil` if
  ///  - The cursor is at the end of the buffer or reaches the end of the buffer
  ///    while reading the character
  ///  - The cursor is currently placed at an invalid UTF-8 byte sequence. In
  ///    that case bytes are consumed until we reach the next start of a UTF-8
  ///    character.
  mutating func advanceValidatingUTF8Character() -> Unicode.Scalar? {
    return Unicode.Scalar.lexing(advance: { self.advance() }, peek: { self.peek(at: 0) })
  }
}

// MARK: - Trivia

extension Lexer.Cursor {
  enum NewlinePresence {
    case absent
    case present
  }

  enum TriviaLexingMode {
    /// Lex all trivia
    case normal
    /// Don't lex newlines (`\r` and `\r`) as trivia
    case noNewlines
    /// Everything up to the next module header (`----` `-`* ` `* `MODULE`),
    /// as SANY's DEFAULT mode skips it.
    case moduleProse
    /// Everything up to the end of the file.
    case restOfFile
  }

  struct TriviaResult {
    let newlinePresence: NewlinePresence
    let error: LexingDiagnostic?
  }

  fileprivate mutating func lexTrivia(mode: TriviaLexingMode) -> TriviaResult {
    switch mode {
    case .moduleProse:
      var newlinePresence = NewlinePresence.absent
      while !self.isAtEndOfFile && !self.isAtModuleHeader() {
        if self.is(at: "\n", "\r") {
          newlinePresence = .present
        }
        _ = self.advance()
      }
      return TriviaResult(newlinePresence: newlinePresence, error: nil)
    case .restOfFile:
      var newlinePresence = NewlinePresence.absent
      while let byte = self.advance() {
        if byte == UInt8(ascii: "\n") || byte == UInt8(ascii: "\r") {
          newlinePresence = .present
        }
      }
      return TriviaResult(newlinePresence: newlinePresence, error: nil)
    case .normal, .noNewlines:
      break
    }

    var newlinePresence = NewlinePresence.absent
    var error: LexingDiagnostic? = nil

    while true {
      let start = self

      switch self.advance() {
      // 'continue' - the character is a part of the trivia.
      // 'break' - the character should a part of token text.
      case nil:
        break
      case "\n":
        if mode == .noNewlines {
          break
        }
        newlinePresence = .present
        continue
      case "\r":
        if mode == .noNewlines {
          break
        }
        newlinePresence = .present
        continue

      case " ":
        continue
      case "\t":
        continue
      case "\\":
        // `\*` starts a line comment.
        if self.is(at: "*") {
          self.advanceToEndOfLine()
          continue
        }
        break
      case "(":
        // `(*` starts a block comment.
        if self.is(at: "*") {
          let commentResult = self.advanceToEndOfParenStarComment(parenPosition: start)
          if commentResult.newlinePresence == .present {
            newlinePresence = .present
          }
          error = error ?? commentResult.error
          continue
        }
        break
      case 0xEF:
        if self.is(at: 0xBB), self.is(offset: 1, at: 0xBF) {
          // BOM marker.
          _ = self.advance()
          _ = self.advance()
          continue
        }

        fallthrough
      default:
        // `lexUnknown` expects that the first character has not been consumed yet.
        self = start
        // In an algorithm, `;`, `≔` and `‖` start PlusCal tokens.
        if self.currentState == .plusCal,
          Self.plusCalPunctuation.contains(where: { self.input.starts(with: $0.0.utf8) })
        {
          break
        }
        if case .trivia(let unknownError) = self.lexUnknown() {
          error = error ?? unknownError
          continue
        } else {
          break
        }
      }

      // `break` means the character was not a trivia. Reset the cursor and
      // return the result.
      self = start
      return TriviaResult(newlinePresence: newlinePresence, error: error)
    }
  }

  /// Whether the cursor is at SANY's `BEGIN_MODULE`: `----` `-`* ` `* `MODULE`.
  func isAtModuleHeader() -> Bool {
    var tmp = self
    var dashes = 0
    while tmp.advance(matching: "-") {
      dashes += 1
    }
    guard dashes >= 4 else {
      return false
    }
    while tmp.advance(matching: " ") {}
    return tmp.starts(with: "MODULE")
  }
}

// MARK: - Tokens

extension Lexer.Cursor {
  /// Lexes one token in SANY's SPEC mode, taking the longest match among the
  /// token rules of tla+.jj.
  private mutating func lexNormal() -> Lexer.Result {
    let start = self
    guard let first = self.peek() else {
      return Lexer.Result(.endOfFile)
    }

    // Identifiers, keywords, numbers and `_`, and SANY's BAND/BOR tokens.
    if Self.isWordByte(first) {
      return self.lexWord()
    }

    var bestLength = 0
    var best: Lexer.Result? = nil
    func consider(_ length: Int, _ result: @autoclosure () -> Lexer.Result) {
      if length > bestLength {
        bestLength = length
        best = result()
      }
    }

    // `----`… and `====`…: SEPARATOR and END_MODULE.
    if first == UInt8(ascii: "-") || first == UInt8(ascii: "=") {
      var count = 0
      while self.peek(at: count) == first {
        count += 1
      }
      if count >= 4 {
        consider(count, Lexer.Result(first == UInt8(ascii: "-") ? .separator : .moduleEnd))
      }
    }

    // Fixed spellings: keywords written with symbols, punctuation and operators.
    if let (length, kind) = FixedTokens.longestMatch(in: self.input) {
      consider(length, Lexer.Result(kind))
    }

    switch first {
    case UInt8(ascii: "\\"):
      // NUMBER_LITERAL with a base: `\b`, `\o`, `\h`.
      if let length = Self.basedNumberLength(self.input) {
        consider(length, Lexer.Result(.integerLiteral))
      }
    case UInt8(ascii: "\""):
      var tmp = self
      let result = tmp.lexStringLiteral()
      consider(self.distance(to: tmp), result)
    case UInt8(ascii: "<"):
      if let length = Self.proofStepLength(self.input) {
        consider(length, Lexer.Result(.proofStepLabel))
      }
    default:
      break
    }

    if let best {
      self.position.input = UnsafeBufferPointer(rebasing: self.input[bestLength...])
      self.position.previous = start.input[bestLength - 1]
      return best
    }

    // `@` and the number sets are identifiers.
    var tmp = self
    if let scalar = tmp.advanceValidatingUTF8Character(), scalar == "@" || Self.numberSetScalars.contains(scalar) {
      self = tmp
      return Lexer.Result(.identifier)
    }

    switch self.lexUnknown() {
    case .lexemeContents(let result) where result.tokenKind == .stringLiteral:
      return result
    case .lexemeContents:
      // The character can start a token, but no token starting here
      // matched (a lone `?` is a prefix of `??` only). Consume it so the
      // token is never empty.
      var tmp = self
      _ = tmp.advanceValidatingUTF8Character()
      self = tmp
      return Lexer.Result(.unknown, error: LexingDiagnostic(.invalidCharacter, position: start))
    case .trivia(let error):
      // Unknown characters at the start of a token are their own token.
      return Lexer.Result(.unknown, error: error)
    }
  }

  /// Lexes a token of a PlusCal algorithm, as pcal's Tokenize does.
  ///
  /// The tokens are TLA+ tokens, except that `;`, `:=` (`≔`) and `||` (`‖`)
  /// are tokens of their own, and that the words pcal's `IsDelimiter` lists
  /// are keywords unless they follow `.`, `[` or `,`, where they can be a
  /// record field. pcal ends an expression at those words, so a TLA+
  /// expression in an algorithm ends there too.
  private mutating func lexPlusCal() -> Lexer.Result {
    let start = self
    for (spelling, kind) in Self.plusCalPunctuation where self.input.starts(with: spelling.utf8) {
      self.advance(by: spelling.utf8.count)
      return Lexer.Result(kind)
    }
    // pcal's Tokenize knows the Unicode symbols of PcalBuiltInSymbols, which
    // lack SANY's `∷`; anything else is an "Illegal lexeme".
    if self.input.starts(with: "∷".utf8) {
      self.advance(by: "∷".utf8.count)
      return Lexer.Result(.unknown, error: LexingDiagnostic(.invalidCharacter, position: start))
    }
    let result = self.lexNormal()
    guard result.tokenKind == .identifier else {
      return result
    }
    switch self.previousTokenKind {
    case .period, .leftSquare, .comma:
      return result
    default:
      break
    }
    let text = SyntaxText(baseAddress: start.pointer, count: start.distance(to: self))
    if let keyword = Keyword(text), Self.plusCalReservedWords.contains(keyword) {
      return .keyword(keyword)
    }
    return result
  }

  /// PlusCal's punctuation that TLA+ does not have, or lexes as operators.
  static let plusCalPunctuation: [(String, RawTokenKind)] = [
    (";", .semicolon), (":=", .colonEquals), ("≔", .colonEquals), ("||", .doubleBar), ("‖", .doubleBar),
  ]

  /// The words of pcal's `Tokenize.IsDelimiter`.
  static let plusCalReservedWords: Set<Keyword> = [
    .do, .then, .begin, .variable, .variables, .end, .else, .elsif, .if, .either, .or, .while, .with, .call,
    .return, .goto, .print, .assert, .skip, .procedure, .define, .process, .fair,
  ]

  /// Prefix operators spelled as words (op_112 to op_116).
  static let prefixOperatorWords: [SyntaxText] = ["ENABLED", "UNCHANGED", "SUBSET", "UNION", "DOMAIN"]

  static let numberSetScalars: Set<Unicode.Scalar> = ["ℕ", "ℤ", "ℝ"]

  static func isLetter(_ byte: UInt8) -> Bool {
    (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(byte) || (UInt8(ascii: "A")...UInt8(ascii: "Z")).contains(byte)
  }

  static func isDigit(_ byte: UInt8) -> Bool {
    (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte)
  }

  static func isWordByte(_ byte: UInt8) -> Bool {
    isLetter(byte) || isDigit(byte) || byte == UInt8(ascii: "_")
  }

  /// Lexes a run of letters, digits and `_` by SANY's IDENTIFIER cases
  /// (CASE0 to CASEN), NUMBER_LITERAL, `_`, `WF_` and `SF_`.
  private mutating func lexWord() -> Lexer.Result {
    let start = self
    var run = 0
    var hasLetter = false
    var hasUnderscore = false
    while let byte = self.peek(at: run), Self.isWordByte(byte) {
      hasLetter = hasLetter || Self.isLetter(byte)
      hasUnderscore = hasUnderscore || byte == UInt8(ascii: "_")
      run += 1
    }
    let first = self.peek()!

    // `WF_` and `SF_` are tokens of their own, longer than the `WF` and `SF`
    // an identifier (CASE3) could match.
    if (first == UInt8(ascii: "W") || first == UInt8(ascii: "S")), self.peek(at: 1) == UInt8(ascii: "F"),
      self.peek(at: 2) == UInt8(ascii: "_")
    {
      self.advance(by: 3)
      return .keyword(first == UInt8(ascii: "W") ? .WF_ : .SF_)
    }

    // BAND and BOR (`x./\`, `x.\/`, CASE1c/2c/6c and CASE1b/2b/6b): SANY's
    // lexer has them, its grammar never accepts them.
    if !hasUnderscore, self.peek(at: run) == UInt8(ascii: "."),
      (self.peek(at: run + 1) == UInt8(ascii: "/") && self.peek(at: run + 2) == UInt8(ascii: "\\"))
        || (self.peek(at: run + 1) == UInt8(ascii: "\\") && self.peek(at: run + 2) == UInt8(ascii: "/")),
      !(first == UInt8(ascii: "W") || first == UInt8(ascii: "S")) || (run >= 2 && self.peek(at: 1) != UInt8(ascii: "F"))
    {
      self.advance(by: run + 3)
      return Lexer.Result(.unknown, error: LexingDiagnostic(.invalidCharacter, position: start))
    }

    let length: Int
    let result: Lexer.Result
    if hasLetter {
      // Every IDENTIFIER case matches the whole run once it contains a letter.
      length = run
      let text = SyntaxText(baseAddress: start.pointer, count: run)
      if let keyword = Keyword(text), keyword.isLexerClassified {
        result = .keyword(keyword)
      } else if Self.prefixOperatorWords.contains(text) {
        result = Lexer.Result(.prefixOperator)
      } else {
        result = Lexer.Result(.identifier)
      }
    } else if Self.isDigit(first) {
      // NUMBER_LITERAL: the leading digits.
      var digits = 0
      while let byte = self.peek(at: digits), Self.isDigit(byte) {
        digits += 1
      }
      length = digits
      result = Lexer.Result(.integerLiteral)
    } else {
      // A lone `_`.
      length = 1
      result = Lexer.Result(.underscore)
    }
    self.advance(by: length)
    return result
  }

  /// The length of a `\b`, `\o` or `\h` number at the start of `input`.
  static func basedNumberLength(_ input: UnsafeBufferPointer<UInt8>) -> Int? {
    guard input.count >= 3, input[0] == UInt8(ascii: "\\") else {
      return nil
    }
    let accepts: (UInt8) -> Bool
    switch input[1] {
    case UInt8(ascii: "b"), UInt8(ascii: "B"):
      accepts = { $0 == UInt8(ascii: "0") || $0 == UInt8(ascii: "1") }
    case UInt8(ascii: "o"), UInt8(ascii: "O"):
      accepts = { (UInt8(ascii: "0")...UInt8(ascii: "7")).contains($0) }
    case UInt8(ascii: "h"), UInt8(ascii: "H"):
      accepts = {
        isDigit($0) || (UInt8(ascii: "a")...UInt8(ascii: "f")).contains($0)
          || (UInt8(ascii: "A")...UInt8(ascii: "F")).contains($0)
      }
    default:
      return nil
    }
    var length = 2
    while length < input.count, accepts(input[length]) {
      length += 1
    }
    return length > 2 ? length : nil
  }

  /// The length of SANY's proof step lexemes at the start of `input`:
  ///
  ///     ProofStepLexeme:         "<" DIGIT+ ">" (LETTER | DIGIT | "_")+
  ///     ProofImplicitStepLexeme: "<" ("+" | "*") ">" (LETTER | DIGIT)+
  ///     ProofStepDotLexeme:      "<" (DIGIT+ | "+" | "*") ">" (LETTER | DIGIT | "_")+ "."+
  ///     BareLevelLexeme:         "<" (DIGIT+ | "+" | "*") ">"
  ///     UnnumberedStepLexeme:    "<" (DIGIT+ | "+" | "*") ">" ("*" "."* | "-" "."* | "."+)
  static func proofStepLength(_ input: UnsafeBufferPointer<UInt8>) -> Int? {
    func at(_ index: Int) -> UInt8? { index < input.count ? input[index] : nil }
    guard at(0) == UInt8(ascii: "<") else {
      return nil
    }
    var index = 1
    let isImplicit: Bool
    if at(1) == UInt8(ascii: "+") || at(1) == UInt8(ascii: "*") {
      isImplicit = true
      index = 2
    } else {
      isImplicit = false
      while let byte = at(index), isDigit(byte) {
        index += 1
      }
      guard index > 1 else {
        return nil
      }
    }
    guard at(index) == UInt8(ascii: ">") else {
      return nil
    }
    index += 1
    let levelEnd = index

    var best = levelEnd  // BareLevelLexeme

    // UnnumberedStepLexeme
    if at(index) == UInt8(ascii: "*") || at(index) == UInt8(ascii: "-") {
      var end = index + 1
      while at(end) == UInt8(ascii: ".") {
        end += 1
      }
      best = max(best, end)
    } else if at(index) == UInt8(ascii: ".") {
      var end = index
      while at(end) == UInt8(ascii: ".") {
        end += 1
      }
      best = max(best, end)
    }

    // ProofStepLexeme, ProofImplicitStepLexeme, ProofStepDotLexeme
    var nameEnd = index
    var nameHasUnderscore = false
    while let byte = at(nameEnd), isLetter(byte) || isDigit(byte) || byte == UInt8(ascii: "_") {
      nameHasUnderscore = nameHasUnderscore || byte == UInt8(ascii: "_")
      nameEnd += 1
    }
    if nameEnd > index {
      // The implicit form takes no `_` in its name unless dots follow.
      var withoutDots = nameEnd
      if isImplicit, nameHasUnderscore {
        withoutDots = index
        while let byte = at(withoutDots), isLetter(byte) || isDigit(byte) {
          withoutDots += 1
        }
      }
      if withoutDots > index {
        best = max(best, withoutDots)
      }
      var dotsEnd = nameEnd
      while at(dotsEnd) == UInt8(ascii: ".") {
        dotsEnd += 1
      }
      if dotsEnd > nameEnd {
        best = max(best, dotsEnd)
      }
    }
    return best
  }

  /// Lexes a STRING_LITERAL: `"` then characters other than `"`, newline and
  /// `\`, or one of the escapes `\n \t \r \f \\ \"`, then `"`.
  mutating func lexStringLiteral(curly: Bool = false) -> Lexer.Result {
    let start = self
    let consumedQuote = curly ? self.advanceValidatingUTF8Character() == "“" : self.advance(matching: "\"")
    precondition(consumedQuote)
    var error: LexingDiagnostic? = nil
    while true {
      let characterStart = self
      if curly {
        // SwiftParser's findEndOfCurlyQuoteStringLiteral, using the TLA+
        // escape rules below. Give up before another opening quote, comment
        // or module boundary. Never consume a second line or invalid input.
        if error != nil || self.is(at: "\"") || self.starts(with: "“") || self.starts(with: "(*")
          || self.starts(with: "*)") || self.starts(with: "====")
        {
          return Lexer.Result(.unknown)
        }
        if self.starts(with: "”") {
          self.advance(by: "”".utf8.count)
          return Lexer.Result(.stringLiteral, error: LexingDiagnostic(.invalidCharacter, position: start))
        }
      }
      switch self.peek() {
      case UInt8(ascii: "\""):
        _ = self.advance()
        return Lexer.Result(.stringLiteral, error: error)
      case nil, UInt8(ascii: "\n"), UInt8(ascii: "\r"):
        if curly { return Lexer.Result(.unknown) }
        return Lexer.Result(
          .stringLiteral,
          error: error ?? LexingDiagnostic(.unterminatedStringLiteral, position: start)
        )
      case UInt8(ascii: "\\"):
        _ = self.advance()
        switch self.peek() {
        case UInt8(ascii: "n"), UInt8(ascii: "t"), UInt8(ascii: "r"), UInt8(ascii: "f"), UInt8(ascii: "\\"),
          UInt8(ascii: "\""):
          _ = self.advance()
        default:
          error = error ?? LexingDiagnostic(.invalidEscapeSequenceInStringLiteral, position: characterStart)
        }
      default:
        if self.advanceValidatingUTF8Character() == nil {
          error = error ?? LexingDiagnostic(.invalidUtf8, position: characterStart)
        }
      }
    }
  }

  mutating func advance(by count: Int) {
    for _ in 0..<count {
      _ = self.advance()
    }
  }
}

// MARK: - Unknown characters

extension Lexer.Cursor {
  enum UnknownCharactersClassification {
    /// The characters consumed by `lexUnknown` should be classified as trivia
    case trivia(error: LexingDiagnostic)
    /// The characters consumed by `lexUnknown` should be classified as the contents of a lexeme
    case lexemeContents(Lexer.Result)
  }

  /// Assuming the cursor is positioned at a character that starts no TLA+
  /// token, advance the cursor over it.
  mutating func lexUnknown() -> UnknownCharactersClassification {
    let start = self
    var tmp = self
    guard let codepoint = tmp.advanceValidatingUTF8Character() else {
      self = tmp
      return .trivia(error: LexingDiagnostic(.invalidUtf8, position: start))
    }
    // A character that starts a token is not trivia.
    if codepoint.isASCII, let byte = UInt8(exactly: codepoint.value),
      Self.isWordByte(byte) || FixedTokens.startBytes.contains(byte) || byte == UInt8(ascii: "\"")
        || byte == UInt8(ascii: "@")
    {
      return .lexemeContents(Lexer.Result(.unknown))
    }
    if !codepoint.isASCII, FixedTokens.startScalars.contains(codepoint) || Self.numberSetScalars.contains(codepoint) {
      return .lexemeContents(Lexer.Result(.unknown))
    }
    if codepoint == "“" {
      var literal = start
      let result = literal.lexStringLiteral(curly: true)
      if result.tokenKind == .stringLiteral {
        self = literal
        return .lexemeContents(result)
      }
    }
    if codepoint.value == 0xA0 {  // Non-breaking whitespace (U+00A0)
      while tmp.is(at: 0xC2) && tmp.is(offset: 1, at: 0xA0) {
        _ = tmp.advance()
        _ = tmp.advance()
      }

      self = tmp
      return .trivia(error: LexingDiagnostic(.nonBreakingSpace, position: start))
    } else if codepoint.value == 0 {  // Nul character
      self = tmp
      return .trivia(error: LexingDiagnostic(.nulCharacter, position: start))
    }

    self = tmp
    return .trivia(error: LexingDiagnostic(.invalidCharacter, position: start))
  }
}
