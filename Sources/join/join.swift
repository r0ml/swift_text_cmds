
// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2024
// from a file with the following notice:

/*-
 * SPDX-License-Identifier: BSD-3-Clause
 
  Copyright (c) 1991, 1993, 1994
   The Regents of the University of California.  All rights reserved.
 
  This code is derived from software contributed to Berkeley by
  Steve Hayman of the Computer Science Department, Indiana University,
  Michiro Hikida and David Goodenough.
 
  Redistribution and use in source and binary forms, with or without
  modification, are permitted provided that the following conditions
  are met:
  1. Redistributions of source code must retain the above copyright
     notice, this list of conditions and the following disclaimer.
  2. Redistributions in binary form must reproduce the above copyright
     notice, this list of conditions and the following disclaimer in the
     documentation and/or other materials provided with the distribution.
  3. Neither the name of the University nor the names of its contributors
     may be used to endorse or promote products derived from this software
     without specific prior written permission.
 
  THIS SOFTWARE IS PROVIDED BY THE REGENTS AND CONTRIBUTORS ``AS IS'' AND
  ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
  IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
  ARE DISCLAIMED.  IN NO EVENT SHALL THE REGENTS OR CONTRIBUTORS BE LIABLE
  FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
  DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
  OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
  HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
  LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
  OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
  SUCH DAMAGE.
 */

/*
 Differences from the system join:
 - Input is read as UTF-8 text: a byte that is not valid UTF-8 is replaced by U+FFFD, where the system join passes the
   bytes through (in the C locale).
 - Keys are compared with the collation of the locale (as the system join does); the tests cover the C and en_US.UTF-8 locales.
 */

import CMigration

@main final class join : ShellCommand {

  var usage : String = """
usage: join [-a fileno | -v fileno ] [-e string] [-1 field] [-2 field]
            [-o list] [-t char] file1 file2
"""

  struct CommandOptions {
    var aflag = false
    var vflag = false
    var empty : String? =  nil
    var joinout = true
    /// The field separator given with -t; without it, fields are separated by runs of blanks
    var tabchar : Character? = nil
    var olist : [(fileno: Int, fieldno: Int)]? = nil
    var F1 = INPUT(number: 1)
    var F2 = INPUT(number: 2)
    var args : [String] = CommandLine.arguments
  }

  var options : CommandOptions!

  /// The fields of one input line
  typealias Fields = [Substring]

  /// The state of one input file.  Lines are read until one is found whose join field differs, so that
  /// `set` holds all the consecutive lines having the same join field.
  struct INPUT {
    var number : Int
    var joinf : Int = 0                 // join field (-1, -2, -j)
    var unpair = false                  // output unpairable lines (-a, -v)
    var set : [Fields] = []             // set of lines with the same join field
    var pushback : Fields? = nil        // the first line of the next set
  }

  /// Rewrites the historical form of `-a` (without an argument) so that getopt can handle it.
  /// (The system join does not accept the other historical forms, `-j1 n` and `-o arg arg`.)
  func obsolete(_ args : [String]) throws(CmdErr) -> [String] {
    var argv = args
    var i = 0
    while i < argv.count {
      let ap = argv[i]
      /* Return if "--". */
      if ap.hasPrefix("--") { break }
      /* skip if not an option */
      guard ap.hasPrefix("-"), ap.count >= 2 else { i += 1; continue }
      let chars = Array(ap)
      switch chars[1] {
        case "a":
          /*
           * The original join allowed "-a", which meant the same as -a1 plus -a2.  POSIX only
           * specifies "-a 1" and "-a 2", so use another option flag for the historical form.
           */
          if chars.count == 2 && (i + 1 >= argv.count || (argv[i+1] != "1" && argv[i+1] != "2")) {
            argv[i] = "-\u{1}"
            warnx("-a option used without an argument; reverting to historical behavior")
          }
        default:
          break
      }
      i += 1
    }
    return argv
  }

