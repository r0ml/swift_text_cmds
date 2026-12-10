// Tests of the files that csplit writes against the files that the system csplit writes, in the cases of the table
// (the standard output is compared in csplitSystemTest).

import ShellTesting

@Suite(.serialized) struct csplitFilesTest : ShellTest {
  let cmd = "csplit"
  let suiteBundle = "text_cmds_csplitTest"

  /// Each case is: the patterns, the input, and the files (name and contents) that the system csplit -s wrote.
  static let rows : [([String], TestData, [(String, TestData)])] = [
    (["3"], "a\nb\nfoo 1\nc\nd\nfoo 2\ne\nf\nfoo 3\ng\n", [("xx00", "a\nb\n"), ("xx01", "foo 1\nc\nd\nfoo 2\ne\nf\nfoo 3\ng\n")]),
    (["3"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\nline 11\nline 12\n", [("xx00", "line 1\nline 2\n"), ("xx01", "line 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\nline 11\nline 12\n")]),
    (["3"], "x\ny", [("xx00", "x\ny")]),
    (["2", "4"], "a\nb\nfoo 1\nc\nd\nfoo 2\ne\nf\nfoo 3\ng\n", [("xx00", "a\n"), ("xx01", "b\nfoo 1\n"), ("xx02", "c\nd\nfoo 2\ne\nf\nfoo 3\ng\n")]),
    (["2", "4"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\nline 11\nline 12\n", [("xx00", "line 1\n"), ("xx01", "line 2\nline 3\n"), ("xx02", "line 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\nline 11\nline 12\n")]),
    (["/foo/"], "a\nb\nfoo 1\nc\nd\nfoo 2\ne\nf\nfoo 3\ng\n", [("xx00", "a\nb\n"), ("xx01", "foo 1\nc\nd\nfoo 2\ne\nf\nfoo 3\ng\n")]),
    (["/foo/+1"], "a\nb\nfoo 1\nc\nd\nfoo 2\ne\nf\nfoo 3\ng\n", [("xx00", "a\nb\nfoo 1\n"), ("xx01", "c\nd\nfoo 2\ne\nf\nfoo 3\ng\n")]),
    (["/foo/-1"], "a\nb\nfoo 1\nc\nd\nfoo 2\ne\nf\nfoo 3\ng\n", [("xx00", "a\n"), ("xx01", "b\nfoo 1\nc\nd\nfoo 2\ne\nf\nfoo 3\ng\n")]),
    (["/foo/+2", "/foo/"], "a\nb\nfoo 1\nc\nd\nfoo 2\ne\nf\nfoo 3\ng\n", [("xx00", "a\nb\nfoo 1\nc\n"), ("xx01", "d\n"), ("xx02", "foo 2\ne\nf\nfoo 3\ng\n")]),
    (["%foo%"], "a\nb\nfoo 1\nc\nd\nfoo 2\ne\nf\nfoo 3\ng\n", [("xx00", "foo 1\nc\nd\nfoo 2\ne\nf\nfoo 3\ng\n")]),
    (["%foo%", "/foo/"], "a\nb\nfoo 1\nc\nd\nfoo 2\ne\nf\nfoo 3\ng\n", [("xx00", "foo 1\nc\nd\n"), ("xx01", "foo 2\ne\nf\nfoo 3\ng\n")]),
    (["/foo/", "%foo%"], "a\nb\nfoo 1\nc\nd\nfoo 2\ne\nf\nfoo 3\ng\n", [("xx00", "a\nb\n"), ("xx01", "foo 2\ne\nf\nfoo 3\ng\n")]),
    (["/foo 2/-1", "5"], "a\nb\nfoo 1\nc\nd\nfoo 2\ne\nf\nfoo 3\ng\n", [("xx00", "a\nb\nfoo 1\nc\n"), ("xx01", ""), ("xx02", "d\nfoo 2\ne\nf\nfoo 3\ng\n")]),
    (["/foo/", "3"], "a\nb\nfoo 1\nc\nd\nfoo 2\ne\nf\nfoo 3\ng\n", [("xx00", "a\nb\n"), ("xx01", ""), ("xx02", "foo 1\nc\nd\nfoo 2\ne\nf\nfoo 3\ng\n")]),
    (["/foo/-2", "/foo/-2"], "a\nb\nfoo 1\nc\nd\nfoo 2\ne\nf\nfoo 3\ng\n", [("xx00", ""), ("xx01", ""), ("xx02", "a\nb\nfoo 1\nc\nd\nfoo 2\ne\nf\nfoo 3\ng\n")]),
    (["/foo 3/+1"], "a\nb\nfoo 1\nc\nd\nfoo 2\ne\nf\nfoo 3\ng\n", [("xx00", "a\nb\nfoo 1\nc\nd\nfoo 2\ne\nf\nfoo 3\n"), ("xx01", "g\n")]),
    (["/line 12/+5"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\nline 11\nline 12\n", [("xx00", "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\nline 11\nline 12\n")]),
    (["13"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\nline 11\nline 12\n", [("xx00", "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\nline 11\nline 12\n"), ("xx01", "")]),
  ]

  @Test("Files match the system csplit", arguments: rows) func files_match_system(_ patterns : [String], _ input : TestData, _ expected : [(String, TestData)]) async throws {
    let d = try tmpdir().appending("csplit_files")
    rm(d)
    try d.createDirectory(FilePermissions(rawValue: 0o700))
    defer { rm(d) }
    _ = try tmpfile("csplit_files/in", try input.bytes(self))
    try await run(withStdin: "", output: "", args: ["-s", "in"] + patterns, cd: d)
    for (name, contents) in expected {
      let fh = try FileDescriptor(forReading: d.appending(name).string)
      let got = try fh.readToEnd()
      try fh.close()
      #expect(got == (try contents.bytes(self)), "\(name) for \(patterns)")
    }
  }
}
