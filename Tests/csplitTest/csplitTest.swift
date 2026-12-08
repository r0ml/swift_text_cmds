// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2024
// from a file containing the following notice:

/*
  Copyright (c) 2017 Conrad Meyer <cem@FreeBSD.org>
  All rights reserved.

  Redistribution and use in source and binary forms, with or without
  modification, are permitted provided that the following conditions
  are met:
  1. Redistributions of source code must retain the above copyright
    notice, this list of conditions and the following disclaimer.
  2. Redistributions in binary form must reproduce the above copyright
    notice, this list of conditions and the following disclaimer in the
    documentation and/or other materials provided with the distribution.

  THIS SOFTWARE IS PROVIDED BY THE AUTHOR AND CONTRIBUTORS ``AS IS'' AND
  ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
  IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
  ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR OR CONTRIBUTORS BE LIABLE
  FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
  DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
  OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
  HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
  LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
  OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
  SUCH DAMAGE.
 */

import ShellTesting

@Suite(.serialized) class csplitTest : ShellTest {
  let cmd = "csplit"
  let suiteBundle = "text_cmds_csplitTest"
  
  @Test("Test an edge case where input has fewer lines than count") func lines_lt_count() async throws {
    let xf = try [
      tmpfile("expectfile00", """
one
two

"""),
      tmpfile("expectfile01", """
xxx 1
three
four

""")
      ,
      tmpfile("expectfile02", """
xxx 2
five
six

""")
    ]

    let inp = "one\ntwo\nxxx 1\nthree\nfour\nxxx 2\nfive\nsix\n"
    let cd = try self.tmpdir()
    defer { self.rm(xf) }
    try await run(withStdin: inp, status: 1, args: "-k", "-", "/xxx/", "{10}", cd: cd) { po in
      let ffx = try [0,1,2].map { try self.tmpfile("xx0\($0)") }
      defer { self.rm(ffx) }
      for i in [0,1,2] {
        let aa = try xf[i].readAsString()
        let bb = try ffx[i].readAsString()
        #expect(aa == bb)
      }
    }
  }
  
  @Test("Basic regular expression split") func bre() async throws {
    let cd = try self.tmpdir("ts")
    let a = try tmpfile("ts/sample.txt", "apple\nbanana\ncherry\ndate\n")
    defer { rm(a) }
    defer { rm(cd) }
    try await run(args: a, "/cherry/", cd: cd) { po in
      let aa = try self.tmpfile("ts/xx00").readAsString()
      let bb = try self.tmpfile("ts/xx01").readAsString()
      #expect(aa == "apple\nbanana\n")
      #expect(bb == "cherry\ndate\n")
    }
  }

  let sample = "one\ntwo\nthree\nfour\nfive\nsix\n"

  /// Runs csplit in a fresh directory holding the sample input, and removes the directory afterward.
  func inDirectory(_ name : String, _ args : [Arguable], status : Int = 0, error : Matchable? = nil,
                   output : Matchable? = nil,
                   _ check : @escaping (FilePath) throws -> Void) async throws {
    let cd = try self.tmpdir(name)
    defer { rm(cd) }
    _ = try tmpfile("\(name)/sample.txt", sample)
    try await run(status: status, output: output, error: error, args: args, cd: cd) { _ in
      try check(cd)
    }
  }

  @Test("Splitting at a line number") func line_number() async throws {
    try await inDirectory("cs_line", ["sample.txt", "3"], output: "8\n20\n") { cd in
      let got1 = try cd.appending("xx00").readAsString()
      #expect(got1 == "one\ntwo\n")
      let got2 = try cd.appending("xx01").readAsString()
      #expect(got2 == "three\nfour\nfive\nsix\n")
    }
  }

