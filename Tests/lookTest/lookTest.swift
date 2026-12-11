// Copyright (c) 1868 Charles Babbage
// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2025

import ShellTesting

@Suite(.serialized) class lookTest  : ShellTest {

  let cmd = "look"
  let suiteBundle = "text_cmds_lookTest"

  @Test("Without arguments look prints the usage message") func usage() async throws {
    try await run(status: 2, error: /usage: look/, args: [])
  }

  @Test("Without a file, the words of the system are searched, ignoring case and punctuation") func default_words() async throws {
    try await run(output: /^apple$/.anchorsMatchLineEndings(), args: "APPLE")
  }
}
