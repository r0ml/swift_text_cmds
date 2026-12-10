// Tests of comm against the behaviour of the system comm: each case of the table was run with /usr/bin/comm (in the
// locale that is the last of the case), in a directory that has the files of the case.

import ShellTesting

@Suite(.serialized) struct commSystemTest : ShellTest {
  let cmd = "comm"
  let suiteBundle = "text_cmds_commTest"

  /// An empty directory with this name in the temporary directory
  func freshdir(_ name : String) throws -> FilePath {
    let p = try tmpdir().appending(name)
    rm(p)
    try p.createDirectory(FilePermissions(rawValue: 0o700))
    return p
  }

  /// Each case is: arguments, standard input, the files (in the directory the command is run in), the standard output and
  /// exit status of the system comm, and the locale.
  static let rows : [([String], TestData, [(String, TestData)], TestData, Int, String)] = [
    (["-3", "f1", "f2"], "", [("f1", "a\nb\nc\n"), ("f2", "apple\nbanana\ncherry\n")], "a\n\tapple\nb\n\tbanana\nc\n\tcherry\n", 0, "C"),
    (["-1", "-i", "f1", "f2"], "", [("f1", "b\na\nc\n"), ("f2", "b\na\nc\n")], "\tb\n\ta\n\tc\n", 0, "C"),
    (["-1", "f1", "f2"], "", [("f1", "x\ny\n"), ("f2", "x\ny\n")], "\tx\n\ty\n", 0, "C"),
    (["-23", "f1", "f2"], "", [("f1", "a\nb\nc\n"), ("f2", "B\nC\nD\n")], "a\nb\nc\n", 0, "C"),
    (["-2", "f1", "f2"], "", [("f1", "b\na\nc\n"), ("f2", "b\na\nc\n")], "\tb\n\ta\n\tc\n", 0, "C"),
    (["--", "f1", "f2"], "", [("f1", ""), ("f2", "a\nb\nc")], "\ta\n\tb\n\tc\n", 0, "C"),
    (["-1", "-2", "f1", "f2"], "", [("f1", "1\n10\n2\n"), ("f2", "a\nb\nc\n")], "", 0, "C"),
    (["-x", "f1", "f2"], "", [("f1", "x\ny\n"), ("f2", "")], "", 1, "C"),
    (["-i", "-3", "f1", "f2"], "", [("f1", "a\nb\nc\n"), ("f2", "a\r\nb\r\n")], "a\n\ta\r\nb\n\tb\r\nc\n", 0, "C"),
    (["-13", "f1", "f2"], "", [("f1", ""), ("f2", "apple\nbanana\ncherry\n")], "apple\nbanana\ncherry\n", 0, "C"),
    (["-2", "f1", "f2"], "", [("f1", "a\nb\nc\n"), ("f2", "banana\ncherry\ndate\n")], "a\nb\nc\n", 0, "C"),
    (["-x", "f1", "f2"], "", [("f1", "A\nb\nC\n"), ("f2", "a\nb\nc\n")], "", 1, "C"),
    (["f1", "f2"], "", [("f1", "\n\n"), ("f2", "\n\n")], "\t\t\n\t\t\n", 0, "C"),
    (["-i", "-3", "f1", "f2"], "", [("f1", "B\nC\nD\n"), ("f2", "1\n10\n2\n")], "\t1\n\t10\n\t2\nB\nC\nD\n", 0, "C"),
    (["-1", "-2", "f1", "f2"], "", [("f1", "x\ny\n"), ("f2", "banana\ncherry\ndate\n")], "", 0, "C"),
    (["-13", "-", "f2"], "B\nC\nD\n", [("f2", "b\nc\nd\n")], "b\nc\nd\n", 0, "C"),
    (["f1", "f2"], "", [("f1", ""), ("f2", "B\nC\nD\n")], "\tB\n\tC\n\tD\n", 0, "C"),
    (["-1", "-2", "f1", "f2"], "", [("f1", "b\na\nc\n"), ("f2", "a\r\nb\r\n")], "", 0, "C"),
    (["-23", "f1", "f2"], "", [("f1", "B\nC\nD\n"), ("f2", "apple\nbanana\ncherry\n")], "B\nC\nD\n", 0, "C"),
    (["-13", "f1", "f2"], "", [("f1", "a\nb\nc"), ("f2", "a\nb\nc\n")], "", 0, "C"),
    (["-2", "-", "f2"], "x\ny\n", [("f2", "b\nc\nd\n")], "x\ny\n", 0, "C"),
    (["-2", "f1", "f2"], "", [("f1", "B\nC\nD\n"), ("f2", "apple\nbanana\ncherry\n")], "B\nC\nD\n", 0, "C"),
    (["-123", "f1", "f2"], "", [("f1", "apple\nbanana\ncherry\n"), ("f2", "B\nC\nD\n")], "", 0, "C"),
    (["f1", "f2"], "", [("f1", "apple\nbanana\ncherry\n"), ("f2", "B\nC\nD\n")], "\tB\n\tC\n\tD\napple\nbanana\ncherry\n", 0, "C"),
    (["f1", "f2"], "", [("f1", "x\ny\n"), ("f2", "x\ny\n")], "\t\tx\n\t\ty\n", 0, "C"),
    (["f1", "f2"], "", [("f1", "a\r\nb\r\n"), ("f2", "b\nc\nd\n")], "a\r\n\tb\nb\r\n\tc\n\td\n", 0, "C"),
    (["-1", "-i", "f1", "f2"], "", [("f1", "a\nb\nc\n"), ("f2", "b\nc\nd\n")], "\tb\n\tc\nd\n", 0, "C"),
    (["f1", "f2"], "", [("f1", "a\nb\nc\n"), ("f2", "B\nC\nD\n")], "\tB\n\tC\n\tD\na\nb\nc\n", 0, "C"),
    (["-i", "-3", "f1", "f2"], "", [("f1", "a\nb\nc\n"), ("f2", "banana\ncherry\ndate\n")], "a\nb\n\tbanana\nc\n\tcherry\n\tdate\n", 0, "C"),
    (["-13", "f1", "f2"], "", [("f1", "a\nb\nc\n"), ("f2", "apple\nbanana\ncherry\n")], "apple\nbanana\ncherry\n", 0, "C"),
    (["-1", "-2", "f1", "f2"], "", [("f1", "a\nb\nc\n"), ("f2", "banana\ncherry\ndate\n")], "", 0, "C"),
    (["f1", "f2"], "", [("f1", "\n\n"), ("f2", "A\nb\nC\n")], "\n\n\tA\n\tb\n\tC\n", 0, "C"),
    (["--", "f1", "f2"], "", [("f1", "b\na\nc\n"), ("f2", "a\r\nb\r\n")], "\ta\r\nb\na\n\tb\r\nc\n", 0, "C"),
    (["-13", "f1", "f2"], "", [("f1", "a\na\nb\n"), ("f2", "a\nb\nc\n")], "c\n", 0, "C"),
    (["-1", "-2", "f1", "f2"], "", [("f1", "\n\n"), ("f2", "a\nb\nc\n")], "", 0, "C"),
    (["--", "f1", "f2"], "", [("f1", ""), ("f2", "a\r\nb\r\n")], "\ta\r\n\tb\r\n", 0, "C"),
    (["-1", "-i", "f1", "f2"], "", [("f1", "B\nC\nD\n"), ("f2", "B\nC\nD\n")], "\tB\n\tC\n\tD\n", 0, "C"),
    (["-13", "f1", "f2"], "", [("f1", "\n\n"), ("f2", "a\na\nb\n")], "a\na\nb\n", 0, "C"),
    (["-i", "f1", "f2"], "", [("f1", "a\na\nb\n"), ("f2", "a\na\nb\n")], "\t\ta\n\t\ta\n\t\tb\n", 0, "C"),
    (["-13", "f1", "f2"], "", [("f1", "a\r\nb\r\n"), ("f2", "b\nc\nd\n")], "b\nc\nd\n", 0, "C"),
    (["-13", "f1", "f2"], "", [("f1", "b\nc\nd\n"), ("f2", "")], "", 0, "C"),
    (["-x", "f1", "f2"], "", [("f1", "a\nb\nc\n"), ("f2", "a\na\nb\n")], "", 1, "C"),
    (["-123", "f1", "f2"], "", [("f1", ""), ("f2", "x\ny\n")], "", 0, "C"),
    (["f1", "f2"], "", [("f1", "x\ny\n"), ("f2", "a\nb\nc\n")], "\ta\n\tb\n\tc\nx\ny\n", 0, "C"),
    (["-1", "-2", "f1", "f2"], "", [("f1", ""), ("f2", "A\nb\nC\n")], "", 0, "C"),
    (["-1", "-i", "f1", "f2"], "", [("f1", "a\nb\nc"), ("f2", "")], "", 0, "C"),
    (["-2", "f1", "f2"], "", [("f1", "a\na\nb\n"), ("f2", "\n\n")], "a\na\nb\n", 0, "C"),
    (["-12", "f1", "f2"], "", [("f1", "x\ny\n"), ("f2", "a\nb\nc\n")], "", 0, "C"),
    (["-123", "f1", "f2"], "", [("f1", "a\nb\nc\n"), ("f2", "x\ny\n")], "", 0, "C"),
    (["-2", "f1", "f2"], "", [("f1", "1\n10\n2\n"), ("f2", "")], "1\n10\n2\n", 0, "C"),
    (["-i", "f1", "f2"], "", [("f1", ""), ("f2", "apple\nbanana\ncherry\n")], "\tapple\n\tbanana\n\tcherry\n", 0, "C"),
    (["--", "f1", "f2"], "", [("f1", "a\nb\nc\n"), ("f2", "a\na\nb\n")], "\t\ta\n\ta\n\t\tb\nc\n", 0, "C"),
    (["--", "f1", "f2"], "", [("f1", "b\nc\nd\n"), ("f2", "a\r\nb\r\n")], "\ta\r\nb\n\tb\r\nc\nd\n", 0, "C"),
    (["-12", "f1", "f2"], "", [("f1", "a\r\nb\r\n"), ("f2", "b\nc\nd\n")], "", 0, "C"),
    (["-123", "f1", "f2"], "", [("f1", "a\na\nb\n"), ("f2", "")], "", 0, "C"),
    (["-23", "f1", "f2"], "", [("f1", "A\nb\nC\n"), ("f2", "\n\n")], "A\nb\nC\n", 0, "C"),
    (["-2", "f1", "-"], "a\nb\nc\n", [("f1", "a\nb\nc\n")], "\ta\n\tb\n\tc\n", 0, "C"),
    (["--", "f1", "f2"], "", [("f1", "a\nb\nc\n"), ("f2", "")], "a\nb\nc\n", 0, "C"),
    (["--", "f1", "f2"], "", [("f1", "a\nb\nc\n"), ("f2", "A\nb\nC\n")], "\tA\na\n\t\tb\n\tC\nc\n", 0, "C"),
    (["-i", "-3", "f1", "f2"], "", [("f1", "a\nb\nc"), ("f2", "a\nb\nc")], "", 0, "C"),
    (["-2", "-", "f2"], "a\na\nb\n", [("f2", "b\nc\nd\n")], "a\na\n\tb\n", 0, "C"),
    (["f1", "f2"], "", [("f1", "b\na\nc\n"), ("f2", "a\nb\nc\n")], "\ta\n\t\tb\na\n\t\tc\n", 0, "C"),
    (["-x", "f1", "f2"], "", [("f1", "\n\n"), ("f2", "A\nb\nC\n")], "", 1, "C"),
    (["-13", "f1", "f2"], "", [("f1", "A\nb\nC\n"), ("f2", "\n\n")], "\n\n", 0, "C"),
    (["-i", "-3", "f1", "f2"], "", [("f1", "b\na\nc\n"), ("f2", "b\nc\nd\n")], "a\n\td\n", 0, "C"),
    (["-1", "-2", "f1", "f2"], "", [("f1", ""), ("f2", "\n\n")], "", 0, "C"),
    (["-12", "f1", "f2"], "", [("f1", "a\nb\nc\n"), ("f2", "B\nC\nD\n")], "", 0, "C"),
    (["-i", "f1", "f2"], "", [("f1", "1\n10\n2\n"), ("f2", "")], "1\n10\n2\n", 0, "C"),
    (["-1", "-i", "f1", "f2"], "", [("f1", "b\nc\nd\n"), ("f2", "a\r\nb\r\n")], "a\r\nb\r\n", 0, "C"),
    (["-i", "-3", "f1", "f2"], "", [("f1", ""), ("f2", "b\na\nc\n")], "\tb\n\ta\n\tc\n", 0, "C"),
    (["-1", "f1", "f2"], "", [("f1", "1\n10\n2\n"), ("f2", "")], "", 0, "en_US.UTF-8"),
    (["-i", "-3", "f1", "f2"], "", [("f1", "b\na\nc\n"), ("f2", "a\r\nb\r\n")], "\ta\r\nb\na\n\tb\r\nc\n", 0, "en_US.UTF-8"),
    (["-x", "f1", "f2"], "", [("f1", "B\nC\nD\n"), ("f2", "")], "", 1, "en_US.UTF-8"),
    (["-2", "f1", "f2"], "", [("f1", "a\na\nb\n"), ("f2", "A\nb\nC\n")], "a\na\n\tb\n", 0, "en_US.UTF-8"),
    (["-3", "f1", "f2"], "", [("f1", "\n\n"), ("f2", "A\nb\nC\n")], "\n\n\tA\n\tb\n\tC\n", 0, "en_US.UTF-8"),
    (["-x", "f1", "f2"], "", [("f1", "apple\nbanana\ncherry\n"), ("f2", "B\nC\nD\n")], "", 1, "en_US.UTF-8"),
    (["-i", "f1", "f2"], "", [("f1", "b\na\nc\n"), ("f2", "a\nb\nc\n")], "\ta\n\t\tb\na\n\t\tc\n", 0, "en_US.UTF-8"),
    (["-i", "f1", "f2"], "", [("f1", "b\nc\nd\n"), ("f2", "")], "b\nc\nd\n", 0, "en_US.UTF-8"),
    (["-x", "f1", "f2"], "", [("f1", ""), ("f2", "a\nb\nc\n")], "", 1, "en_US.UTF-8"),
    (["f1", "f2"], "", [("f1", "\n\n"), ("f2", "a\na\nb\n")], "\n\n\ta\n\ta\n\tb\n", 0, "en_US.UTF-8"),
    (["-1", "-2", "f1", "f2"], "", [("f1", "a\nb\nc"), ("f2", "a\nb\nc")], "a\nb\nc\n", 0, "en_US.UTF-8"),
    (["f1", "f2"], "", [("f1", "1\n10\n2\n"), ("f2", "apple\nbanana\ncherry\n")], "1\n10\n2\n\tapple\n\tbanana\n\tcherry\n", 0, "en_US.UTF-8"),
    (["-23", "f1", "f2"], "", [("f1", "A\nb\nC\n"), ("f2", "A\nb\nC\n")], "", 0, "en_US.UTF-8"),
    (["-1", "-i", "f1", "f2"], "", [("f1", "b\na\nc\n"), ("f2", "")], "", 0, "en_US.UTF-8"),
    (["-1", "-i", "f1", "f2"], "", [("f1", "b\nc\nd\n"), ("f2", "a\nb\nc\n")], "a\n\tb\n\tc\n", 0, "en_US.UTF-8"),
    (["-1", "-i", "f1", "f2"], "", [("f1", ""), ("f2", "a\nb\nc\n")], "a\nb\nc\n", 0, "en_US.UTF-8"),
    (["-i", "f1", "f2"], "", [("f1", "b\na\nc\n"), ("f2", "b\nc\nd\n")], "\t\tb\na\n\t\tc\n\td\n", 0, "en_US.UTF-8"),
    (["-12", "f1", "-"], "a\nb\nc\n", [("f1", "a\nb\nc\n")], "a\nb\nc\n", 0, "en_US.UTF-8"),
    (["-3", "f1", "f2"], "", [("f1", "café\nzebra\n"), ("f2", "café\nzebra\n")], "", 0, "en_US.UTF-8"),
    (["-3", "f1", "f2"], "", [("f1", "café\nzebra\n"), ("f2", "")], "café\nzebra\n", 0, "en_US.UTF-8"),
    (["-x", "f1", "f2"], "", [("f1", "a\nb\nc\n"), ("f2", "b\na\nc\n")], "", 1, "en_US.UTF-8"),
    (["-13", "f1", "f2"], "", [("f1", ""), ("f2", "apple\nbanana\ncherry\n")], "apple\nbanana\ncherry\n", 0, "en_US.UTF-8"),
    (["f1", "f2"], "", [("f1", "a\nb\nc\n"), ("f2", "banana\ncherry\ndate\n")], "a\nb\n\tbanana\nc\n\tcherry\n\tdate\n", 0, "en_US.UTF-8"),
    (["-12", "f1", "f2"], "", [("f1", "B\nC\nD\n"), ("f2", "1\n10\n2\n")], "", 0, "en_US.UTF-8"),
    (["--", "f1", "f2"], "", [("f1", ""), ("f2", "A\nb\nC\n")], "\tA\n\tb\n\tC\n", 0, "en_US.UTF-8"),
    (["--", "f1", "f2"], "", [("f1", "b\nc\nd\n"), ("f2", "")], "b\nc\nd\n", 0, "en_US.UTF-8"),
    (["-13", "f1", "f2"], "", [("f1", "a\nb\nc\n"), ("f2", "x\ny\n")], "x\ny\n", 0, "en_US.UTF-8"),
    (["-i", "-3", "f1", "f2"], "", [("f1", ""), ("f2", "apple\nbanana\ncherry\n")], "\tapple\n\tbanana\n\tcherry\n", 0, "en_US.UTF-8"),
    (["-x", "f1", "f2"], "", [("f1", "a\nb\nc"), ("f2", "a\nb\nc")], "", 1, "en_US.UTF-8"),
    (["-123", "f1", "f2"], "", [("f1", "apple\nbanana\ncherry\n"), ("f2", "1\n10\n2\n")], "", 0, "en_US.UTF-8"),
    (["-1", "-i", "f1", "f2"], "", [("f1", ""), ("f2", "")], "", 0, "en_US.UTF-8"),
    (["-123", "f1", "f2"], "", [("f1", "1\n10\n2\n"), ("f2", "")], "", 0, "en_US.UTF-8"),
    (["-1", "-2", "f1", "f2"], "", [("f1", "b\nc\nd\n"), ("f2", "")], "", 0, "en_US.UTF-8"),
    (["-23", "f1", "f2"], "", [("f1", ""), ("f2", "x\ny\n")], "", 0, "en_US.UTF-8"),
    (["-1", "-i", "f1", "f2"], "", [("f1", "apple\nbanana\ncherry\n"), ("f2", "a\nb\nc\n")], "a\nb\nc\n", 0, "en_US.UTF-8"),
    (["f1", "f2"], "", [("f1", ""), ("f2", "café\nzebra\n")], "\tcafé\n\tzebra\n", 0, "en_US.UTF-8"),
    (["-i", "f1", "f2"], "", [("f1", "a\r\nb\r\n"), ("f2", "b\na\nc\n")], "a\r\n\tb\n\ta\nb\r\n\tc\n", 0, "en_US.UTF-8"),
    (["-x", "f1", "f2"], "", [("f1", "x\ny\n"), ("f2", "banana\ncherry\ndate\n")], "", 1, "en_US.UTF-8"),
    (["-2", "f1", "f2"], "", [("f1", "A\nb\nC\n"), ("f2", "a\nb\nc\n")], "A\n\tb\nC\n", 0, "en_US.UTF-8"),
    (["-x", "f1", "f2"], "", [("f1", "\n\n"), ("f2", "\n\n")], "", 1, "en_US.UTF-8"),
    (["--", "f1", "f2"], "", [("f1", "a\r\nb\r\n"), ("f2", "b\na\nc\n")], "a\r\n\tb\n\ta\nb\r\n\tc\n", 0, "en_US.UTF-8"),
    (["-12", "f1", "f2"], "", [("f1", "a\r\nb\r\n"), ("f2", "a\r\nb\r\n")], "a\r\nb\r\n", 0, "en_US.UTF-8"),
    (["-i", "-3", "f1", "f2"], "", [("f1", "a\r\nb\r\n"), ("f2", "")], "a\r\nb\r\n", 0, "en_US.UTF-8"),
    (["-1", "f1", "f2"], "", [("f1", "a\nb\nc\n"), ("f2", "\n\n")], "\n\n", 0, "en_US.UTF-8"),
    (["-1", "-2", "f1", "f2"], "", [("f1", "café\nzebra\n"), ("f2", "café\nzebra\n")], "café\nzebra\n", 0, "en_US.UTF-8"),
    (["-i", "f1", "f2"], "", [("f1", "a\nb\nc\n"), ("f2", "a\na\nb\n")], "\t\ta\n\ta\n\t\tb\nc\n", 0, "en_US.UTF-8"),
    (["--", "f1", "f2"], "", [("f1", "café\nzebra\n"), ("f2", "café\nzebra\n")], "\t\tcafé\n\t\tzebra\n", 0, "en_US.UTF-8"),
    (["--", "f1", "f2"], "", [("f1", "B\nC\nD\n"), ("f2", "apple\nbanana\ncherry\n")], "\tapple\nB\n\tbanana\nC\n\tcherry\nD\n", 0, "en_US.UTF-8"),
    (["-12", "f1", "f2"], "", [("f1", "x\ny\n"), ("f2", "")], "", 0, "en_US.UTF-8"),
    (["-x", "f1", "f2"], "", [("f1", "b\nc\nd\n"), ("f2", "b\nc\nd\n")], "", 1, "en_US.UTF-8"),
    (["-i", "-3", "f1", "f2"], "", [("f1", "a\nb\nc\n"), ("f2", "b\na\nc\n")], "a\n\ta\n", 0, "en_US.UTF-8"),
    (["-1", "-2", "f1", "f2"], "", [("f1", "A\nb\nC\n"), ("f2", "a\na\nb\n")], "b\n", 0, "en_US.UTF-8"),
    (["-i", "f1", "f2"], "", [("f1", ""), ("f2", "b\nc\nd\n")], "\tb\n\tc\n\td\n", 0, "en_US.UTF-8"),
    (["-i", "-3", "f1", "f2"], "", [("f1", "a\nb\nc\n"), ("f2", "1\n10\n2\n")], "\t1\n\t10\n\t2\na\nb\nc\n", 0, "en_US.UTF-8"),
    (["-123", "f1", "f2"], "", [("f1", "banana\ncherry\ndate\n"), ("f2", "banana\ncherry\ndate\n")], "", 0, "en_US.UTF-8"),
    (["f1", "f2"], "", [("f1", ""), ("f2", "a\na\nb\n")], "\ta\n\ta\n\tb\n", 0, "en_US.UTF-8"),
    (["--", "f1", "f2"], "", [("f1", ""), ("f2", "banana\ncherry\ndate\n")], "\tbanana\n\tcherry\n\tdate\n", 0, "en_US.UTF-8"),
    (["--", "f1", "f2"], "", [("f1", ""), ("f2", "1\n10\n2\n")], "\t1\n\t10\n\t2\n", 0, "en_US.UTF-8"),
    (["-", "f2"], "a\nb\nc\n", [("f2", "b\nc\nd\n")], "a\n\t\tb\n\t\tc\n\td\n", 0, "en_US.UTF-8"),
    (["-1", "-i", "f1", "f2"], "", [("f1", "banana\ncherry\ndate\n"), ("f2", "banana\ncherry\ndate\n")], "\tbanana\n\tcherry\n\tdate\n", 0, "en_US.UTF-8"),
    (["-123", "f1", "f2"], "", [("f1", "B\nC\nD\n"), ("f2", "a\nb\nc\n")], "", 0, "en_US.UTF-8"),
    (["-1", "-2", "f1", "f2"], "", [("f1", "a\nb\nc\n"), ("f2", "A\nb\nC\n")], "b\n", 0, "en_US.UTF-8"),
    (["-1", "-i", "f1", "f2"], "", [("f1", "x\ny\n"), ("f2", "")], "", 0, "en_US.UTF-8"),
    (["f1", "f2"], "", [("f1", "a\r\nb\r\n"), ("f2", "b\na\nc\n")], "a\r\n\tb\n\ta\nb\r\n\tc\n", 0, "en_US.UTF-8"),
    (["-13", "f1", "f2"], "", [("f1", "a\nb\nc\n"), ("f2", "")], "", 0, "en_US.UTF-8"),
    (["-2", "f1", "-"], "a\nb\nc\n", [("f1", "a\nb\nc\n")], "\ta\n\tb\n\tc\n", 0, "en_US.UTF-8"),
    (["-3", "f1", "f2"], "", [("f1", "1\n10\n2\n"), ("f2", "apple\nbanana\ncherry\n")], "1\n10\n2\n\tapple\n\tbanana\n\tcherry\n", 0, "en_US.UTF-8"),
    (["--", "f1", "f2"], "", [("f1", "a\na\nb\n"), ("f2", "")], "a\na\nb\n", 0, "en_US.UTF-8"),
    (["-1", "-i", "f1", "f2"], "", [("f1", ""), ("f2", "A\nb\nC\n")], "A\nb\nC\n", 0, "en_US.UTF-8"),
    (["-12", "f1", "f2"], "", [("f1", ""), ("f2", "a\nb\nc")], "", 0, "en_US.UTF-8"),
  ]

  @Test("Output matches the system comm", arguments: rows) func matches_system(_ args : [String], _ input : TestData, _ files : [(String, TestData)], _ expected : TestData, _ status : Int, _ locale : String) async throws {
    let d = try freshdir("comm_system")
    defer { rm(d) }
    for (name, contents) in files {
      _ = try tmpfile("comm_system/\(name)", try contents.bytes(self))
    }
    if status == 0 {
      try await run(withStdin: try input.stdin(self), output: try expected.expectation(self), args: args, env: ["LC_ALL": locale], cd: d)
    } else {
      try await run(withStdin: try input.stdin(self), status: status, output: try expected.expectation(self), args: args, env: ["LC_ALL": locale], cd: d)
    }
  }

  @Test("Both files can be the standard input: the system comm then reads the lines of the two files alternately from it (known difference)") func both_standard_input() async throws {
    await withKnownIssue("the two files each read the standard input on their own") {
      try await run(withStdin: "a\nb\nc\n", output: "a\n\tb\nc\n", args: "-", "-", env: ["LC_ALL": "C"])
    }
  }
}
