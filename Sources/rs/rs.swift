
// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2024
// from a file with the following notice:

/*-
 * SPDX-License-Identifier: BSD-3-Clause

 Copyright (c) 1993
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
 Differences from the system rs:
 - rs works on characters (Swift Characters): the widths of entries, the padding, -H lengths and the separators
   (-c, -s, -C, -S; a multibyte character may be one) are counted in characters, where the system rs counts bytes.
   Lines are split at the newline byte; the limit on the length of a line (2048) is counted in characters.  Input that
   is not valid UTF-8 has the bad bytes replaced by U+FFFD.
 - A separator given with an option is its first character only; the system rs takes its first byte.
 - -k2j and the like: the option argument is the digits that follow, and what comes after them is ignored (the system
   rs goes on to read it as more options).
 - With -c and an empty column, and with ragged input and -T, the system rs works from uninitialised memory or from the
   difference between two unrelated pointers: its output is undefined, so is not matched (the test for it, empty_columns,
   is a known issue).
 */

import CMigration

let LINE_MAX: Int = 2048

@main final class rs : ShellCommand {

  var usage : String = "usage: rs [-[csCS][x][kKgGw][N]tTeEnyjhHmz] [rows [cols]]"

  struct RSFlag : OptionSet {
    let rawValue : Int

    static let TRANSPOSE = RSFlag(rawValue: 0o000001)
    static let MTRANSPOSE = RSFlag(rawValue: 0o000002)
    static let ONEPERLINE = RSFlag(rawValue: 0o000004)
    static let ONEISEPONLY = RSFlag(rawValue: 0o000010)
    static let ONEOSEPONLY = RSFlag(rawValue: 0o000020)
    static let NOTRIMENDCOL = RSFlag(rawValue: 0o000040)
    static let SQUEEZE = RSFlag(rawValue: 0o000100)
    static let SHAPEONLY = RSFlag(rawValue: 0o000200)
    static let DETAILSHAPE = RSFlag(rawValue: 0o000400)
    static let RIGHTADJUST = RSFlag(rawValue: 0o001000)
    static let NULLPAD = RSFlag(rawValue: 0o002000)
    static let RECYCLE = RSFlag(rawValue: 0o004000)
    static let SKIPPRINT = RSFlag(rawValue: 0o010000)
    static let ICOLBOUNDS = RSFlag(rawValue: 0o020000)
    static let OCOLBOUNDS = RSFlag(rawValue: 0o040000)
    static let ONEPERCHAR = RSFlag(rawValue: 0o0100000)
    static let NOARGS = RSFlag(rawValue: 0o0200000)
  }

  struct CommandOptions {
    var flags : RSFlag = []
    var cord : [Int] = []        // column order (-o)
    var icbd : [Int] = []        // input column bounds (-b)
    var ocbd : [Int] = []        // output column bounds (-B)
    var orows = 0
    var ocols = 0
    var skip = 0
    var propgutter = 0
    var isep : Character = " "
    var osep : Character = " "
    var owidth = 80
    var gutter = 2
    var args : [String] = CommandLine.arguments
  }

  var options : CommandOptions!

  // What is read from the input
  var elem : [[Character]] = []     // the entries
  var irows = 0
  var icols = 0
  var maxlen = 0
  var colwidths : [Int] = []

  // The input, read a line at a time
  var input : [UInt8] = []
  var inputPosition = 0
  var curline : [Character] = []
  var curlen = 0
  var putlength = false

  // MARK: - Arguments

  /// The number at the start of an option's argument; 0 if there is none.  (The C code reads the digits
  /// that follow the option letter in the same word.)
  func number(_ v : String) -> Int {
    var digits = Substring(v)
    var negative = false
    if let first = digits.first, first == "-" || first == "+" {
      negative = first == "-"
      digits = digits.dropFirst()
    }
    let value = Int(digits.prefix(while: { $0.isASCII && $0.isNumber })) ?? 0
    return negative ? -value : value
  }

  /// A comma-separated list of numbers (the argument of -o, -b and -B).
  func list(_ v : String) throws(CmdErr) -> [Int] {
    if v.isEmpty { return [] }
    var result = [Int]()
    for item in v.split(separator: ",", omittingEmptySubsequences: false) {
      guard let n = Int(item), n >= 0 else {
        throw CmdErr(1, "option requires a list of unsigned numbers separated by commas")
      }
      result.append(n)
    }
    return result
  }

