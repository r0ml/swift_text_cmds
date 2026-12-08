// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2024
// from a file containing the following notice:

// $FreeBSD$

import ShellTesting

@Suite(.serialized) class commTest : ShellTest {
  let cmd = "comm"
  let suiteBundle = "text_cmds_commTest"
  
  @Test(arguments: [0, 1, 2]) func test0(_ n : Int) async throws {
    let a = try inFile("regress.0\(n)a.in")
        let b = try inFile("regress.0\(n)b.in")
    let c = try fileContents("regress.0\(n).out")
    if n == 2 {
        try await run(output: c, args: a, b)
    } else {
      try await run(output: c, args: "-12", a, b)
    }
  }

  let one = "a\nb\nc\nd\n"
  let two = "b\nd\ne\nf\n"

  @Test("Selecting which columns to suppress", arguments: [
    ("", "a\n\t\tb\nc\n\t\td\n\te\n\tf\n"),
    ("-1", "\tb\n\td\ne\nf\n"),
    ("-2", "a\n\tb\nc\n\td\n"),
    ("-3", "a\nc\n\te\n\tf\n"),
    ("-12", "b\nd\n"),
    ("-13", "e\nf\n"),
    ("-23", "a\nc\n"),
    ("-123", ""),
  ]) func columns(_ flags : String, _ expected : String) async throws {
    let a = try tmpfile("comm_cols_a", one)
    let b = try tmpfile("comm_cols_b", two)
    defer { rm(a, b) }
    let args : [String] = flags.isEmpty ? [] : [flags]
    try await run(output: expected, args: args.map { $0 as Arguable } + [a, b])
  }

  @Test("-i ignores case when comparing") func ignore_case() async throws {
    let a = try tmpfile("comm_i_a", "A\nb\n")
    let b = try tmpfile("comm_i_b", "a\nB\n")
    defer { rm(a, b) }
    try await run(output: "\t\tA\n\t\tb\n", args: "-i", a, b)
  }

  @Test("Without -i case matters") func case_matters() async throws {
    let a = try tmpfile("comm_case_a", "A\nb\n")
    let b = try tmpfile("comm_case_b", "a\nB\n")
    defer { rm(a, b) }
    try await run(output: "A\n\ta\n\tB\nb\n", args: a, b)
  }

  @Test("- reads standard input") func stdin_file() async throws {
    let a = try tmpfile("comm_stdin_a", one)
    defer { rm(a) }
    try await run(withStdin: "b\nz\n", output: "\ta\n\t\tb\n\tc\n\td\nz\n", args: "-", a)
  }

  @Test("An empty first file") func empty_first() async throws {
    let a = try tmpfile("comm_empty_a", "")
    let b = try tmpfile("comm_empty_b", one)
    defer { rm(a, b) }
    try await run(output: "\ta\n\tb\n\tc\n\td\n", args: a, b)
  }

  @Test("An empty second file") func empty_second() async throws {
    let a = try tmpfile("comm_empty2_a", one)
    let b = try tmpfile("comm_empty2_b", "")
    defer { rm(a, b) }
    try await run(output: one, args: a, b)
  }

  @Test("A repeated line in one file is matched once") func duplicates() async throws {
    let a = try tmpfile("comm_dup_a", "a\na\n")
    let b = try tmpfile("comm_dup_b", "a\n")
    defer { rm(a, b) }
    try await run(output: "\t\ta\na\n", args: a, b)
  }

  @Test("A missing file is reported") func missing_file() async throws {
    let a = try tmpfile("comm_missing_a", one)
    defer { rm(a) }
    try await run(status: 1, error: /nosuch/, args: a, "/nonexistent/nosuch")
  }

  @Test("Too few arguments prints the usage message") func usage() async throws {
    let a = try tmpfile("comm_usage_a", one)
    defer { rm(a) }
    try await run(status: 1, error: /usage: comm/, args: a)
  }
}
