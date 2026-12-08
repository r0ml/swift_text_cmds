// Copyright (c) 1868 Charles Babbage
// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2025

import ShellTesting

@Suite(.serialized) class unexpandTest  : ShellTest {

  let cmd = "unexpand"
  let suiteBundle = "text_cmds_unexpandTest"

  /// Each case is: arguments, input, and the output of the system unexpand
  @Test("Conversion of standard input", arguments: [
    (["-a"], "a       b\n", "a\tb\n"),
    (["-t", "4"], "    a\n", "\ta\n"),
    (["-a", "-t", "4"], "a   b       c\n", "a\tb\t\tc\n"),
    (["-a"], "a b\n", "a b\n"),
    (["-t", "4"], "   x\n", "   x\n"),
    (["-a"], "ab      \n", "ab\t\n"),
    (["-t", "4"], "        a\n", "\t\ta\n"),
    ([], "", ""),
    ([], "        a", "\ta"),
  ] as [([String], String, String)]) func conversion(_ args : [String], _ input : String, _ expected : String) async throws {
    try await run(withStdin: input, output: expected, args: args)
  }

  /// Conversions of leading blanks only (no -a)
  @Test("Conversion of leading blanks only", arguments: [
    ([], "        a\n", "\ta\n"),
    ([], "a       b\n", "a       b\n"),
    ([], "                x\n", "\t\tx\n"),
    ([], "x        \n", "x        \n"),
  ] as [([String], String, String)]) func conversion_leading(_ args : [String], _ input : String, _ expected : String) async throws {
    try await run(withStdin: input, output: expected, args: args)
  }

  @Test("A missing file is reported") func missing_file() async throws {
    try await run(status: 1, error: /nosuch/, args: "/nonexistent/nosuch")
  }

  @Test("Several files are processed in order") func multiple_files() async throws {
    let a = try tmpfile("unexpand_a", "        a\n")
    let b = try tmpfile("unexpand_b", "        b\n")
    defer { rm(a, b) }
    try await run(output: "\ta\n\tb\n", args: a, b)
  }

  @Test("A bad tab stop specification is rejected") func bad_tabstop() async throws {
    try await run(withStdin: "a\tb\n", status: 1, error: /tab stop/, args: "-t", "0")
  }
}