  func parseOptions() throws(CmdErr) -> CommandOptions {
    var options = CommandOptions()
    let supportedFlags = "\01a:e:j:1:2:o:t:v:"
    let go = BSDGetopt(supportedFlags, args: ArraySlice(try obsolete(Array(CommandLine.arguments.dropFirst()))))

    while let (k, v) = try go.getopt() {
      switch k {
        case "\u{1}":    // See comment in obsolete().
          options.aflag = true
          options.F1.unpair = true
          options.F2.unpair = true
        case "1":
          if let vv = Int(v) {
            if vv < 1 {
              throw CmdErr(1, "-1 option field number less than 1")
            } else {
              options.F1.joinf = vv-1
            }
          } else {
            throw CmdErr(1, "illegal field number -- \(v)")
          }

        case "2":
          if let vv = Int(v) {
            if vv < 1 {
              throw CmdErr(1, "-2 option field number less than 1")
            } else {
              options.F2.joinf = vv-1
            }
          } else {
            throw CmdErr(1, "illegal field number -- \(v)")
          }
        case "a":
          options.aflag = true
          switch(v) {
            case "1":
              options.F1.unpair = true
            case "2":
              options.F2.unpair = true
            default:
              throw CmdErr(1, "-a option file number not 1 or 2")
          }
        case "e":
          options.empty = v

        case "j":
          if let vv = Int(v) {
            if vv < 1 {
              throw CmdErr(1, "-j option field number less than 1")
            } else {
              options.F1.joinf = vv-1
              options.F2.joinf = vv-1
            }
          } else {
            throw CmdErr(1, "illegal field number -- \(v)")
          }
        case "o":
          options.olist = (options.olist ?? []) + (try fieldarg(v))
        case "t":
          if v.isEmpty {
            // (as in the system join: an empty tab character is a NUL, which no text has, so every line is one field)
            options.tabchar = "\0"
          } else if v.count == 1 {
            options.tabchar = v.first!
          } else {
            throw CmdErr(1, "illegal tab character specification")
          }
        case "v":
          options.vflag = true
          options.joinout = false
          switch v {
            case "1":
              options.F1.unpair = true
            case "2":
              options.F2.unpair = true
            default:
              throw CmdErr(1, "-v option file number not 1 or 2")
          }
        case "?": fallthrough
        default: throw CmdErr(1)
      }
    }

    if options.aflag && options.vflag {
      throw CmdErr(1, "the -a and -v options are mutually exclusive");
    }

    options.args = go.remaining
    if options.args.count != 2 {
      throw CmdErr(1, usage)
    }
    return options
  }

  /// Splits a line into its fields: at each separator character given with -t, or else at runs of blanks.
  func splitFields(_ line : String) -> Fields {
    if let tab = options.tabchar {
      return line.split(separator: tab, omittingEmptySubsequences: false)
    }
    return line.split(whereSeparator: { $0 == " " || $0 == "\t" })
  }

  func runCommand() async throws(CmdErr) {
    func open(_ name : String) throws(CmdErr) -> FileDescriptor {
      if name == "-" { return FileDescriptor.standardInput }
      do {
        return try FileDescriptor(forReading: name)
      } catch {
        throw CmdErr(1, "\(name): \(error)")
      }
    }
    if options.args[0] == "-" && options.args[1] == "-" {
      throw CmdErr(1, "only one input file may be stdin")
    }
    let f1 = try open(options.args[0])
    let f2 = try open(options.args[1])

    var in1 = options.F1
    var in2 = options.F2
    var f1i = f1.bytes.lines.makeAsyncIterator()
    var f2i = f2.bytes.lines.makeAsyncIterator()

    // Read the first set from each file
    try await slurp(&in1, &f1i)
    try await slurp(&in2, &f2i)

    // This version assumes that both files are sorted on the join field and does a merge
    while !in1.set.isEmpty && !in2.set.isEmpty {
      let cval = cmp(in1.set[0], in1.joinf, in2.set[0], in2.joinf)
      if cval == 0 {
        /* Oh joy, oh rapture, oh beauty divine! */
        if options.joinout {
          joinlines(in1, in2)
        }
        try await slurp(&in1, &f1i)
        try await slurp(&in2, &f2i)
      } else if cval < 0 {
        /* File 1 takes the lead; discard or output the unpaired set */
        if in1.unpair {
          joinlines(in1, nil)
        }
        try await slurp(&in1, &f1i)
      } else {
        if in2.unpair {
          joinlines(in2, nil)
        }
        try await slurp(&in2, &f2i)
      }
    }

    /*
     * One file is exhausted; if the other has unpairable lines to print, print the rest of it
     */
    if in1.unpair {
      while !in1.set.isEmpty {
        joinlines(in1, nil)
        try await slurp(&in1, &f1i)
      }
    }
    if in2.unpair {
      while !in2.set.isEmpty {
        joinlines(in2, nil)
        try await slurp(&in2, &f2i)
      }
    }
  }

  /// Reads all of the consecutive lines from an input file that have the same join field.
  /// When the file is exhausted, `set` is left empty.
  func slurp(_ F : inout INPUT, _ lines : inout AsyncLineReader.AsyncIterator) async throws(CmdErr) {
    F.set = []
    var first : Fields
    if let p = F.pushback {
      first = p
      F.pushback = nil
    } else if let l = try await readFields(&lines) {
      first = l
    } else {
      return
    }
    F.set.append(first)
    while let next = try await readFields(&lines) {
      if cmp(first, F.joinf, next, F.joinf) == 0 {
        F.set.append(next)
      } else {
        F.pushback = next
        return
      }
    }
  }

  func readFields(_ lines : inout AsyncLineReader.AsyncIterator) async throws(CmdErr) -> Fields? {
    do {
      if let line = try await lines.next() {
        return splitFields(line)
      }
      return nil
    } catch {
      throw CmdErr(1, "reading input file: \(error)")
    }
  }

