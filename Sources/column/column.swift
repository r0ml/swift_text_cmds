
// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2025
// from a file with the following notice:

/*
 SPDX-License-Identifier: BSD-3-Clause
 
 Copyright (c) 1989, 1993, 1994
 The Regents of the University of California.  All rights reserved.
 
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
 Differences from the system column:
 - Input is read as UTF-8 characters, and widths are counted in characters (by the width of the character), where the system
   column, in the C locale, counts the bytes of a multibyte character; input that is not valid UTF-8 has the bad bytes replaced
   by U+FFFD (the system column passes them through).
 - With -t, a row that has no fields (all separators) makes the system column write "(null)": that bug is not copied (the test
   empty_row_in_table is a known issue).
 */

import CMigration

@main final class column : ShellCommand {
  
  var usage : String = "usage: column [-tx] [-c columns] [-s sep] [file ...]"
  let TAB = 8
  
  struct CommandOptions {
    
    var termwidth = 80
    var separator : String = "\t "
    var tflag = false
    var xflag = false
    var args : [String] = CommandLine.arguments
  }

  var options : CommandOptions!

  func parseOptions() throws(CmdErr) -> CommandOptions {
    var options = CommandOptions()
    let supportedFlags = "c:s:tx"
    let go = BSDGetopt(supportedFlags)

    while let (k, v) = try go.getopt() {
      switch k {
        case "c":
          // (as atoi reads it: what is not a number is 0)
          var t = Substring(v)
          while let c = t.first, c == " " || c == "\t" || c == "\n" { t = t.dropFirst() }
          var sign = 1
          if let c = t.first, c == "-" || c == "+" { sign = c == "-" ? -1 : 1; t = t.dropFirst() }
          options.termwidth = sign * (Int(t.prefix(while: { $0 >= "0" && $0 <= "9" })) ?? 0)
        case "s":
          options.separator = v
        case "t":
          options.tflag = true
        case "x":
          options.xflag = true
        case "?":
          fallthrough
        default: throw CmdErr(1)
      }
    }
    options.args = go.remaining
    return options
  }
  
  func runCommand() throws(CmdErr) {
    var data = String()
    var eval = 0

    /// Takes the lines of what was read: a last line that has no newline is too long, as far as the system column is
    /// concerned (it reads lines into a buffer that must hold the newline): it is reported and left out
    func ingest(_ d : [UInt8]) {
      var s = String(decoding: d, as: UTF8.self)
      if let last = s.unicodeScalars.last, last != "\n" {
        warnx("line too long")
        eval = 1
        if let nl = s.unicodeScalars.lastIndex(of: "\n") {
          s = String(s.unicodeScalars[...nl])
        } else {
          s = ""
        }
      }
      data.append(s)
    }
    
    if options.args.count == 0 {
      do {
        let d = try FileDescriptor.standardInput.readToEnd()
        ingest(d)
      } catch {
        warnx("stdin: \(error)")
        eval = 1
      }
    } else {
      for a in options.args {
        do {
          let fp = try FileDescriptor(forReading: a)
          let d = try fp.readToEnd()
          ingest(d)
          try fp.close()
        } catch {
          warnx("\(a): \(error)")
          eval = 1
        }
      }
    }
    // Lines that are blank (or only whitespace) are skipped; the others are kept as they are.  (The lines end at a
    // newline: a carriage return before it is part of the line.)
    let list = data.unicodeScalars.split(whereSeparator: { $0 == "\n" }).map { Substring($0) }
      .filter { l in !l.allSatisfy { $0.isWhitespace } }
    if list.count == 0 {
      throw CmdErr(eval, "")
    }
    
    if options.tflag {
      try maketbl(list: list, separator: options.separator)
    } else {
      let maxlength = roundup(1 + list.reduce( 0, { max($0, $1.wcwidth()) }), TAB )
      if maxlength >= options.termwidth {
        for lp in list {
          print(lp)
        }
      } else {
//        if options.xflag {
//       c_columnate(list: list, termwidth: options.termwidth)
//      } else {
        columnate(list: list, termwidth: options.termwidth, options.xflag)
      }
    }
    if eval != 0 { throw CmdErr(eval, "") }
  }
  
 
  /// `n` rounded up to the next multiple of `m`
  func roundup( _ n : Int, _ m : Int) -> Int {
    return (n + m - 1) / m * m
  }
  
/*  func c_columnate(list: [Substring], termwidth: Int) {
    let maxlength = roundup(1 + list.reduce( 0, { max($0, $1.wcwidth()) }), TAB )
    let numcols = termwidth / maxlength
    let numrows = (list.count + numcols - 1) / numcols

    for row in 0..<numrows {
      let rr = (row*numcols)..<min((row+1)*numcols, list.count)
      for base in rr.dropLast() {
        // Print the item
        print(list[base], terminator: "")
        // Update character count for alignment
        let chcnt = list[base].wcwidth()
        let tc = (maxlength - chcnt + TAB - 1 ) / TAB
        
        print( String(repeating: "\t", count: tc), terminator: "")
      }
      print(list[rr.last!])
     }
  }
  */
  
  func columnate(list: [Substring], termwidth: Int, _ xflag: Bool) {
    let maxlength = roundup(1 + list.reduce( 0, { max($0, $1.wcwidth()) }), TAB )
    let numcols = termwidth / maxlength
    if numcols < 2 {
      for i in list {
        print(i)
      }
      return
    }
    let numrows = (list.count + numcols - 1) / numcols
    
    for row in 0..<numrows {
      let rr = xflag ? Array((row*numcols)..<min((row+1)*numcols, list.count)) :
                Array(stride(from: row, to: list.count, by: numrows))
      for base in rr.dropLast() {
        // Print the item in the current row and column
        print(list[base], terminator: "")
        
        // Update character count for alignment
        let chcnt = list[base].wcwidth()
        let tc = (maxlength - chcnt + TAB - 1 ) / TAB

        print( String(repeating: "\t", count: tc), terminator: "")
      }
      // last column
      print(list[rr.last!])
    }
  }
  
  
  func maketbl(list: [Substring], separator: String) throws(CmdErr) {
    
    let tbl = list.map { lin in lin.split(omittingEmptySubsequences: true, whereSeparator: { separator.contains($0) } ) }
    let lens = tbl.reduce(into: [Int]() ) { lens, row in
      let m = row.map { $0.wcwidth() }
      while lens.count < m .count { lens.append(0) }
      (0..<m.count).forEach { lens[$0] = max(lens[$0], m[$0]) }
    }
    // Print the table
    for t in tbl {
      for x in 0..<max(0, t.count - 1) {
        let c = t[x]
        let paddedValue = c + String(repeating: " ", count: lens[x] - c.wcwidth() + 2)
        print(paddedValue, terminator: "")
      }
      print(t.last ?? "")
    }
    
  }

}