  func parseOptions() throws(CmdErr) -> CommandOptions {
    var options = CommandOptions()
    // The arguments of c, s, C, S, w, k, K, g, G, o, b and B are optional, and must follow the letter
    // directly, as in -c, or -w20.
    let supportedFlags = "Ttc::s::C::S::w::K::k::mg::G::eEjnyHhzo::b::B::"
    let go = BSDGetopt(supportedFlags)

    if CommandLine.arguments.count == 1 {
      options.flags.insert([.NOARGS, .TRANSPOSE])
    }

    // the first character of an option's argument, or a tab if there is none
    func separator(_ v : String) -> Character {
      v.first ?? "\t"
    }

    while let (k, v) = try go.getopt() {
      switch k {
        case "T":
          options.flags.insert(.MTRANSPOSE)
          options.flags.insert(.TRANSPOSE)
        case "t":
          options.flags.insert(.TRANSPOSE)
        case "c":
          // input column separator: only one between columns
          options.flags.insert(.ONEISEPONLY)
          options.isep = separator(v)
        case "s":
          options.isep = separator(v)
        case "C":
          options.flags.insert(.ONEOSEPONLY)
          options.osep = separator(v)
        case "S":
          options.osep = separator(v)
        case "w":
          options.owidth = number(v)
          if options.owidth <= 0 {
            throw CmdErr(1, "width must be a positive integer")
          }
        case "K":
          options.flags.insert(.SKIPPRINT)
          options.skip = number(v)
          if options.skip == 0 { options.skip = 1 }
        case "k":
          options.skip = number(v)
          if options.skip == 0 { options.skip = 1 }
        case "m":
          options.flags.insert(.NOTRIMENDCOL)
        case "g":
          options.gutter = number(v)
        case "G":
          options.propgutter = number(v)
        case "e":
          options.flags.insert(.ONEPERLINE)
        case "E":
          options.flags.insert(.ONEPERCHAR)
        case "j":
          options.flags.insert(.RIGHTADJUST)
        case "n":
          options.flags.insert(.NULLPAD)
        case "y":
          options.flags.insert(.RECYCLE)
        case "H":
          options.flags.insert(.DETAILSHAPE)
          options.flags.insert(.SHAPEONLY)
        case "h":
          options.flags.insert(.SHAPEONLY)
        case "z":
          options.flags.insert(.SQUEEZE)
        case "o":
          options.cord = try list(v)
        case "b":
          options.flags.insert(.ICOLBOUNDS)
          options.icbd = try list(v)
        case "B":
          options.flags.insert(.OCOLBOUNDS)
          options.ocbd = try list(v)
        default:
          throw CmdErr(1, usage)
      }
    }

    // the number of rows and columns
    let rest = go.remaining
    switch rest.count {
      case 0:
        break
      case 1, 2:
        if rest.count == 2 {
          options.ocols = max(0, number(rest[1]))
        }
        options.orows = max(0, number(rest[0]))
      default:
        throw CmdErr(1, "too many arguments.  Usage: rs [ -[csCS][x][kKgGw][N]tTeEnyjhHmz][ rows [ cols]]")
    }
    return options
  }

  // MARK: - Running

  func runCommand() async throws(CmdErr) {
    do {
      input = try FileDescriptor.standardInput.readToEnd()
    } catch {
      throw CmdErr(1, "reading input: \(error)")
    }

    getfile()
    if options.flags.contains(.SHAPEONLY) {
      output("\(irows) \(icols)\n")
      flush()
      return
    }
    // with no entries there is nothing to print
    if elem.isEmpty {
      flush()
      return
    }
    prepfile()
    putfile()
  }

  var outbuf : [UInt8] = []
  func output(_ text : String) {
    outbuf.append(contentsOf: text.utf8)
    if outbuf.count > 65536 { flush() }
  }
  func flush() {
    try? FileDescriptor.standardOutput.writeAll(outbuf)
    outbuf.removeAll(keepingCapacity: true)
  }

  /// Gets a line; maintains curline and curlen.  Returns false at the end of the input (the last line,
  /// if it has no newline, is read but counts as the end).
  func getline() -> Bool {
    if irows == 0 {
      putlength = options.flags.contains(.DETAILSHAPE)
    } else if options.skip <= 0 {
      if putlength {   // print the length of the line just finished
        output(" \(curlen) line \(irows)\n")
      }
    }

    var end = inputPosition
    var more = false
    while end < input.count {
      if input[end] == UInt8(ascii: "\n") { more = true; break }
      end += 1
    }
    curline = Array(String(decoding: input[inputPosition..<end], as: UTF8.self))
    curlen = curline.count
    // a line has at most LINE_MAX - 1 characters (one more is allowed when it ends the input without a newline)
    if curlen >= LINE_MAX && (more || curlen > LINE_MAX) {
      flush()
      errx(1, "maximum line length (\(LINE_MAX)) exceeded")
    }
    if more {
      inputPosition = end + 1
      return true
    }
    inputPosition = end
    return false
  }

