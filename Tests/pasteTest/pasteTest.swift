// Copyright (c) 1868 Charles Babbage
// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2025

import ShellTesting

@Suite(.serialized) class pasteTest : ShellTest {

  let cmd = "paste"
  let suiteBundle = "text_cmds_pasteTest"

  /// The files the cases below refer to
  static let fixtureFiles : [(String, String)] = [
    ("a", "a1\na2\na3\n"),
    ("b", "b1\nb2\n"),
    ("c", "c1\nc2\nc3\nc4\n"),
    ("empty", ""),
    ("nonl", "x1\nx2"),
    ("wide", "é\n日本\n"),
    ("blank", "p\n\nq\n"),
    ("tabs", "t\tu\nv\n"),
    ("one", "only\n"),
    ("crlf", "a\r\nb\r\n"),
    ("sp", "p q\n"),
  ]

  func fixtures(_ name : String) throws -> FilePath {
    let cd = try tmpdir(name)
    for (file, text) in Self.fixtureFiles {
      _ = try tmpfile("\(name)/\(file)", text)
    }
    return cd
  }

  /// Each case is: arguments, standard input, and the output and exit status of the system paste
  @Test("Output matches the system paste", arguments: [
    (["a", "b"], "", "a1\tb1\na2\tb2\na3\t\n", 0),
    (["a", "b", "c"], "", "a1\tb1\tc1\na2\tb2\tc2\na3\t\tc3\n\t\tc4\n", 0),
    (["b", "a"], "", "b1\ta1\nb2\ta2\n\ta3\n", 0),
    (["a"], "", "a1\na2\na3\n", 0),
    (["-s", "a"], "", "a1\ta2\ta3\n", 0),
    (["-s", "a", "b"], "", "a1\ta2\ta3\nb1\tb2\n", 0),
    (["-s", "a", "b", "c"], "", "a1\ta2\ta3\nb1\tb2\nc1\tc2\tc3\tc4\n", 0),
    (["-d", ",", "a", "b"], "", "a1,b1\na2,b2\na3,\n", 0),
    (["-d", ",;", "a", "b", "c"], "", "a1,b1;c1\na2,b2;c2\na3,;c3\n,;c4\n", 0),
    (["-d", ",;", "a", "b", "c", "a"], "", "a1,b1;c1,a1\na2,b2;c2,a2\na3,;c3,a3\n,;c4,\n", 0),
    (["-d", "", "a", "b"], "", "", 1),
    (["-d", "\\0", "a", "b"], "", "a1b1\na2b2\na3\n", 0),
    (["-d", "\\t", "a", "b"], "", "a1\tb1\na2\tb2\na3\t\n", 0),
    (["-d", "\\n", "a", "b"], "", "a1\nb1\na2\nb2\na3\n\n", 0),
    (["-d", "\\\\", "a", "b"], "", "a1\\b1\na2\\b2\na3\\\n", 0),
    (["-s", "-d", ",", "a", "b"], "", "a1,a2,a3\nb1,b2\n", 0),
    (["-s", "-d", ",;", "a", "b", "c"], "", "a1,a2;a3\nb1,b2\nc1,c2;c3,c4\n", 0),
    (["-s", "-d", "\\n", "a"], "", "a1\na2\na3\n", 0),
    (["-sd", ":", "a"], "", "a1:a2:a3\n", 0),
    (["-d:", "a", "b"], "", "a1:b1\na2:b2\na3:\n", 0),
    (["-", "-"], "1\n2\n3\n4\n5\n", "1\t2\n3\t4\n5\t\n", 0),
    (["-", "-", "-"], "1\n2\n3\n4\n5\n", "1\t2\t3\n4\t5\t\n", 0),
    (["-s", "-"], "1\n2\n3\n", "1\t2\t3\n", 0),
    (["a", "-"], "x\ny\nz\nw\n", "a1\tx\na2\ty\na3\tz\n\tw\n", 0),
    (["-d", "|", "-", "-"], "1\n2\n3\n", "1|2\n3|\n", 0),
    (["empty", "a"], "", "\ta1\n\ta2\n\ta3\n", 0),
    (["a", "empty"], "", "a1\t\na2\t\na3\t\n", 0),
    (["empty"], "", "", 0),
    (["-s", "empty"], "", "", 0),
    (["nonl", "a"], "", "x1\ta1\nx2\ta2\n\ta3\n", 0),
    (["a", "nonl"], "", "a1\tx1\na2\tx2\na3\t\n", 0),
    (["-s", "nonl"], "", "x1\tx2", 0),
    (["nonl"], "", "x1\nx2\n", 0),
    (["wide", "a"], "", "é\ta1\n日本\ta2\n\ta3\n", 0),
    (["-d", "é", "a", "b"], "", "a1éb1\na2éb2\na3é\n", 0),
    (["-d", "日,", "a", "b", "c"], "", "a1日b1,c1\na2日b2,c2\na3日,c3\n日,c4\n", 0),
    (["blank", "a"], "", "p\ta1\n\ta2\nq\ta3\n", 0),
    (["-s", "blank"], "", "p\t\tq\n", 0),
    (["tabs", "a"], "", "t\tu\ta1\nv\ta2\n\ta3\n", 0),
    (["nosuch"], "", "", 1),
    (["a", "nosuch"], "", "", 1),
    (["nosuch", "a"], "", "", 1),
    ([], "", "", 1),
    (["-z", "a"], "", "", 1),
    (["-d"], "", "", 1),
    (["a", "a"], "", "a1\ta1\na2\ta2\na3\ta3\n", 0),
    (["-s", "a", "a"], "", "a1\ta2\ta3\na1\ta2\ta3\n", 0),
    (["one", "a", "b", "c"], "", "only\ta1\tb1\tc1\n\ta2\tb2\tc2\n\ta3\t\tc3\n\t\t\tc4\n", 0),
    (["-d", "ab", "a", "b", "c", "one"], "", "a1ab1bc1aonly\na2ab2bc2a\na3abc3a\nabc4a\n", 0),
    (["-d", "\\", "a", "b"], "", "a1b1\na2b2\na3\n", 0),
    (["-s", "-d", "\\0", "a"], "", "a1a2a3\n", 0),
    (["-s", "-d", "\\0x", "a", "b"], "", "a1a2xa3\nb1b2\n", 0),
    (["crlf", "a"], "", "a\r\ta1\nb\r\ta2\n\ta3\n", 0),
    (["-s", "crlf"], "", "a\r\tb\r\n", 0),
    (["-s", "-", "-"], "1\n2\n3\n", "1\t2\t3\n", 0),
    (["-s", "-d", "ab", "a", "b", "c"], "", "a1aa2ba3\nb1ab2\nc1ac2bc3ac4\n", 0),
    (["-s", "a", "nosuch", "b"], "", "a1\ta2\ta3\nb1\tb2\n", 1),
    (["-d", "\\t\\n", "a", "b", "c"], "", "a1\tb1\nc1\na2\tb2\nc2\na3\t\nc3\n\t\nc4\n", 0),
    (["-d", "x\\", "a", "b", "c"], "", "a1xb1c1\na2xb2c2\na3xc3\nxc4\n", 0),
    (["sp", "a"], "", "p q\ta1\n\ta2\n\ta3\n", 0),
    (["-s", "-d", ";", "a", "c", "b"], "", "a1;a2;a3\nc1;c2;c3;c4\nb1;b2\n", 0),
    (["-s", "empty", "a"], "", "a1\ta2\ta3\n", 0),
    (["a", "empty", "b"], "", "a1\t\tb1\na2\t\tb2\na3\t\t\n", 0),
    (["empty", "empty"], "", "", 0),
    (["-s", "empty", "empty"], "", "", 0),
    (["a", "b", "c", "a", "b", "c", "a"], "", "a1\tb1\tc1\ta1\tb1\tc1\ta1\na2\tb2\tc2\ta2\tb2\tc2\ta2\na3\t\tc3\ta3\t\tc3\ta3\n\t\tc4\t\t\tc4\t\n", 0),
    (["-d", "123456", "a", "b", "c", "a", "b", "c", "a"], "", "a11b12c13a14b15c16a1\na21b22c23a24b25c26a2\na312c33a345c36a3\n12c4345c46\n", 0),
    (["-s", "one"], "", "only\n", 0),
    (["-s", "-d", "\\\\", "a"], "", "a1\\a2\\a3\n", 0),
  ] as [([String], String, String, Int)]) func matches_system(_ args : [String], _ input : String, _ expected : String, _ status : Int) async throws {
    let cd = try fixtures("paste_cases")
    defer { rm(cd) }
    if status == 0 {
      try await run(withStdin: input, output: expected, args: args, cd: cd)
    } else {
      try await run(withStdin: input, status: status, output: expected, error: /./, args: args, cd: cd)
    }
  }
}