  @Test("-f chooses the prefix and -n the number of digits") func prefix_and_digits() async throws {
    try await inDirectory("cs_prefix", ["-f", "part-", "-n", "3", "sample.txt", "2", "4"], output: "4\n10\n14\n") { cd in
      let got3 = try cd.appending("part-000").readAsString()
      #expect(got3 == "one\n")
      let got4 = try cd.appending("part-001").readAsString()
      #expect(got4 == "two\nthree\n")
      let got5 = try cd.appending("part-002").readAsString()
      #expect(got5 == "four\nfive\nsix\n")
      #expect(!cd.appending("xx00").exists)
    }
  }

  @Test("-n 1 uses a single digit in the file names") func one_digit() async throws {
    try await inDirectory("cs_digit", ["-n", "1", "sample.txt", "2", "3", "4", "5", "6"], output: Optional<String>.none) { cd in
      for i in 0...5 { #expect(cd.appending("xx\(i)").exists) }
      #expect(!cd.appending("xx00").exists)
    }
  }

  @Test("-s suppresses the byte counts") func silent() async throws {
    try await inDirectory("cs_silent", ["-s", "sample.txt", "3"], output: "") { cd in
      #expect(cd.appending("xx01").exists)
    }
  }

  @Test("/regexp/ splits before the matching line") func regexp() async throws {
    try await inDirectory("cs_re", ["sample.txt", "/four/"], output: "14\n14\n") { cd in
      let got6 = try cd.appending("xx00").readAsString()
      #expect(got6 == "one\ntwo\nthree\n")
      let got7 = try cd.appending("xx01").readAsString()
      #expect(got7 == "four\nfive\nsix\n")
    }
  }

  @Test("%regexp% skips to the matching line without writing the lines before it") func skip_regexp() async throws {
    try await inDirectory("cs_skip", ["sample.txt", "/three/", "%five%"], output: "8\n9\n") { cd in
      let got8 = try cd.appending("xx00").readAsString()
      #expect(got8 == "one\ntwo\n")
      let got9 = try cd.appending("xx01").readAsString()
      #expect(got9 == "five\nsix\n")
      #expect(!cd.appending("xx02").exists)
    }
  }

  @Test("A repeat count splits at each further match") func repeat_count() async throws {
    try await inDirectory("cs_repeat", ["sample.txt", "/e/", "{1}"], output: "8\n11\n9\n") { cd in
      let got0 = try cd.appending("xx00").readAsString()
      #expect(got0 == "one\ntwo\n")
      let got1 = try cd.appending("xx01").readAsString()
      #expect(got1 == "three\nfour\n")
      let got2 = try cd.appending("xx02").readAsString()
      #expect(got2 == "five\nsix\n")
    }
  }

  @Test("A repeat count larger than the matches is an error and removes the files") func repeat_too_many() async throws {
    try await inDirectory("cs_repeat2", ["sample.txt", "/e/", "{2}"], status: 1, error: /no match/) { cd in
      #expect(!cd.appending("xx00").exists)
    }
  }

  @Test("A line number beyond the end removes the files it made") func out_of_range_cleans_up() async throws {
    try await inDirectory("cs_range", ["sample.txt", "3", "9"], status: 1, error: /out of range/) { cd in
      #expect(!cd.appending("xx00").exists)
      #expect(!cd.appending("xx01").exists)
    }
  }

  @Test("-k keeps the files when there is an error") func keep_on_error() async throws {
    try await inDirectory("cs_keep", ["-k", "sample.txt", "3", "9"], status: 1, error: /out of range/) { cd in
      let got10 = try cd.appending("xx00").readAsString()
      #expect(got10 == "one\ntwo\n")
      #expect(cd.appending("xx01").exists)
    }
  }

  @Test("A pattern that does not match removes the files it made") func no_match_cleans_up() async throws {
    try await inDirectory("cs_nomatch", ["sample.txt", "2", "/nomatch/"], status: 1, error: /no match/) { cd in
      #expect(!cd.appending("xx00").exists)
    }
  }

  @Test("Without arguments csplit prints the usage message") func usage() async throws {
    try await run(status: 1, error: /usage:/, args: [String]())
  }

  @Test("A missing input file is reported") func missing_input() async throws {
    try await run(status: 1, error: /nosuch/, args: "/nonexistent/nosuch", "2")
  }
}
