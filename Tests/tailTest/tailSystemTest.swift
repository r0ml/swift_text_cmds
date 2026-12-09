// Tests of tail against the behaviour of the system tail: each case of the table was run with /usr/bin/tail.

import ShellTesting

@Suite(.serialized) struct tailSystemTest : ShellTest {
  let cmd = "tail"
  let suiteBundle = "tailTest"

  /// An empty directory with this name in the temporary directory
  func freshdir(_ name : String) throws -> FilePath {
    let p = try tmpdir().appending(name)
    rm(p)
    try p.createDirectory(FilePermissions(rawValue: 0o700))
    return p
  }

  /// Each case is: arguments, standard input, the files (named f1 and f2) in the directory, and the standard output
  /// and exit status of the system tail.
  @Test("Output matches the system tail", arguments: [
    ([], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\n", [], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\n", 0),
    ([], "a\nb\nc", [], "a\nb\nc", 0),
    ([], "line 1\nline 2\n", [], "line 1\nline 2\n", 0),
    ([], "a", [], "a", 0),
    ([], "ab\ncd\nef", [], "ab\ncd\nef", 0),
    (["-n", "3"], "no newline", [], "no newline", 0),
    (["-n", "3"], "x\n", [], "x\n", 0),
    (["-n", "3"], "\n", [], "\n", 0),
    (["-n", "3"], "ab\ncd\nef\n", [], "ab\ncd\nef\n", 0),
    (["-n", "0"], "", [], "", 0),
    (["-n", "0"], "\n\n\n", [], "", 0),
    (["-n", "0"], "é\néé\n", [], "", 0),
    (["-n", "0"], "\n\n", [], "", 0),
    (["-n", "1"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\n", [], "line 10\n", 0),
    (["-n", "1"], "a\nb\nc", [], "c", 0),
    (["-n", "1"], "line 1\nline 2\n", [], "line 2\n", 0),
    (["-n", "1"], "a", [], "a", 0),
    (["-n", "1"], "ab\ncd\nef", [], "ef", 0),
    (["-n", "100"], "no newline", [], "no newline", 0),
    (["-n", "100"], "x\n", [], "x\n", 0),
    (["-n", "100"], "\n", [], "\n", 0),
    (["-n", "100"], "ab\ncd\nef\n", [], "ab\ncd\nef\n", 0),
    (["-3"], "", [], "", 0),
    (["-3"], "\n\n\n", [], "\n\n\n", 0),
    (["-3"], "é\néé\n", [], "é\néé\n", 0),
    (["-3"], "\n\n", [], "\n\n", 0),
    (["-n", "+3"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\n", [], "line 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\n", 0),
    (["-n", "+3"], "a\nb\nc", [], "c", 0),
    (["-n", "+3"], "line 1\nline 2\n", [], "", 0),
    (["-n", "+3"], "a", [], "", 0),
    (["-n", "+3"], "ab\ncd\nef", [], "ef", 0),
    (["+3"], "no newline", [], "", 0),
    (["+3"], "x\n", [], "", 0),
    (["+3"], "\n", [], "", 0),
    (["+3"], "ab\ncd\nef\n", [], "ef\n", 0),
    (["-n", "+0"], "", [], "", 0),
    (["-n", "+0"], "\n\n\n", [], "\n\n\n", 0),
    (["-n", "+0"], "é\néé\n", [], "é\néé\n", 0),
    (["-n", "+0"], "\n\n", [], "\n\n", 0),
    (["-n", "+1"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\n", [], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\n", 0),
    (["-n", "+1"], "a\nb\nc", [], "a\nb\nc", 0),
    (["-n", "+1"], "line 1\nline 2\n", [], "line 1\nline 2\n", 0),
    (["-n", "+1"], "a", [], "a", 0),
    (["-n", "+1"], "ab\ncd\nef", [], "ab\ncd\nef", 0),
    (["-n", "+100"], "no newline", [], "", 0),
    (["-n", "+100"], "x\n", [], "", 0),
    (["-n", "+100"], "\n", [], "", 0),
    (["-n", "+100"], "ab\ncd\nef\n", [], "", 0),
    (["-c", "10"], "", [], "", 0),
    (["-c", "10"], "\n\n\n", [], "\n\n\n", 0),
    (["-c", "10"], "é\néé\n", [], "é\néé\n", 0),
    (["-c", "10"], "\n\n", [], "\n\n", 0),
    (["-c", "0"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\n", [], "", 0),
    (["-c", "0"], "a\nb\nc", [], "", 0),
    (["-c", "0"], "line 1\nline 2\n", [], "", 0),
    (["-c", "0"], "a", [], "", 0),
    (["-c", "0"], "ab\ncd\nef", [], "", 0),
    (["-c", "+10"], "no newline", [], "e", 0),
    (["-c", "+10"], "x\n", [], "", 0),
    (["-c", "+10"], "\n", [], "", 0),
    (["-c", "+10"], "ab\ncd\nef\n", [], "", 0),
    (["-c", "+0"], "", [], "", 0),
    (["-c", "+0"], "\n\n\n", [], "\n\n\n", 0),
    (["-c", "+0"], "é\néé\n", [], "é\néé\n", 0),
    (["-c", "+0"], "\n\n", [], "\n\n", 0),
    (["-c", "1000"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\n", [], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\n", 0),
    (["-c", "1000"], "a\nb\nc", [], "a\nb\nc", 0),
    (["-c", "1000"], "line 1\nline 2\n", [], "line 1\nline 2\n", 0),
    (["-c", "1000"], "a", [], "a", 0),
    (["-c", "1000"], "ab\ncd\nef", [], "ab\ncd\nef", 0),
    (["-r"], "no newline", [], "no newline", 0),
    (["-r"], "x\n", [], "x\n", 0),
    (["-r"], "\n", [], "", 0),
    (["-r"], "ab\ncd\nef\n", [], "ef\ncd\nab\n", 0),
    (["-r", "-n", "3"], "", [], "", 0),
    (["-r", "-n", "3"], "\n\n\n", [], "\n\n\n", 0),
    (["-r", "-n", "3"], "é\néé\n", [], "éé\né\n", 0),
    (["-r", "-n", "3"], "\n\n", [], "\n\n", 0),
    (["-r", "-c", "10"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\n", [], "line 10\n9\n", 0),
    (["-r", "-c", "10"], "a\nb\nc", [], "cb\n", 0),
    (["-r", "-c", "10"], "line 1\nline 2\n", [], "line 2\n 1\n", 0),
    (["-r", "-c", "10"], "a", [], "", 0),
    (["-r", "-c", "10"], "ab\ncd\nef", [], "efcd\n", 0),
    (["-r", "-n", "+3"], "no newline", [], "no newline", 0),
    (["-r", "-n", "+3"], "x\n", [], "x\n", 0),
    (["-r", "-n", "+3"], "\n", [], "\n", 0),
    (["-r", "-n", "+3"], "ab\ncd\nef\n", [], "ef\ncd\n", 0),
    (["-r", "-n", "0"], "", [], "", 0),
    (["-r", "-n", "0"], "\n\n\n", [], "", 0),
    (["-r", "-n", "0"], "é\néé\n", [], "", 0),
    (["-r", "-n", "0"], "\n\n", [], "", 0),
    (["-r", "-n", "100"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\n", [], "line 10\nline 9\nline 8\nline 7\nline 6\nline 5\nline 4\nline 3\nline 2\nline 1\n", 0),
    (["-r", "-n", "100"], "a\nb\nc", [], "cb\na\n", 0),
    (["-r", "-n", "100"], "line 1\nline 2\n", [], "line 2\nline 1\n", 0),
    (["-r", "-n", "100"], "a", [], "a", 0),
    (["-r", "-n", "100"], "ab\ncd\nef", [], "efcd\nab\n", 0),
    (["-b", "1"], "no newline", [], "e", 0),
    (["-b", "1"], "x\n", [], "\n", 0),
    (["-b", "1"], "\n", [], "\n", 0),
    (["-b", "1"], "ab\ncd\nef\n", [], "\n", 0),
    (["-b", "+1"], "", [], "", 0),
    (["-b", "+1"], "\n\n\n", [], "", 0),
    (["-b", "+1"], "é\néé\n", [], "", 0),
    (["-b", "+1"], "\n\n", [], "", 0),
    (["-b", "2"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\n", [], "0\n", 0),
    (["-b", "2"], "a\nb\nc", [], "\nc", 0),
    (["-b", "2"], "line 1\nline 2\n", [], "2\n", 0),
    (["-b", "2"], "\n\n", [], "\n\n", 0),
    (["-n", "3", "-c", "4"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\n", [], "", 1),
    (["-n", "3", "-c", "4"], "a\nb\nc", [], "", 1),
    (["-n", "3", "-c", "4"], "line 1\nline 2\n", [], "", 1),
    (["-n", "3", "-c", "4"], "a", [], "", 1),
    (["-n", "3", "-c", "4"], "ab\ncd\nef", [], "", 1),
    (["-q"], "no newline", [], "no newline", 0),
    (["-q"], "x\n", [], "x\n", 0),
    (["-q"], "\n", [], "\n", 0),
    (["-q"], "ab\ncd\nef\n", [], "ab\ncd\nef\n", 0),
    (["-v"], "", [], "", 0),
    (["-v"], "\n\n\n", [], "\n\n\n", 0),
    (["-v"], "é\néé\n", [], "é\néé\n", 0),
    (["-v"], "\n\n", [], "\n\n", 0),
    (["-n", "-3"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\n", [], "line 8\nline 9\nline 10\n", 0),
    (["-n", "-3"], "a\nb\nc", [], "a\nb\nc", 0),
    (["-n", "-3"], "line 1\nline 2\n", [], "line 1\nline 2\n", 0),
    (["-n", "-3"], "a", [], "a", 0),
    (["-n", "-3"], "ab\ncd\nef", [], "ab\ncd\nef", 0),
    (["-c", "-3"], "no newline", [], "ine", 0),
    (["-c", "-3"], "x\n", [], "x\n", 0),
    (["-c", "-3"], "\n", [], "\n", 0),
    (["-c", "-3"], "ab\ncd\nef\n", [], "ef\n", 0),
    (["-n", "x"], "", [], "", 1),
    (["-n", "x"], "\n\n\n", [], "", 1),
    (["-n", "x"], "é\néé\n", [], "", 1),
    (["-n", "x"], "\n\n", [], "", 1),
    (["-n", "3x"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\n", [], "", 1),
    (["-n", "3x"], "a\nb\nc", [], "", 1),
    (["-n", "3x"], "line 1\nline 2\n", [], "", 1),
    (["-n", "3x"], "a", [], "", 1),
    (["-n", "3x"], "ab\ncd\nef", [], "", 1),
    (["-n", ""], "no newline", [], "", 1),
    (["-n", ""], "x\n", [], "", 1),
    (["-n", ""], "\n", [], "", 1),
    (["-n", ""], "ab\ncd\nef\n", [], "", 1),
    (["-c", "x"], "", [], "", 1),
    (["-c", "x"], "\n\n\n", [], "", 1),
    (["-c", "x"], "é\néé\n", [], "", 1),
    (["-c", "x"], "\n\n", [], "", 1),
    (["-z"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\n", [], "", 1),
    (["-z"], "a\nb\nc", [], "", 1),
    (["-z"], "line 1\nline 2\n", [], "", 1),
    (["-z"], "a", [], "", 1),
    (["-z"], "ab\ncd\nef", [], "", 1),
    (["-n", "1k"], "no newline", [], "no newline", 0),
    (["-n", "1k"], "x\n", [], "x\n", 0),
    (["-n", "1k"], "\n", [], "\n", 0),
    (["-n", "1k"], "ab\ncd\nef\n", [], "ab\ncd\nef\n", 0),
    (["-c", "1k"], "", [], "", 0),
    (["-c", "1k"], "\n\n\n", [], "\n\n\n", 0),
    (["-c", "1k"], "é\néé\n", [], "é\néé\n", 0),
    (["-c", "1k"], "\n\n", [], "\n\n", 0),
    (["-c", "1K"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\n", [], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\n", 0),
    (["-c", "1K"], "a\nb\nc", [], "a\nb\nc", 0),
    (["-c", "1K"], "line 1\nline 2\n", [], "line 1\nline 2\n", 0),
    (["-c", "1K"], "a", [], "a", 0),
    (["-c", "1K"], "ab\ncd\nef", [], "ab\ncd\nef", 0),
    (["-n", "999999999999999999999"], "no newline", [], "", 1),
    (["-n", "999999999999999999999"], "x\n", [], "", 1),
    (["-n", "999999999999999999999"], "\n", [], "", 1),
    (["-n", "999999999999999999999"], "ab\ncd\nef\n", [], "", 1),
    (["-r", "-b", "2"], "", [], "", 0),
    (["-r", "-b", "2"], "\n\n\n", [], "\n\n", 0),
    (["-r", "-b", "2"], "\n", [], "", 0),
    (["-r", "-b", "2"], "ab\ncd\nef\n", [], "f\n", 0),
    (["-r", "-b", "+2"], "", [], "", 1),
    (["-r", "-b", "+2"], "\n\n\n", [], "", 1),
    (["-r", "-b", "+2"], "é\néé\n", [], "", 1),
    (["-r", "-b", "+2"], "\n\n", [], "", 1),
    (["-r", "-c", "+3"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\n", [], "0\n", 0),
    (["-r", "-c", "+3"], "a\nb\nc", [], "c\n", 0),
    (["-r", "-c", "+3"], "line 1\nline 2\n", [], "2\n", 0),
    (["-r", "-c", "+3"], "\n\n", [], "\n\n", 0),
    (["-5", "-n", "2"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\n", [], "", 1),
    (["-5", "-n", "2"], "a\nb\nc", [], "", 1),
    (["-5", "-n", "2"], "line 1\nline 2\n", [], "", 1),
    (["-5", "-n", "2"], "a", [], "", 1),
    (["-5", "-n", "2"], "ab\ncd\nef", [], "", 1),
    (["-n", "-0"], "no newline", [], "", 0),
    (["-n", "-0"], "x\n", [], "", 0),
    (["-n", "-0"], "\n", [], "", 0),
    (["-n", "-0"], "ab\ncd\nef\n", [], "", 0),
    (["-c", "-0"], "", [], "", 0),
    (["-c", "-0"], "\n\n\n", [], "", 0),
    (["-c", "-0"], "é\néé\n", [], "", 0),
    (["-c", "-0"], "\n\n", [], "", 0),
    (["-r", "-c", "0"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\n", [], "", 0),
    (["-r", "-c", "0"], "a\nb\nc", [], "", 0),
    (["-r", "-c", "0"], "line 1\nline 2\n", [], "", 0),
    (["-r", "-c", "0"], "a", [], "", 0),
    (["-r", "-c", "0"], "ab\ncd\nef", [], "", 0),
    (["nosuch"], "", [], "", 1),
    (["f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\nline 1\nline 2\nline 3\n", 1),
    (["-n", "3", "nosuch"], "", [], "", 1),
    (["-n", "3", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\nline 1\nline 2\nline 3\n", 1),
    (["-n", "0", "nosuch"], "", [], "", 1),
    (["-n", "0", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\n", 1),
    (["-n", "1", "nosuch"], "", [], "", 1),
    (["-n", "1", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\nline 3\n", 1),
    (["-n", "100", "nosuch"], "", [], "", 1),
    (["-n", "100", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\nline 1\nline 2\nline 3\n", 1),
    (["-3", "nosuch"], "", [], "", 1),
    (["-3", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\nline 1\nline 2\nline 3\n", 1),
    (["-n", "+3", "nosuch"], "", [], "", 1),
    (["-n", "+3", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\nline 3\n", 1),
    (["+3", "nosuch"], "", [], "", 1),
    (["+3", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\nline 3\n", 1),
    (["-n", "+0", "nosuch"], "", [], "", 1),
    (["-n", "+0", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\nline 1\nline 2\nline 3\n", 1),
    (["-n", "+1", "nosuch"], "", [], "", 1),
    (["-n", "+1", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\nline 1\nline 2\nline 3\n", 1),
    (["-n", "+100", "nosuch"], "", [], "", 1),
    (["-n", "+100", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\n", 1),
    (["-c", "10", "nosuch"], "", [], "", 1),
    (["-c", "10", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\n 2\nline 3\n", 1),
    (["-c", "0", "nosuch"], "", [], "", 1),
    (["-c", "0", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\n", 1),
    (["-c", "+10", "nosuch"], "", [], "", 1),
    (["-c", "+10", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\nne 2\nline 3\n", 1),
    (["-c", "+0", "nosuch"], "", [], "", 1),
    (["-c", "+0", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\nline 1\nline 2\nline 3\n", 1),
    (["-c", "1000", "nosuch"], "", [], "", 1),
    (["-c", "1000", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\nline 1\nline 2\nline 3\n", 1),
    (["-r", "nosuch"], "", [], "", 1),
    (["-r", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\nline 3\nline 2\nline 1\n", 1),
    (["-r", "-n", "3", "nosuch"], "", [], "", 1),
    (["-r", "-n", "3", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\nline 3\nline 2\nline 1\n", 1),
    (["-r", "-c", "10", "nosuch"], "", [], "", 1),
    (["-r", "-c", "10", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\nline 3\n 2\n", 1),
    (["-r", "-n", "+3", "nosuch"], "", [], "", 1),
    (["-r", "-n", "+3", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\nline 3\nline 2\n", 1),
    (["-r", "-n", "0", "nosuch"], "", [], "", 1),
    (["-r", "-n", "0", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\n", 1),
    (["-r", "-n", "100", "nosuch"], "", [], "", 1),
    (["-r", "-n", "100", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\nline 3\nline 2\nline 1\n", 1),
    (["-b", "1", "nosuch"], "", [], "", 1),
    (["-b", "1", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\n\n", 1),
    (["-b", "+1", "nosuch"], "", [], "", 1),
    (["-b", "+1", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\n", 1),
    (["-b", "2", "nosuch"], "", [], "", 1),
    (["-b", "2", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\n3\n", 1),
    (["-n", "3", "-c", "4", "nosuch"], "", [], "", 1),
    (["-n", "3", "-c", "4", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "", 1),
    (["-q", "nosuch"], "", [], "", 1),
    (["-q", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "line 1\nline 2\nline 3\n", 1),
    (["-v", "nosuch"], "", [], "", 1),
    (["-v", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\nline 1\nline 2\nline 3\n", 1),
    (["-n", "-3", "nosuch"], "", [], "", 1),
    (["-n", "-3", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\nline 1\nline 2\nline 3\n", 1),
    (["-c", "-3", "nosuch"], "", [], "", 1),
    (["-c", "-3", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\n 3\n", 1),
    (["-n", "x", "nosuch"], "", [], "", 1),
    (["-n", "x", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "", 1),
    (["-n", "3x", "nosuch"], "", [], "", 1),
    (["-n", "3x", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "", 1),
    (["-n", "", "nosuch"], "", [], "", 1),
    (["-n", "", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "", 1),
    (["-c", "x", "nosuch"], "", [], "", 1),
    (["-c", "x", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "", 1),
    (["-z", "nosuch"], "", [], "", 1),
    (["-z", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "", 1),
    (["-n", "1k", "nosuch"], "", [], "", 1),
    (["-n", "1k", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\nline 1\nline 2\nline 3\n", 1),
    (["-c", "1k", "nosuch"], "", [], "", 1),
    (["-c", "1k", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\nline 1\nline 2\nline 3\n", 1),
    (["-c", "1K", "nosuch"], "", [], "", 1),
    (["-c", "1K", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\nline 1\nline 2\nline 3\n", 1),
    (["-n", "999999999999999999999", "nosuch"], "", [], "", 1),
    (["-n", "999999999999999999999", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "", 1),
    (["-r", "-b", "2", "nosuch"], "", [], "", 1),
    (["-r", "-b", "2", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\n3\n", 1),
    (["-r", "-b", "+2", "nosuch"], "", [], "", 1),
    (["-r", "-b", "+2", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\nline 3\nline 2\nline 1\n", 1),
    (["-r", "-c", "+3", "nosuch"], "", [], "", 1),
    (["-r", "-c", "+3", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\n3\n", 1),
    (["-5", "-n", "2", "nosuch"], "", [], "", 1),
    (["-5", "-n", "2", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "", 1),
    (["-n", "-0", "nosuch"], "", [], "", 1),
    (["-n", "-0", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\n", 1),
    (["-c", "-0", "nosuch"], "", [], "", 1),
    (["-c", "-0", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\n", 1),
    (["-r", "-c", "0", "nosuch"], "", [], "", 1),
    (["-r", "-c", "0", "f1", "-"], "line 1\nline 2\nline 3\nline 4\nline 5\nline 6\n", [("f1", "line 1\nline 2\nline 3\n")], "==> f1 <==\n", 1),
    (["-r", "f1"], "", [("f1", "")], "", 0),
    (["-2", "f1"], "", [("f1", "axyz\n")], "axyz\n", 0),
    (["-c", "-3", "-r"], "qqqqéaxyz\n\n", [], "\nz\n", 0),
    (["-b", "+10", "f1"], "", [("f1", "qqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq ")], "", 1),
    (["-n", "+50", "-v", "f1"], "", [("f1", "bbé\n\nqqqqqqqqqqqqqqqq\nabb\n\n")], "==> f1 <==\n", 0),
    (["-r"], "cccccc qqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq\ncccqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq\n ccccccxyz\nbbaé\nqqqqqqqqq\n xyz\nxyz\néaxyz\n\nqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq \n\nxyz\n\ncccqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq\nxyz\nbb xyz\nxyz\n", [], "xyz\nbb xyz\nxyz\ncccqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq\n\nxyz\n\nqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq \n\néaxyz\nxyz\n xyz\nqqqqqqqqq\nbbaé\n ccccccxyz\ncccqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq\ncccccc qqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq\n", 0),
    (["f1", "f2"], "", [("f1", ""), ("f2", "ééxyz\n qqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqaccc\nqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq \nqqqqqqqqqqqqqqq\n\n\nxyz\nbbéxyz\n\n  éxyz\n\ncccécccé bbqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq\nqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqccc é")], "==> f1 <==\n\n==> f2 <==\nqqqqqqqqqqqqqqq\n\n\nxyz\nbbéxyz\n\n  éxyz\n\ncccécccé bbqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq\nqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqccc é", 0),
    (["+3", "-r"], "", [], "", 0),
    (["-b", "2", "-r"], "é", [], "é", 0),
    (["-b", "-50", "-r"], "bb", [], "", 0),
    (["-5000l"], "\n\n \nbb", [], "\n\n \nbb", 0),
    (["-b", "-50", "f1"], "", [("f1", "bb")], "bb", 0),
    (["+5000b"], "", [], "", 0),
    (["-c", "-2"], "ccc\n\nqqqqqqqqaqqqqqqqqqqqqqqqqqqqqqqqqqqq \nccc\n\nbbqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq\nbb \nqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqa\ncccbbaaqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqa\nbb\né ccc\n\n\nbbbb\nqqqqqqqqqqqqqqé", [], "é", 0),
    (["-n", "0"], "ccc", [], "", 0),
  ] as [([String], String, [(String, String)], String, Int)]) func matches_system(_ args : [String], _ input : String, _ files : [(String, String)], _ expected : String, _ status : Int) async throws {
    let d = try freshdir("tail_system")
    defer { rm(d) }
    for (name, contents) in files {
      _ = try tmpfile("tail_system/\(name)", contents)
    }
    if status == 0 {
      try await run(withStdin: input, output: expected, args: args, cd: d)
    } else {
      try await run(withStdin: input, status: status, output: expected, args: args, cd: d)
    }
  }

  // Files that are longer than the blocks a file is read back to front in

  @Test("The last lines of a file that is many blocks long", arguments: [1, 3, 100, 1000]) func many_blocks(_ n : Int) async throws {
    let lines = (1...20000).map { "line \($0)\n" }
    let f = try tmpfile("tail_blocks", lines.joined())
    defer { rm(f) }
    try await run(output: lines.suffix(n).joined(), args: "-n", String(n), f)
    try await run(output: lines.suffix(n).reversed().joined(), args: "-r", "-n", String(n), f)
  }

  @Test("The last bytes of a file that is many blocks long", arguments: [1, 100, 8191, 8192, 8193, 50000]) func many_blocks_bytes(_ n : Int) async throws {
    let bytes = (0..<100000).map { UInt8(97 + $0 % 26) }
    let f = try tmpfile("tail_blocks_bytes", bytes)
    defer { rm(f) }
    try await run(output: String(decoding: bytes.suffix(n), as: UTF8.self), args: "-c", String(n), f)
  }

  @Test("A line that is longer than a block") func long_line() async throws {
    let x = String(repeating: "x", count: 20000)
    let f = try tmpfile("tail_long_line", x + "\n" + String(repeating: "y", count: 30) + "\n")
    defer { rm(f) }
    try await run(output: x + "\n" + String(repeating: "y", count: 30) + "\n", args: "-n", "2", f)
    try await run(output: String(repeating: "y", count: 30) + "\n", args: "-n", "1", f)
    try await run(output: String(repeating: "y", count: 30) + "\n" + x + "\n", args: "-r", f)
  }

  @Test("Lines from the start of a file that is many blocks long") func from_start() async throws {
    let lines = (1...20000).map { "line \($0)\n" }
    let f = try tmpfile("tail_from_start", lines.joined())
    defer { rm(f) }
    try await run(output: lines.dropFirst(19990).joined(), args: "-n", "+19991", f)
    try await run(output: lines.joined(), args: "-n", "+1", f)
    try await run(output: "", args: "-n", "+30000", f)
  }

  @Test("A file that cannot be opened is reported and the others are shown") func missing_file() async throws {
    let f = try tmpfile("tail_missing_ok", "one\ntwo\n")
    defer { rm(f) }
    try await run(status: 1, output: "==> \(f.string) <==\ntwo\n", error: /nosuch.*No such file/, args: "-n", "1", f, "/nonexistent/nosuch")
  }

  @Test("An offset that is not a number is rejected", arguments: ["x", "3x", "", "1.5"]) func bad_offset(_ n : String) async throws {
    try await run(status: 1, error: /illegal offset/, args: "-n", n)
  }

  @Test("An offset that is too large is rejected") func huge_offset() async throws {
    try await run(status: 1, error: /illegal offset.*Result too large/, args: "-n", "99999999999999999999")
  }

  @Test("An offset may have a size suffix", arguments: ["1k", "1K", "1m"]) func size_suffix(_ n : String) async throws {
    try await run(withStdin: "a\nb\n", output: "a\nb\n", args: "-n", n)
    try await run(withStdin: "a\nb\n", output: "a\nb\n", args: "-c", n)
  }
}
