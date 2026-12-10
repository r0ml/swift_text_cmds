// Written by Robert "r0ml" Lefkowitz <code@liberally.net> in 2026
//
// The data of the tables of cases of the tests: text, or (for bytes that are not text, or too many to read in a table)
// the name of a resource file that has them.

import ShellTesting

enum TestData : ExpressibleByStringLiteral, Sendable {
  /// Text
  case text(String)
  /// The name of a file in the resources of the tests, that has the bytes
  case file(String)

  init(stringLiteral value : String) { self = .text(value) }

  /// The standard input that this is
  func stdin(_ t : some ShellTest) throws -> any Stdinable {
    switch self {
      case .text(let s): s
      case .file(let n): try t.inFile(n)
    }
  }

  /// What the output is expected to be
  func expectation(_ t : some ShellTest) throws -> Matchable {
    switch self {
      case .text(let s): s
      case .file(let n): try t.inFile(n)
    }
  }

  /// The bytes
  func bytes(_ t : some ShellTest) throws -> [UInt8] {
    switch self {
      case .text(let s): Array(s.utf8)
      case .file(let n): try t.inFile(n).readAllBytes()
    }
  }
}
