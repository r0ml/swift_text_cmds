// Copyright (c) 1868 Charles Babbage
// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2025

import ShellTesting

@Suite(.serialized) class lamTest : ShellTest {

  let cmd = "lam"
  let suiteBundle = "text_cmds_lamTest"

  /// The files the cases below refer to
  static let fixtureFiles : [(String, String)] = [
    ("one", "this\nfile\ncontains\nmultiple\nlines\n"),
    ("two", "1\n2\n3\n4\n5\n6\n7\n"),
    ("three", "a\nb\nc\n"),
    ("empty", ""),
    ("nonl", "x\ny\nz"),
    ("wide", "héllo\n日本語\nz\n"),
    ("blank", "a\n\nb\n"),
    ("tabs", "a\tb\nc\td\n"),
  ]

  func fixtures(_ name : String) throws -> FilePath {
    let cd = try tmpdir(name)
    for (file, text) in Self.fixtureFiles {
      _ = try tmpfile("\(name)/\(file)", text)
    }
    return cd
  }

  /// Each case is: arguments, standard input, and the output and exit status of the system lam
  @Test("Output matches the system lam", arguments: [
    (["one", "two"], "", "this1\nfile2\ncontains3\nmultiple4\nlines5\n6\n7\n", 0),
    (["one", "three"], "", "thisa\nfileb\ncontainsc\nmultiple\nlines\n", 0),
    (["three", "one"], "", "athis\nbfile\nccontains\nmultiple\nlines\n", 0),
    (["one", "one"], "", "thisthis\nfilefile\ncontainscontains\nmultiplemultiple\nlineslines\n", 0),
    (["one", "two", "three"], "", "this1a\nfile2b\ncontains3c\nmultiple4\nlines5\n6\n7\n", 0),
    (["-s", ":", "one", "two"], "", ":this1\n:file2\n:contains3\n:multiple4\n:lines5\n:6\n:7\n", 0),
    (["-s", ", ", "one", "two", "three"], "", ", this1a\n, file2b\n, contains3c\n, multiple4\n, lines5\n, 6\n, 7\n", 0),
    (["one", "-s", ":", "two"], "", "this:1\nfile:2\ncontains:3\nmultiple:4\nlines:5\n:6\n:7\n", 0),
    (["-s", ":", "one", "two", "three"], "", ":this1a\n:file2b\n:contains3c\n:multiple4\n:lines5\n:6\n:7\n", 0),
    (["-S", ":", "one", "two", "three"], "", ":this:1:a\n:file:2:b\n:contains:3:c\n:multiple:4:\n:lines:5:\n::6:\n::7:\n", 0),
    (["-s", ":", "one", "-s", "|", "two", "three"], "", ":this|1a\n:file|2b\n:contains|3c\n:multiple|4\n:lines|5\n:|6\n:|7\n", 0),
    (["-f", "8", "one", "two"], "", "    this1\n    file2\ncontains3\nmultiple4\n   lines5\n6\n7\n", 0),
    (["-f", "8.3", "one", "two"], "", "     thi1\n     fil2\n     con3\n     mul4\n     lin5\n6\n7\n", 0),
    (["-f", "-8", "one", "two"], "", "this    1\nfile    2\ncontains3\nmultiple4\nlines   5\n6\n7\n", 0),
    (["-f", "3.3", "one", "two"], "", "thi1\nfil2\ncon3\nmul4\nlin5\n6\n7\n", 0),
    (["-f", "8", "one", "-f", "3", "two"], "", "    this  1\n    file  2\ncontains  3\nmultiple  4\n   lines  5\n  6\n  7\n", 0),
    (["-F", "8", "one", "two"], "", "    this       1\n    file       2\ncontains       3\nmultiple       4\n   lines       5\n       6\n       7\n", 0),
    (["-F", "8", "one", "two", "three"], "", "    this       1       a\n    file       2       b\ncontains       3       c\nmultiple       4\n   lines       5\n       6\n       7\n", 0),
    (["-f8", "one", "two"], "", "    this1\n    file2\ncontains3\nmultiple4\n   lines5\n6\n7\n", 0),
    (["-s:", "one", "two"], "", ":this1\n:file2\n:contains3\n:multiple4\n:lines5\n:6\n:7\n", 0),
    (["-p", "8", "one", "three"], "", "    thisa\n    fileb\ncontainsc\nmultiple\n   lines\n", 0),
    (["-p", "8", "three", "one"], "", "       athis\n       bfile\n       ccontains\nmultiple\nlines\n", 0),
    (["-P", "8", "three", "one", "two"], "", "       a    this       1\n       b    file       2\n       ccontains       3\n        multiple       4\n           lines       5\n                       6\n                       7\n", 0),
    (["-p", "8", "-s", ":", "three", "one"], "", ":       athis\n:       bfile\n:       ccontains\n:multiple\n:lines\n", 0),
    (["-p", "-8", "three", "one"], "", "a       this\nb       file\nc       contains\nmultiple\nlines\n", 0),
    (["-p", "8.3", "three", "one"], "", "       athis\n       bfile\n       ccontains\nmultiple\nlines\n", 0),
    (["-t", "a", "one", "two"], "", "this\nfile\ncont1234567", 0),
    (["-t", "x", "nonl", "two"], "", "1234567", 0),
    (["-T", "a", "one", "two"], "", "this\nfile\ncont", 0),
    (["-t", "\n", "one", "two"], "", "this1file2contains3multiple4lines567", 0),
    (["-t", "a", "-s", "-", "one", "two"], "", "-this\nfile\ncont1-2-3-4-5-6-7", 0),
    (["-", "one"], "s1\ns2\n", "s1this\ns2file\ncontains\nmultiple\nlines\n", 0),
    (["one", "-"], "s1\ns2\n", "thiss1\nfiles2\ncontains\nmultiple\nlines\n", 0),
    (["empty", "one"], "", "this\nfile\ncontains\nmultiple\nlines\n", 0),
    (["one", "empty"], "", "this\nfile\ncontains\nmultiple\nlines\n", 0),
    (["empty", "empty"], "", "", 0),
    (["nonl", "three"], "", "xa\nyb\nc\n", 0),
    (["wide", "one"], "", "héllothis\n日本語file\nzcontains\nmultiple\nlines\n", 0),
    (["-f", "4", "wide", "one"], "", "héllothis\n日本語file\n   zcontains\nmultiple\nlines\n", 0),
    (["blank", "one"], "", "athis\nfile\nbcontains\nmultiple\nlines\n", 0),
    (["tabs", "one"], "", "a\tbthis\nc\tdfile\ncontains\nmultiple\nlines\n", 0),
    (["nosuch"], "", "", 1),
    (["one", "nosuch"], "", "", 1),
    ([], "", "", 1),
    (["-s"], "", "", 1),
    (["-f"], "", "", 1),
    (["-z", "one"], "", "", 1),
    (["-f", "x", "one"], "", "", 1),
    (["-f", "1.2.3", "one"], "", "this\nfile\ncontains\nmultiple\nlines\n", 0),
    (["-t"], "", "", 1),
    (["one"], "", "this\nfile\ncontains\nmultiple\nlines\n", 0),
    (["-f", "5", "one"], "", " this\n file\ncontains\nmultiple\nlines\n", 0),
    (["-s", "", "one", "two"], "", "this1\nfile2\ncontains3\nmultiple4\nlines5\n6\n7\n", 0),
    (["-s", " ", "one", "two", "three", "one"], "", " this1athis\n file2bfile\n contains3ccontains\n multiple4multiple\n lines5lines\n 6\n 7\n", 0),
    (["-f", ".3", "one"], "", "thi\nfil\ncon\nmul\nlin\n", 0),
    (["-f", "8.", "one"], "", "        \n        \n        \n        \n        \n", 0),
    (["-f", "-.3", "one"], "", "thi\nfil\ncon\nmul\nlin\n", 0),
    (["-f", "-3.-2", "one", "two"], "", "this1\nfile2\ncontains3\nmultiple4\nlines5\n6\n7\n", 0),
    (["-F", "-6", "one", "two", "three"], "", "this  1     a     \nfile  2     b     \ncontains3     c     \nmultiple4     \nlines 5     \n6     \n7     \n", 0),
    (["-P", "6.2", "one", "two", "three"], "", "    th     1     a\n    fi     2     b\n    co     3     c\n    mu     4      \n    li     5      \n           6      \n           7      \n", 0),
    (["-p", "6", "one", "-p", "6", "two"], "", "  this     1\n  file     2\ncontains     3\nmultiple     4\n lines     5\n     6\n     7\n", 0),
    (["-s", "[", "-F", "4", "one", "-s", "]", "two"], "", "[this]   1\n[file]   2\n[contains]   3\n[multiple]   4\n[lines]   5\n[]   6\n[]   7\n", 0),
    (["-S", "|", "-F", "4", "one", "two", "three"], "", "|this|   1|   a\n|file|   2|   b\n|contains|   3|   c\n|multiple|   4|\n|lines|   5|\n||   6|\n||   7|\n", 0),
    (["-T", "|", "one", "two"], "", "", 0),
    (["-f", "3.1", "one", "-t", "x", "two"], "", "  t  f  c  m  l", 0),
    (["-t", "e", "one", "two", "three"], "", "this\nfil1a\ncontains\nmultipl2b\nlin3c4567", 0),
    (["-s", "--", "one", "two"], "", "--this1\n--file2\n--contains3\n--multiple4\n--lines5\n--6\n--7\n", 0),
    (["wide", "two"], "", "héllo1\n日本語2\nz3\n4\n5\n6\n7\n", 0),
    (["-f", "8", "wide", "two"], "", "  héllo1\n日本語2\n       z3\n4\n5\n6\n7\n", 0),
    (["-F", "10", "wide", "one"], "", "    héllo      this\n 日本語      file\n         z  contains\n  multiple\n     lines\n", 0),
    (["-P", "10", "wide", "three", "one"], "", "    héllo         a      this\n 日本語         b      file\n         z         c  contains\n                      multiple\n                         lines\n", 0),
    (["-", "-"], "x\ny\n", "xy\n", 0),
    (["empty", "empty", "one"], "", "this\nfile\ncontains\nmultiple\nlines\n", 0),
    (["-", "-", "-"], "1\n2\n3\n4\n5\n6\n7\n", "123\n456\n7\n", 0),
    (["-s", ",", "-", "-"], "a\nb\nc\nd\ne\n", ",ab\n,cd\n,e\n", 0),
    (["-f", "3", "-", "-"], "1\n2\n3\n4\n", "  12\n  34\n", 0),
  ] as [([String], String, String, Int)]) func matches_system(_ args : [String], _ input : String, _ expected : String, _ status : Int) async throws {
    let cd = try fixtures("lam_cases")
    defer { rm(cd) }
    if status == 0 {
      try await run(withStdin: input, output: expected, args: args, cd: cd)
    } else {
      try await run(withStdin: input, status: status, output: expected, error: /./, args: args, cd: cd)
    }
  }

  @Test("A maximum width that falls inside a multi-byte character") func cut_inside_character() async throws {
    // Known failure: the system lam (C's "%4.2s") counts bytes, so it cuts "é" and "日" in half and
    // writes invalid UTF-8 (one stray byte of each).  The port only ever cuts between characters,
    // because a Swift String cannot hold half a character, so it writes "h" and no part of "日".
    let cd = try fixtures("lam_known")
    defer { rm(cd) }
    let expected : [UInt8] = [32, 32, 104, 195, 116, 104, 105, 115, 10, 32, 32, 230, 151, 102, 105, 108, 101, 10, 32, 32, 32, 122, 99, 111, 110, 116, 97, 105, 110, 115, 10, 109, 117, 108, 116, 105, 112, 108, 101, 10, 108, 105, 110, 101, 115, 10]
    await withKnownIssue("lam cuts at a character boundary where the system lam cuts through a multi-byte character") {
      try await run(output: expected, args: "-f", "4.2", "wide", "one", cd: cd)
    }
  }
}
