// Copyright (c) 1868 Charles Babbage
// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2024

import ShellTesting

@Suite() class colrmTest  : ShellTest {

  let cmd = "colrm"
  let suiteBundle = "text_cmds_colrmTest"

  @Test func basic() async throws {
    let input = "abcdefgh\n12345678"
    try await run(withStdin: input, output: "abfgh\n12678", args: "3", "5")
  }

  @Test func large() async throws {
    let input = "abcdefgh\n12345678"
    try await run(withStdin: input, output: input, args: "108")
  }

  @Test func one() async throws {
    let input = "abcdefgh\n12345678"
    try await run(withStdin: input, output: "\n", args: "1")
  }

  @Test func one5() async throws {
    let input = "abcdefghij\n1234567890\nABCDEFGHIJ"
    let output = "abcd\n1234\nABCD"
    try await run(withStdin: input, output: output, args: "5")
  }

  /// Each case is: arguments, input, and the output of the system colrm
  @Test("Output matches the system colrm", arguments: [
    ([], "hello world\n", "hello world\n"),
    (["3"], "hello world\n", "he\n"),
    (["3", "5"], "hello world\n", "he world\n"),
    (["1", "1"], "abc\n", "bc\n"),
    (["20"], "short\n", "short\n"),
    (["1"], "abc\n", "\n"),
    (["2", "100"], "abcdef\n", "a\n"),
    (["3"], "a\tb\tc\n", "a\n"),
    (["3", "10"], "ab\tcd\n", "ab\n"),
    (["2", "4"], "héllo wörld\n", "ho wörld\n"),
    (["3"], "line1\nline2\nline3\n", "li\nli\nli\n"),
    (["3"], "no newline", "no"),
    (["2", "3"], "a\u{8}b\n", "a\u{8}b\n"),
    ([], "", ""),
    (["2"], "\n\n", "\n\n"),
    (["4", "6"], "日本語です\n", "日です\n"),
    (["2"], "ééc é bé\t ba日é ", "é"),
    (["2"], "aé\nécc\téabé\t日b\t\nc\tab", "a\né\nc"),
    (["5"], "日日bc\t\nb\t\na日b cbaaéé céc", "日日\nb\na日b"),
    (["5"], "ba cé\ta\n\t日bbbcca\n\né", "ba c\n\n\né"),
    (["2", "4"], "c c日éb日abba\tc日\t日é\t b céb", "c日éb日abba\tc日\t日é\t b céb"),
    (["5"], "aa \t\n b\n", "aa \n b\n"),
    (["2", "4"], "bé\n", "b\n"),
    (["2"], "日aéa日日abbbb\t日\n日éééba\tbéacbéé", "\n"),
    (["1", "3"], "\nééc\n日\tc日cc日c\nc  é\nab\t bé", "\n\n\tc日cc日c\né\n\t bé"),
    (["2"], "\t\n", "\n"),
    (["5"], "\nbccé\t aéa c\t\n 日cb日日 ", "\nbccé\n 日c"),
    (["2", "4"], "bcc日b\t\n\ta\nbaé\n日\téacb日", "b日b\t\n\ta\nb\n\téacb日"),
    (["2"], " \t\t日c\t \téc", " "),
    (["2", "4"], "é日日", "é日"),
    (["2"], "c日a\t", "c"),
    (["2"], "\ncébéb\tc日a日日 ccc c\n \n\ncc", "\nc\n \n\nc"),
    (["2"], "日 c日abc\n\nb\ncbé", "\n\nb\nc"),
    (["1", "3"], "\n日é日", "\n日"),
    (["1", "3"], "b日c\n\t\tb 日 \n", "c\n\t\tb 日 \n"),
    (["1", "3"], "c\t", "\t"),
    (["1", "3"], "é日ac日ab\t\t", "ac日ab\t\t"),
    (["1", "3"], "a日é日\t日\t\n\té\t\t\taaca 日日", "é日\t日\t\n\té\t\t\taaca 日日"),
    (["2", "4"], "ba日ébca\n b\né 日é\t日\n \t", "bébca\n \néé\t日\n \t"),
    (["2"], "cccaaa\t\t", "c"),
    (["2"], "\néé\nc\n\né", "\né\nc\n\né"),
  ] as [([String], String, String)]) func matches_system(_ args : [String], _ input : String, _ expected : String) async throws {
    try await run(withStdin: input, output: expected, args: args)
  }

  /// Each case is: arguments, input, and the exit status of the system colrm
  @Test("Invalid usage is rejected as the system colrm does", arguments: [
    (["5", "3"], "hello world\n", 1),
    (["0"], "abc\n", 1),
    (["x"], "abc\n", 1),
    (["3", "x"], "abc\n", 1),
    (["1", "2", "3"], "abc\n", 1),
  ] as [([String], String, Int)]) func rejected(_ args : [String], _ input : String, _ status : Int) async throws {
    try await run(withStdin: input, status: status, error: /./, args: args)
  }
}
