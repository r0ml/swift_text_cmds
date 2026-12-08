// Copyright (c) 1868 Charles Babbage
// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2025

import ShellTesting

@Suite(.serialized) class revTest : ShellTest {

  let cmd = "rev"
  let suiteBundle = "text_cmds_revTest"

  /// The files the cases below refer to
  static let fixtureFiles : [(String, [UInt8])] = [
    ("f1", Array("abc\ndef\n".utf8)),
    ("f2", Array("xyz\n123".utf8)),
    ("empty", []),
    ("crlf", Array("ab\r\ncd\r\n".utf8)),
    ("bin", [0, 97, 98, 255, 254, 99, 100, 10]),
  ]

  func fixtures(_ name : String) throws -> FilePath {
    let cd = try tmpdir(name)
    for (file, data) in Self.fixtureFiles {
      _ = try tmpfile("\(name)/\(file)", data)
    }
    return cd
  }

  /// Each case is: arguments, standard input, and the output and exit status of the system rev
  @Test("Output matches the system rev", arguments: [
    ([], [97, 98, 99, 10, 100, 101, 102, 10], [99, 98, 97, 10, 102, 101, 100, 10], 0),
    ([], [97, 98, 99], [99, 98, 97, 10], 0),
    ([], [], [], 0),
    ([], [10, 10], [10, 10], 0),
    ([], [97, 10, 10, 98, 10], [97, 10, 10, 98, 10], 0),
    (["f1"], [], [99, 98, 97, 10, 102, 101, 100, 10], 0),
    (["f1", "f2"], [], [99, 98, 97, 10, 102, 101, 100, 10, 122, 121, 120, 10, 51, 50, 49, 10], 0),
    (["f2"], [], [122, 121, 120, 10, 51, 50, 49, 10], 0),
    (["empty"], [], [], 0),
    (["empty", "f1"], [], [99, 98, 97, 10, 102, 101, 100, 10], 0),
    (["crlf"], [], [13, 98, 97, 10, 13, 100, 99, 10], 0),
    ([], [97, 98, 13, 10, 99, 100, 13, 10], [13, 98, 97, 10, 13, 100, 99, 10], 0),
    ([], [104, 195, 169, 108, 108, 111, 32, 119, 195, 182, 114, 108, 100, 10], [100, 108, 114, 195, 182, 119, 32, 111, 108, 108, 195, 169, 104, 10], 0),
    ([], [230, 151, 165, 230, 156, 172, 232, 170, 158, 10], [232, 170, 158, 230, 156, 172, 230, 151, 165, 10], 0),
    ([], [101, 204, 129, 97, 10], [97, 204, 129, 101, 10], 0),
    ([], [240, 159, 145, 168, 226, 128, 141, 240, 159, 145, 169, 226, 128, 141, 240, 159, 145, 167, 120, 10], [120, 240, 159, 145, 167, 226, 128, 141, 240, 159, 145, 169, 226, 128, 141, 240, 159, 145, 168, 10], 0),
    ([], [240, 159, 135, 186, 240, 159, 135, 184, 97, 98, 10], [98, 97, 240, 159, 135, 184, 240, 159, 135, 186, 10], 0),
    ([], [97, 9, 98, 10], [98, 9, 97, 10], 0),
    ([], [97, 0, 98, 10], [98, 0, 97, 10], 0),
    (["bin"], [], [98, 97, 0, 10], 1),
    (["nosuch"], [], [], 1),
    (["f1", "nosuch", "f2"], [], [99, 98, 97, 10, 102, 101, 100, 10, 122, 121, 120, 10, 51, 50, 49, 10], 1),
    (["-"], [97, 98, 99, 10], [], 1),
    (["f1", "-"], [122, 122, 10], [99, 98, 97, 10, 102, 101, 100, 10], 1),
    (["--"], [97, 98, 99, 10], [99, 98, 97, 10], 0),
    (["--", "f1"], [], [99, 98, 97, 10, 102, 101, 100, 10], 0),
    ([], [UInt8](repeating: 120, count: 5000) + [10], [UInt8](repeating: 120, count: 5000) + [10], 0),
    ([], [108, 105, 110, 101, 49, 10, 108, 105, 110, 101, 50, 10, 108, 105, 110, 101, 51], [49, 101, 110, 105, 108, 10, 50, 101, 110, 105, 108, 10, 51, 101, 110, 105, 108, 10], 0),
    ([], [32, 32, 108, 101, 97, 100, 105, 110, 103, 32, 97, 110, 100, 32, 116, 114, 97, 105, 108, 105, 110, 103, 32, 32, 10], [32, 32, 103, 110, 105, 108, 105, 97, 114, 116, 32, 100, 110, 97, 32, 103, 110, 105, 100, 97, 101, 108, 32, 32, 10], 0),
    ([], [27, 91, 49, 109, 98, 111, 108, 100, 27, 91, 48, 109, 10], [109, 48, 91, 27, 100, 108, 111, 98, 109, 49, 91, 27, 10], 0),
    ([], [97, 226, 128, 141, 98, 10], [98, 226, 128, 141, 97, 10], 0),
    ([], [240, 159, 152, 128, 240, 159, 152, 129, 10], [240, 159, 152, 129, 240, 159, 152, 128, 10], 0),
    ([], [233, 10], [], 1),
    ([], [97, 233, 98, 10], [97, 10], 1),
    ([], [255, 97, 10], [], 1),
    ([], [97, 98, 255, 10], [98, 97, 10], 1),
    ([], [195, 10], [], 1),
    ([], [227, 129, 10], [], 1),
    ([], [97, 227, 129], [97, 10], 1),
    ([], [120, 128, 121, 10], [120, 10], 1),
    ([], [192, 175, 122, 10], [], 1),
    ([], [233, 10, 111, 107, 10], [], 1),
    ([], [97, 255, 98, 10, 108, 105, 110, 101, 50, 10], [97, 10], 1),
    ([], [111, 107, 10, 233, 10, 108, 97, 116, 101, 114, 10], [107, 111, 10], 1),
  ] as [([String], [UInt8], [UInt8], Int)]) func matches_system(_ args : [String], _ input : [UInt8], _ expected : [UInt8], _ status : Int) async throws {
    let cd = try fixtures("rev_cases")
    defer { rm(cd) }
    if status == 0 {
      try await run(withStdin: input, output: expected, args: args, cd: cd)
    } else {
      try await run(withStdin: input, status: status, output: expected, error: /./, args: args, cd: cd)
    }
  }

  @Test("An unknown option names the program as it was invoked") func usage_names_program() async throws {
    // Known failure: the system rev starts its messages with the name it was run by, which is the full
    // path when it is run by path ("/usr/bin/rev: illegal option -- z").  The port always writes just
    // "rev: ...".
    let path = try commandPath()
    await withKnownIssue("rev writes its short name in messages where the system rev writes the name it was invoked by") {
      try await run(withStdin: "abc\n", status: 1, error: "\(path): illegal option -- z\nusage: rev [file ...]\n", args: "-z")
    }
  }
}