  func getfile() {
    let multisep = !options.flags.contains(.ONEISEPONLY)
    let nullpad = options.flags.contains(.NULLPAD)
    let isep = options.isep

    while options.skip > 0 {
      options.skip -= 1
      let more = getline()
      if options.flags.contains(.SKIPPRINT) {
        output(String(curline) + "\n")
      }
      // the input ended among the lines to skip: there is nothing to reshape
      if !more { return }
    }
    options.skip -= 1    // as in the original, the countdown ends below zero
    _ = getline()
    if options.flags.contains(.NOARGS) && curlen < options.owidth {
      options.flags.insert(.ONEPERLINE)
    }
    if options.flags.contains(.ONEPERLINE) {
      icols = 1
    } else {
      // count the columns on the first line
      var p = 0
      while p < curline.count {
        if curline[p] == isep && multisep { p += 1; continue }
        icols += 1
        while p < curline.count && curline[p] != isep { p += 1 }
        p += 1
      }
    }

    repeat {
      if options.flags.contains(.ONEPERLINE) {
        elem.append(curline)
        if maxlen < curlen { maxlen = curlen }
        irows += 1
        continue
      }
      var p = 0
      while p < curline.count {
        if curline[p] == isep && multisep { p += 1; continue }   // eat up column separators
        let start = p
        var entry : [Character] = []
        if curline[p] != isep {
          while p < curline.count && curline[p] != isep { p += 1 }   // find the end of the entry
          entry = Array(curline[start..<p])
        }
        // (a separator here, with -c, marks an empty column)
        if maxlen < entry.count { maxlen = entry.count }
        elem.append(entry)
        p += 1
      }
      if nullpad {   // pad missing entries
        while elem.count < irows * icols + icols && elem.count < (irows + 1) * icols {
          elem.append([])
        }
      }
      irows += 1
    } while getline()
  }

  // MARK: - Shaping

  func prepfile() {
    let nelem = elem.count
    if nelem == 0 { return }

    options.gutter += Int(Double(maxlen) * Double(options.propgutter) / 100.0)
    let colw = maxlen + options.gutter

    if options.flags.contains(.MTRANSPOSE) {
      options.orows = icols
      options.ocols = irows
    } else if options.orows == 0 && options.ocols == 0 {   // decide rows and cols
      options.ocols = options.owidth / colw
      if options.ocols == 0 {
        warnx("display width \(options.owidth) is less than column width \(colw)")
        options.ocols = 1
      }
      if options.ocols > nelem { options.ocols = nelem }
      options.orows = nelem / options.ocols + (nelem % options.ocols != 0 ? 1 : 0)
    } else if options.orows == 0 {   // decide on rows
      options.orows = nelem / options.ocols + (nelem % options.ocols != 0 ? 1 : 0)
    } else if options.ocols == 0 {   // decide on cols
      options.ocols = nelem / options.orows + (nelem % options.orows != 0 ? 1 : 0)
    }

    let total = options.orows * options.ocols
    if options.flags.contains(.RECYCLE) {
      var k = 0
      while elem.count < total {
        elem.append(elem[k])
        k += 1
      }
    }
    // entries that are missing are empty
    while elem.count < total { elem.append([]) }
    let ocols = options.ocols
    let orows = options.orows
    let gutter = options.gutter
    let usable = options.flags.contains(.RECYCLE) ? total : nelem

    colwidths = Array(repeating: 0, count: ocols)
    if options.flags.contains(.SQUEEZE) {
      if options.flags.contains(.TRANSPOSE) {
        var k = 0
        for i in 0..<ocols {
          var max = 0
          for _ in 0..<orows {
            if k < elem.count, elem[k].count > max { max = elem[k].count }
            k += 1
          }
          colwidths[i] = max + gutter
        }
      } else {
        for i in 0..<ocols {
          var max = 0
          var j = i
          while j < usable {
            if elem[j].count > max { max = elem[j].count }
            j += ocols
          }
          colwidths[i] = max + gutter
        }
      }
    } else {
      for i in 0..<ocols { colwidths[i] = colw }
    }
    if !options.flags.contains(.NOTRIMENDCOL) {
      if options.flags.contains(.RIGHTADJUST) {
        colwidths[0] -= gutter
      } else {
        colwidths[ocols - 1] = 0
      }
    }
    recycledCount = options.flags.contains(.RECYCLE) ? total : nelem
  }

  var recycledCount = 0

  var osepBytes : [UInt8] { Array(String(options.osep).utf8) }

  func prints(_ s : [Character], _ col : Int) {
    // a column past the last one (when the input was ragged) has no width
    let width = col < colwidths.count ? colwidths[col] : 0
    var n = options.flags.contains(.ONEOSEPONLY) ? 1 : width - s.count
    if options.flags.contains(.RIGHTADJUST) {
      while n > 0 { outbuf.append(contentsOf: osepBytes); n -= 1 }
    }
    outbuf.append(contentsOf: String(s).utf8)
    while n > 0 { outbuf.append(contentsOf: osepBytes); n -= 1 }
    if outbuf.count > 65536 { flush() }
  }

  func putfile() {
    let orows = options.orows
    let ocols = options.ocols
    if options.flags.contains(.TRANSPOSE) {
      for i in 0..<orows {
        var j = i
        while j < recycledCount {
          prints(elem[j], (j - i) / orows)
          j += orows
        }
        outbuf.append(10)
      }
    } else {
      for i in 0..<orows {
        for j in 0..<ocols {
          // entries after the last one are not printed (nor padded)
          let k = i * ocols + j
          if k < recycledCount { prints(elem[k], j) }
        }
        outbuf.append(10)
      }
    }
    flush()
  }
}
