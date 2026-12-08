// Copyright (c) 1868 Charles Babbage
// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2025

import ShellTesting

@Suite(.serialized) class nlTest : ShellTest {

  let cmd = "nl"
  let suiteBundle = "text_cmds_nlTest"

  /// Each case is: arguments, standard input, and the output and exit status of the system nl
  @Test("Output matches the system nl", arguments: [
    ([], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "     1\tone\n     2\ttwo\n      \t\n     3\tthree\n      \t\n      \t\n     4\tfour\n      \t\n      \t\n      \t\n     5\tfive\n", 0),
    (["-b", "a"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "     1\tone\n     2\ttwo\n     3\t\n     4\tthree\n     5\t\n     6\t\n     7\tfour\n     8\t\n     9\t\n    10\t\n    11\tfive\n", 0),
    (["-b", "t"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "     1\tone\n     2\ttwo\n      \t\n     3\tthree\n      \t\n      \t\n     4\tfour\n      \t\n      \t\n      \t\n     5\tfive\n", 0),
    (["-b", "n"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "      \tone\n      \ttwo\n      \t\n      \tthree\n      \t\n      \t\n      \tfour\n      \t\n      \t\n      \t\n      \tfive\n", 0),
    (["-b", "pt"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "      \tone\n     1\ttwo\n      \t\n     2\tthree\n      \t\n      \t\n      \tfour\n      \t\n      \t\n      \t\n      \tfive\n", 0),
    (["-b", "p^t"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "      \tone\n     1\ttwo\n      \t\n     2\tthree\n      \t\n      \t\n      \tfour\n      \t\n      \t\n      \t\n      \tfive\n", 0),
    (["-b", "pe$"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "     1\tone\n      \ttwo\n      \t\n     2\tthree\n      \t\n      \t\n      \tfour\n      \t\n      \t\n      \t\n     3\tfive\n", 0),
    (["-ba", "-l", "2"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "     1\tone\n     2\ttwo\n      \t\n     3\tthree\n      \t\n     4\t\n     5\tfour\n      \t\n     6\t\n      \t\n     7\tfive\n", 0),
    (["-ba", "-l", "1"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "     1\tone\n     2\ttwo\n     3\t\n     4\tthree\n     5\t\n     6\t\n     7\tfour\n     8\t\n     9\t\n    10\t\n    11\tfive\n", 0),
    (["-ba", "-l", "3"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "     1\tone\n     2\ttwo\n      \t\n     3\tthree\n      \t\n      \t\n     4\tfour\n      \t\n      \t\n     5\t\n     6\tfive\n", 0),
    (["-i", "5"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "     1\tone\n     6\ttwo\n      \t\n    11\tthree\n      \t\n      \t\n    16\tfour\n      \t\n      \t\n      \t\n    21\tfive\n", 0),
    (["-i", "0"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "     1\tone\n     1\ttwo\n      \t\n     1\tthree\n      \t\n      \t\n     1\tfour\n      \t\n      \t\n      \t\n     1\tfive\n", 0),
    (["-i", "-2"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "     1\tone\n    -1\ttwo\n      \t\n    -3\tthree\n      \t\n      \t\n    -5\tfour\n      \t\n      \t\n      \t\n    -7\tfive\n", 0),
    (["-v", "10"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "    10\tone\n    11\ttwo\n      \t\n    12\tthree\n      \t\n      \t\n    13\tfour\n      \t\n      \t\n      \t\n    14\tfive\n", 0),
    (["-v", "-3"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "    -3\tone\n    -2\ttwo\n      \t\n    -1\tthree\n      \t\n      \t\n     0\tfour\n      \t\n      \t\n      \t\n     1\tfive\n", 0),
    (["-v", "0", "-i", "3"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "     0\tone\n     3\ttwo\n      \t\n     6\tthree\n      \t\n      \t\n     9\tfour\n      \t\n      \t\n      \t\n    12\tfive\n", 0),
    (["-w", "3"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "  1\tone\n  2\ttwo\n   \t\n  3\tthree\n   \t\n   \t\n  4\tfour\n   \t\n   \t\n   \t\n  5\tfive\n", 0),
    (["-w", "1"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "1\tone\n2\ttwo\n \t\n3\tthree\n \t\n \t\n4\tfour\n \t\n \t\n \t\n5\tfive\n", 0),
    (["-w", "10"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "         1\tone\n         2\ttwo\n          \t\n         3\tthree\n          \t\n          \t\n         4\tfour\n          \t\n          \t\n          \t\n         5\tfive\n", 0),
    (["-w", "0"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "", 1),
    (["-n", "ln"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "1     \tone\n2     \ttwo\n      \t\n3     \tthree\n      \t\n      \t\n4     \tfour\n      \t\n      \t\n      \t\n5     \tfive\n", 0),
    (["-n", "rn"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "     1\tone\n     2\ttwo\n      \t\n     3\tthree\n      \t\n      \t\n     4\tfour\n      \t\n      \t\n      \t\n     5\tfive\n", 0),
    (["-n", "rz"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "000001\tone\n000002\ttwo\n      \t\n000003\tthree\n      \t\n      \t\n000004\tfour\n      \t\n      \t\n      \t\n000005\tfive\n", 0),
    (["-n", "rz", "-w", "4"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "0001\tone\n0002\ttwo\n    \t\n0003\tthree\n    \t\n    \t\n0004\tfour\n    \t\n    \t\n    \t\n0005\tfive\n", 0),
    (["-n", "ln", "-w", "4"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "1   \tone\n2   \ttwo\n    \t\n3   \tthree\n    \t\n    \t\n4   \tfour\n    \t\n    \t\n    \t\n5   \tfive\n", 0),
    (["-n", "xx"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "", 1),
    (["-s", ": "], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "     1: one\n     2: two\n      : \n     3: three\n      : \n      : \n     4: four\n      : \n      : \n      : \n     5: five\n", 0),
    (["-s", ""], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "     1one\n     2two\n      \n     3three\n      \n      \n     4four\n      \n      \n      \n     5five\n", 0),
    (["-s", "\t"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "     1\tone\n     2\ttwo\n      \t\n     3\tthree\n      \t\n      \t\n     4\tfour\n      \t\n      \t\n      \t\n     5\tfive\n", 0),
    (["-s", "abc", "-w", "2"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", " 1abcone\n 2abctwo\n  abc\n 3abcthree\n  abc\n  abc\n 4abcfour\n  abc\n  abc\n  abc\n 5abcfive\n", 0),
    ([], "head1\n\\:\\:\\:\nhead2\n\\:\\:\nbody1\nbody2\n\\:\nfoot1\n\\:\\:\nbody3\n\n\\:\\:\\:\nhead3\n\\:\nfoot2\n", "     1\thead1\n      \thead2\n     1\tbody1\n     2\tbody2\n      \tfoot1\n     1\tbody3\n      \t\n      \thead3\n      \tfoot2\n", 0),
    (["-ha"], "head1\n\\:\\:\\:\nhead2\n\\:\\:\nbody1\nbody2\n\\:\nfoot1\n\\:\\:\nbody3\n\n\\:\\:\\:\nhead3\n\\:\nfoot2\n", "     1\thead1\n     1\thead2\n     2\tbody1\n     3\tbody2\n      \tfoot1\n     1\tbody3\n      \t\n     1\thead3\n      \tfoot2\n", 0),
    (["-fa"], "head1\n\\:\\:\\:\nhead2\n\\:\\:\nbody1\nbody2\n\\:\nfoot1\n\\:\\:\nbody3\n\n\\:\\:\\:\nhead3\n\\:\nfoot2\n", "     1\thead1\n      \thead2\n     1\tbody1\n     2\tbody2\n     3\tfoot1\n     1\tbody3\n      \t\n      \thead3\n     1\tfoot2\n", 0),
    (["-ba", "-ha", "-fa"], "head1\n\\:\\:\\:\nhead2\n\\:\\:\nbody1\nbody2\n\\:\nfoot1\n\\:\\:\nbody3\n\n\\:\\:\\:\nhead3\n\\:\nfoot2\n", "     1\thead1\n     1\thead2\n     2\tbody1\n     3\tbody2\n     4\tfoot1\n     1\tbody3\n     2\t\n     1\thead3\n     2\tfoot2\n", 0),
    (["-p"], "head1\n\\:\\:\\:\nhead2\n\\:\\:\nbody1\nbody2\n\\:\nfoot1\n\\:\\:\nbody3\n\n\\:\\:\\:\nhead3\n\\:\nfoot2\n", "     1\thead1\n      \thead2\n     2\tbody1\n     3\tbody2\n      \tfoot1\n     4\tbody3\n      \t\n      \thead3\n      \tfoot2\n", 0),
    (["-ha", "-p"], "head1\n\\:\\:\\:\nhead2\n\\:\\:\nbody1\nbody2\n\\:\nfoot1\n\\:\\:\nbody3\n\n\\:\\:\\:\nhead3\n\\:\nfoot2\n", "     1\thead1\n     2\thead2\n     3\tbody1\n     4\tbody2\n      \tfoot1\n     5\tbody3\n      \t\n     6\thead3\n      \tfoot2\n", 0),
    (["-d", "ab"], "head1\nababab\nhead2\nabab\nbody1\nbody2\nab\nfoot1\nabab\nbody3\n\nababab\nhead3\nab\nfoot2\n", "     1\thead1\n      \thead2\n     1\tbody1\n     2\tbody2\n      \tfoot1\n     1\tbody3\n      \t\n      \thead3\n      \tfoot2\n", 0),
    (["-d", "ab", "-ha"], "ab\nhead1\nababab\nhead2\nabab\nbody1\nbody2\nab\nfoot1\nabab\nbody3\n\nababab\nhead3\nab\nfoot2\n", "      \thead1\n     1\thead2\n     2\tbody1\n     3\tbody2\n      \tfoot1\n     1\tbody3\n      \t\n     1\thead3\n      \tfoot2\n", 0),
    (["-d", "#"], "head1\n###\nhead2\n##\nbody1\nbody2\n#\nfoot1\n##\nbody3\n\n###\nhead3\n#\nfoot2\n", "     1\thead1\n     2\t###\n     3\thead2\n     4\t##\n     5\tbody1\n     6\tbody2\n     7\t#\n     8\tfoot1\n     9\t##\n    10\tbody3\n      \t\n    11\t###\n    12\thead3\n    13\t#\n    14\tfoot2\n", 0),
    (["-d", "x"], "head1\nxxxxxx\nhead2\nxxxx\nbody1\nbody2\nxx\nfoot1\nxxxx\nbody3\n\nxxxxxx\nhead3\nxx\nfoot2\n", "     1\thead1\n     2\txxxxxx\n     3\thead2\n     4\txxxx\n     5\tbody1\n     6\tbody2\n     7\txx\n     8\tfoot1\n     9\txxxx\n    10\tbody3\n      \t\n    11\txxxxxx\n    12\thead3\n    13\txx\n    14\tfoot2\n", 0),
    (["nosuch"], "", "", 1),
    ([], "", "", 0),
    (["-b", "a"], "no newline", "     1\tno newline", 0),
    (["-b", "a"], "a\n\nb", "     1\ta\n     2\t\n     3\tb", 0),
    (["-ba"], "é\n日本\n", "     1\té\n     2\t日本\n", 0),
    (["-ba", "-w", "3"], "x\n", "  1\tx\n", 0),
    (["-bx"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "", 1),
    (["-b"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "", 1),
    (["-v", "x"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "", 1),
    (["-i", "x"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "", 1),
    (["-w", "x"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "", 1),
    (["-l", "x"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "", 1),
    (["-l", "0"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "     1\tone\n     2\ttwo\n      \t\n     3\tthree\n      \t\n      \t\n     4\tfour\n      \t\n      \t\n      \t\n     5\tfive\n", 0),
    (["-ba", "-i", "2", "-v", "5", "-w", "4", "-n", "rz", "-s", "|"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "0005|one\n0007|two\n0009|\n0011|three\n0013|\n0015|\n0017|four\n0019|\n0021|\n0023|\n0025|five\n", 0),
    (["-bp^o"], "one\ntwo\nolo\n", "     1\tone\n      \ttwo\n     2\tolo\n", 0),
    (["-bp[0-9]"], "a1\nb\nc22\n", "     1\ta1\n      \tb\n     2\tc22\n", 0),
    (["-hp^h", "-ba"], "head1\n\\:\\:\\:\nhead2\n\\:\\:\nbody1\nbody2\n\\:\nfoot1\n\\:\\:\nbody3\n\n\\:\\:\\:\nhead3\n\\:\nfoot2\n", "     1\thead1\n     1\thead2\n     2\tbody1\n     3\tbody2\n      \tfoot1\n     1\tbody3\n     2\t\n     1\thead3\n      \tfoot2\n", 0),
    (["-v", "-2", "-i", "-3"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "    -2\tone\n    -5\ttwo\n      \t\n    -8\tthree\n      \t\n      \t\n   -11\tfour\n      \t\n      \t\n      \t\n   -14\tfive\n", 0),
    (["-n", "rz", "-v", "-5", "-w", "6"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "-00005\tone\n-00004\ttwo\n      \t\n-00003\tthree\n      \t\n      \t\n-00002\tfour\n      \t\n      \t\n      \t\n-00001\tfive\n", 0),
    (["-n", "ln", "-v", "-5"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "-5    \tone\n-4    \ttwo\n      \t\n-3    \tthree\n      \t\n      \t\n-2    \tfour\n      \t\n      \t\n      \t\n-1    \tfive\n", 0),
    (["-w", "2", "-v", "12345"], "one\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "12345\tone\n12346\ttwo\n  \t\n12347\tthree\n  \t\n  \t\n12348\tfour\n  \t\n  \t\n  \t\n12349\tfive\n", 0),
    (["-v", "2147483640", "-i", "3"], "a\nb\nc\nd\ne\n", "2147483640\ta\n2147483643\tb\n2147483646\tc\n-2147483647\td\n-2147483644\te\n", 0),
    (["-ba", "-p"], "\\:\none\ntwo\n\nthree\n\n\nfour\n\n\n\nfive\n", "      \tone\n      \ttwo\n      \t\n      \tthree\n      \t\n      \t\n      \tfour\n      \t\n      \t\n      \t\n      \tfive\n", 0),
    (["-d", "\\;"], "\\;\\;\\;\nhx\n", "      \thx\n", 0),
    (["-ha", "-d", "|:"], "|:|:|:\nhead\n|:|:\nbody\n", "     1\thead\n     2\tbody\n", 0),
    (["-bt", "-s", ""], "a\n\nb\n", "     1a\n      \n     2b\n", 0),
    (["-ba", "-l", "2"], "a\n\n\n\nb\n\n\nc\n", "     1\ta\n      \t\n     2\t\n      \t\n     3\tb\n      \t\n     4\t\n     5\tc\n", 0),
    (["-ba", "-l", "2"], "\n\n\n\n", "      \t\n     1\t\n      \t\n     2\t\n", 0),
    (["-ba"], "a\r\nb\r\n", "     1\ta\r\n     2\tb\r\n", 0),
    (["-bt"], "a\r\n\r\nb\r\n", "     1\ta\r\n     2\t\r\n     3\tb\r\n", 0),
    (["-ba", "-l", "1"], "x\n\n\n\ny\n", "     1\tx\n     2\t\n     3\t\n     4\t\n     5\ty\n", 0),
    ([], "\\:\n\\:\\:\n\\:\\:\\:\nx\n", "      \tx\n", 0),
    ([], "x\n\\:\\:\n\\:\\:\\:\ny\n", "     1\tx\n      \ty\n", 0),
  ] as [([String], String, String, Int)]) func matches_system(_ args : [String], _ input : String, _ expected : String, _ status : Int) async throws {
    if status == 0 {
      try await run(withStdin: input, output: expected, args: args)
    } else {
      try await run(withStdin: input, status: status, output: expected, error: /./, args: args)
    }
  }

  /// Known failures: the patterns given to -b, -f and -h are basic regular expressions, and are not
  /// converted from Swift's regular expression syntax yet (the regex conversion is a separate pass).
  @Test("Patterns are basic regular expressions", arguments: [
    (["-bp(a|b)"], "a\nb\nc\n", "      \ta\n      \tb\n      \tc\n", 0),
    (["-bp+"], "a\n", "      \ta\n", 0),
  ] as [([String], String, String, Int)]) func basic_regular_expressions(_ args : [String], _ input : String, _ expected : String, _ status : Int) async throws {
    await withKnownIssue("nl uses Swift Regex syntax where the system nl uses basic regular expressions") {
      try await run(withStdin: input, output: expected, args: args)
    }
  }

  @Test("A file argument is read") func file_argument() async throws {
    let f = try tmpfile("nl_file", "a\nb\n")
    defer { rm(f) }
    try await run(output: "     1\ta\n     2\tb\n", args: f)
  }

  @Test("A missing file is reported") func missing_file() async throws {
    try await run(status: 1, error: /nosuch/, args: "/nonexistent/nosuch")
  }

  @Test("More than one file is a usage error") func two_files() async throws {
    let f = try tmpfile("nl_two", "a\n")
    defer { rm(f) }
    try await run(status: 1, args: f, f)
  }
}