  /// Compares the join fields of two lines.  A line without the field sorts after one that has it.
  func cmp(_ lp1 : Fields, _ fieldno1 : Int, _ lp2 : Fields, _ fieldno2 : Int) -> Int {
    if lp1.count <= fieldno1 {
      return lp2.count <= fieldno2 ? 0 : 1
    }
    if lp2.count <= fieldno2 {
      return -1
    }
    // (in the order of the locale, as the system join does)
    let order = collate(Array(lp1[fieldno1].utf8), Array(lp2[fieldno2].utf8))
    return order < 0 ? -1 : order > 0 ? 1 : 0
  }

  /// The separator written between output fields
  var separator : String { options.tabchar.map { String($0) } ?? " " }

  /// Output the results of a join comparison.  The output may be from either file 1 or file 2 (in which
  /// case the first argument is the file from which to output) or from both.
  func joinlines(_ F1 : INPUT, _ F2 : INPUT?) {
    if let F2 {
      for l1 in F1.set {
        for l2 in F2.set {
          outtwolines(F1, l1, F2, l2)
        }
      }
    } else {
      for l in F1.set {
        outoneline(F1, l)
      }
    }
  }

  /// Output a single line from one of the files, according to the join rules.  This happens when we are
  /// writing unmatched single lines.  Output empty fields in the right places.
  func outoneline(_ F : INPUT, _ line : Fields) {
    var out = OutputLine()
    if let olist = options.olist {
      for ol in olist {
        if ol.fileno == F.number {
          outfield(&out, line, ol.fieldno-1, false)
        } else if ol.fileno == 0 {
          outfield(&out, line, F.joinf, false)
        } else {
          outfield(&out, line, 0, true)
        }
      }
    } else {
      /* Output the join field, then the remaining fields. */
      outfield(&out, line, F.joinf, false)
      for i in 0..<line.count where F.joinf != i {
        outfield(&out, line, i, false)
      }
    }
    out.finish()
  }

  /// Output a pair of lines according to the join list (if any).
  func outtwolines(_ F1 : INPUT, _ line1 : Fields, _ F2 : INPUT, _ line2 : Fields) {
    var out = OutputLine()
    if let olist = options.olist {
      for ol in olist {
        if ol.fileno == 0 {
          if line1.count > F1.joinf {
            outfield(&out, line1, F1.joinf, false)
          } else {
            outfield(&out, line2, F2.joinf, false)
          }
        } else if ol.fileno == 1 {
          outfield(&out, line1, ol.fieldno-1, false)
        } else {
          outfield(&out, line2, ol.fieldno-1, false)
        }
      }
    } else {
      /* Output the join field, then the remaining fields from F1 and F2. */
      outfield(&out, line1, F1.joinf, false)
      for i in 0..<line1.count where F1.joinf != i {
        outfield(&out, line1, i, false)
      }
      for i in 0..<line2.count where F2.joinf != i {
        outfield(&out, line2, i, false)
      }
    }
    out.finish()
  }

  /// One line of output being put together
  struct OutputLine {
    var text = ""
    var needsep = false

    mutating func finish() {
      try? FileDescriptor.standardOutput.writeAll(Array((text + "\n").utf8))
    }
  }

  func outfield(_ out : inout OutputLine, _ line : Fields, _ fieldno : Int, _ out_empty : Bool) {
    if out.needsep { out.text += separator }
    out.needsep = true
    if line.count <= fieldno || out_empty {
      if let empty = options.empty {
        out.text += empty
      }
    } else if line[fieldno].isEmpty {
      if let empty = options.empty {
        out.text += empty
      }
    } else {
      out.text += line[fieldno]
    }
  }

  /// Convert an output list argument "2.1, 1.3, 2.4" into an array of output fields.
  func fieldarg(_ option : String) throws(CmdErr) -> [(fileno: Int, fieldno: Int)] {
    var fieldno : Int
    var filenum : Int
    var olist : [(fileno: Int, fieldno: Int)] = []

    let fs = option.split(omittingEmptySubsequences: true, whereSeparator: { d in ", \t".contains(d) } )
    for token in fs {
      if token.first == "0" {
        filenum = 0
        fieldno = 0
      }
      else if token.hasPrefix("1.") || token.hasPrefix("2.") {
        filenum = token.first == "1" ? 1 : 2
        if let fn = Int(token.dropFirst(2)) {
          fieldno = fn
        } else {
          throw CmdErr(1, "malformed -o option field: \(token.dropFirst(2))")
        }
        if fieldno == 0 {
          throw CmdErr(1, "field numbers are 1 based")
        }
      } else {
        throw CmdErr(1, "malformed -o option field: \(token)")
      }
      olist.append((fileno: filenum, fieldno: fieldno))
    }

    return olist
  }
}
