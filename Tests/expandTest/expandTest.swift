// Copyright (c) 1868 Charles Babbage
// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2025

import ShellTesting

@Suite(.serialized) class expandTest  : ShellTest {

  let cmd = "expand"
  let suiteBundle = "text_cmds_expandTest"

  /// Each case is: arguments, input, and the output of the system expand
  @Test("Conversion of standard input", arguments: [
    ([], "a\tb\n", "a       b\n"),
    (["-t", "4"], "a\tb\tc\n", "a   b   c\n"),
    (["-t", "4,10"], "a\tb\tc\n", "a   b     c\n"),
    ([], "abcdefgh\tx\n", "abcdefgh        x\n"),
    ([], "\tx\n", "        x\n"),
    (["-t", "2"], "\tx\n", "  x\n"),
    ([], "a\tb", "a       b"),
    ([], "hé\tx\n", "hé      x\n"),
    ([], "no tabs here\n", "no tabs here\n"),
    ([], "", ""),
  ] as [([String], String, String)]) func conversion(_ args : [String], _ input : String, _ expected : String) async throws {
    try await run(withStdin: input, output: expected, args: args)
  }

  /// -N as a tab stop, consecutive tabs, and a tab stop of 1
  @Test("Shorthand tab stop, consecutive tabs, and a tab stop of 1", arguments: [
    (["-4"], "a\tb\tc\n", "a   b   c\n"),
    (["-t", "3"], "ab\tc\n\t\td\n", "ab c\n      d\n"),
    (["-t", "1"], "a\tb\n", "a b\n"),
  ] as [([String], String, String)]) func conversion_more(_ args : [String], _ input : String, _ expected : String) async throws {
    try await run(withStdin: input, output: expected, args: args)
  }

  @Test("A missing file is reported") func missing_file() async throws {
    try await run(status: 1, error: /nosuch/, args: "/nonexistent/nosuch")
  }

  @Test("Several files are processed in order") func multiple_files() async throws {
    let a = try tmpfile("expand_a", "a\tb\n")
    let b = try tmpfile("expand_b", "c\td\n")
    defer { rm(a, b) }
    try await run(output: "a       b\nc       d\n", args: a, b)
  }

  @Test("A bad tab stop specification is rejected") func bad_tabstop() async throws {
    try await run(withStdin: "a\tb\n", status: 1, error: /tab stop/, args: "-t", "0")
  }
}
