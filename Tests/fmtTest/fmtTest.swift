
// Copyright (c) 1868 Charles Babbage
// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2024

import ShellTesting

@Suite(.serialized) class fmtTest  : ShellTest {

  let cmd = "fmt"
  let suiteBundle = "text_cmds_fmtTest"

  @Test func basic() async throws {
    let input = "The merit of all things\nlies\nin their difficulty\n"
    let op = """
                     The merit of all things
                               lies
                       in their difficulty

"""
    try await run(withStdin: input, output: op, args: "-c")
  }

  let long = "The quick brown fox jumps over the lazy dog and keeps running through the forest until night falls.\n"

  @Test("The default width wraps at 75 columns") func default_width() async throws {
    try await run(withStdin: long, output: "The quick brown fox jumps over the lazy dog and keeps running through\nthe forest until night falls.\n", args: [String]())
  }

  @Test("-w and a bare number both set the width", arguments: [["-w", "30"], ["30"]]) func width(_ args : [String]) async throws {
    try await run(withStdin: long, output: "The quick brown fox jumps over\nthe lazy dog and keeps running\nthrough the forest until night\nfalls.\n", args: args)
  }

  @Test("Short lines of a paragraph are joined") func joins_lines() async throws {
    try await run(withStdin: "short\nlines\njoin\n\nnew para\n", output: "short lines join\n\nnew para\n", args: "-w", "20")
  }

  @Test("A blank line separates paragraphs") func paragraphs() async throws {
    try await run(withStdin: "a b c\nd e f\n\ng h\n", output: "a b c d e f\n\ng h\n", args: "-w", "20")
  }

  @Test("A word longer than the width is not split") func long_word() async throws {
    try await run(withStdin: "supercalifragilisticexpialidocious word\n", output: "supercalifragilisticexpialidocious\nword\n", args: "-w", "10")
  }

  @Test("Empty input gives empty output") func empty() async throws {
    try await run(withStdin: "", output: "", args: [String]())
  }

  @Test("Blank lines are kept") func blank_lines() async throws {
    try await run(withStdin: "\n\n\n", output: "\n\n\n", args: [String]())
  }

  @Test("-s stops short lines being joined into the next") func s_flag() async throws {
    try await run(withStdin: "short\nlines\njoin\n", output: "short lines join\n", args: "-s", "-w", "20")
  }

  @Test("A very large width joins everything") func huge_width() async throws {
    try await run(withStdin: "a\nb\n", output: "a b\n", args: "-w", "1000")
  }

  @Test("A zero width is rejected") func zero_width() async throws {
    try await run(withStdin: "a b\n", status: 64, error: /width must be positive/, args: "-w", "0")
  }

  @Test("A missing file is reported") func missing_file() async throws {
    try await run(status: 66, error: /nosuch/, args: "/nonexistent/nosuch")
  }

  /// Each case is: arguments, input, and the output of the system fmt
  @Test("Options and paragraph handling match the system fmt", arguments: [
    (["-d", ".?!", "-w", "30"], "One. Two.  Three. Four five six seven eight nine ten.\n", "One. Two.  Three. Four five\nsix seven eight nine ten.\n"),
    (["-l", "4", "-w", "30"], "\tindented text that goes on and on and on forever and ever\n", "\t\tindented text that\n\t\tgoes on and on and on\n\t\tforever and ever\n"),
    (["-t", "4", "-w", "30"], "\tindented text that goes on and on and on forever\n", "    indented text that goes on\n    and on and on forever\n"),
    (["-p", "-w", "30"], "  first indented para line that is long enough\n  second line of it\n    different indent here too\n", "  first indented para line\n  that is long enough second\n  line of it\n    different indent here too\n"),
    ([], "  indented para long enough to need wrapping around here to a second line\n  and a third line follows it for good measure ok\n", "  indented para long enough to need wrapping around here to a second\n  line and a third line follows it for good measure ok\n"),
    (["-s", "-w", "30"], "a    b     c   d e f g h i j k l m n o p q r s t u v w x y z\n", "a b c d e f g h i j k l m n o\np q r s t u v w x y z\n"),
    (["-m", "-w", "40"], "From: a@b\nSubject: hello there my friend how are you doing today\n\nbody text\n", "From: a@b\nSubject: hello there my friend how are\n  you doing today\n\nbody text\n"),
    (["-n", "-w", "30"], ".TH foo 1\nsome text that follows after the dot line here\n", ".TH foo 1 some text that\nfollows after the dot line\nhere\n"),
    ([], ".TH foo 1\nsome text\n", ".TH foo 1\nsome text\n"),
    (["-w", "20"], "a b c d e f g h i j k l m n o p q r s t u v w x y z\n", "a b c d e f g h i j\nk l m n o p q r s t\nu v w x y z\n"),
    (["-w", "20"], "aaaa bbbb cccc dddd eeee ffff gggg hhhh iiii jjjj\n", "aaaa bbbb cccc dddd\neeee ffff gggg hhhh\niiii jjjj\n"),
    (["-w", "40"], "one\n\n\ntwo three\nfour\n\n", "one\n\n\ntwo three four\n\n"),
    (["10", "20"], "The quick brown fox jumps over the lazy dog and keeps running through the forest until night falls.\n", "The quick\nbrown fox\njumps over\nthe lazy dog\nand keeps\nrunning\nthrough the\nforest until\nnight falls.\n"),
    (["-20"], "The quick brown fox jumps over the lazy dog and keeps running through the forest until night falls.\n", "The quick brown fox\njumps over the lazy\ndog and keeps\nrunning through the\nforest until night\nfalls.\n"),
    (["-c", "-w", "40"], "hello\n  world\n", "                  hello\n                  world\n"),
    (["-w", "25"], "This is a sentence.  Another one follows it right here.  And more!\n", "This is a sentence.\nAnother one follows it\nright here.  And more!\n"),
    (["-w", "30"], "\ttab\tseparated\twords\tin\ta\tline\tthat\tis\tlong\n", "\ttab     separated\n\twords   in      a\n\tline    that    is\n\tlong\n"),
    (["-w", "30"], "trailing spaces here   \nand more   \n", "trailing spaces here and more\n"),
    (["-w", "30"], "  indent kept\n  across lines in this paragraph of text which is long\n", "  indent kept across lines in\n  this paragraph of text which\n  is long\n"),
  ] as [([String], String, String)]) func options_match_system(_ args : [String], _ input : String, _ expected : String) async throws {
    try await run(withStdin: input, output: expected, args: args)
  }
}
