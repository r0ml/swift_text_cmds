
// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2024
// from a file with the following notice:

/*-
  SPDX-License-Identifier: BSD-3-Clause
 
  Copyright (c) 1987, 1993, 1994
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
 Differences from the system split (it follows the system split, not the FreeBSD one):
 - There is no automatic extension of the suffix: -a 0 is the same as the default of two letters, and when the names
   run out `split: too many files` is reported (exit status 65).
 - The regular expression of -p is the POSIX one of the system (regcomp and regexec), which keeps `import Darwin`
   until the regular expression pass.  As in the system split, the pattern is matched against each line with its last
   byte left off (so a last line that has no newline loses a real character).
 - -b with a byte count that does not fit in a signed 64-bit integer (8E and up) reports `write: Invalid argument`
   (exit status 74), as the system split does, after creating the first (empty) file.
 */

import CMigration

// for regcomp and regex
import Darwin

@main final class split : ShellCommand {

  let DEFLINE: Int = 1000 // Default number of lines per file
  let MAXBSIZE = 8192 // Define an appropriate buffer size

  var usage : String = """
usage: split [-cd] [-l line_count] [-a suffix_length] [file [prefix]]
       split [-cd] -b byte_count[K|k|M|m|G|g] [-a suffix_length] [file [prefix]]
       split [-cd] -n chunk_count [-a suffix_length] [file [prefix]]
       split [-cd] -p pattern [-a suffix_length] [file [prefix]]
"""

  struct CommandOptions {
    var bytecnt = 0      // Byte count to split on
    var chunks: Int = 0         // Chunks count to split into
    var clobber: Bool = true    // Whether to overwrite existing output files
    var numlines: Int = 0       // Line count to split on
    var iurl : String? = nil
    var ifd: FileDescriptor = FileDescriptor.standardInput
    var fname: String = ""      // File name prefix
    var sufflen: Int = 2        // File name suffix length
    var pflag: Bool = false
    var dflag: Bool = false
    var rgx : Darwin.regex_t = Darwin.regex_t()
    var args : [String] = CommandLine.arguments
  }

  var options: CommandOptions!

  // The exit statuses of sysexits.h
  let EX_USAGE = 64
  let EX_DATAERR = 65
  let EX_NOINPUT = 66

  /// How a number given as an option argument was found wanting
  enum NumberError : Error {
    case invalid, tooLarge
  }

  func isSpace(_ c : UInt8) -> Bool {
    c == 0x20 || (c >= 0x09 && c <= 0x0d)
  }

  /// A decimal integer as strtoll reads it: leading white space and a sign are allowed, and nothing may follow.
  func parseInteger(_ s : String) throws(NumberError) -> Int {
    var digits = Array(s.utf8)[...]
    while let c = digits.first, isSpace(c) { digits = digits.dropFirst() }
    var negative = false
    if let c = digits.first, c == UInt8(ascii: "+") || c == UInt8(ascii: "-") {
      negative = c == UInt8(ascii: "-")
      digits = digits.dropFirst()
    }
    if digits.isEmpty { throw .invalid }
    var value = 0
    for c in digits {
      guard c >= UInt8(ascii: "0") && c <= UInt8(ascii: "9") else { throw .invalid }
      let (m, o1) = value.multipliedReportingOverflow(by: 10)
      let (a, o2) = m.subtractingReportingOverflow(Int(c - UInt8(ascii: "0")))
      if o1 || o2 { value = 0; throw .tooLarge }   // (accumulated negatively so that Int.min is reachable)
      value = a
    }
    if negative { return value }
    if value == Int.min { throw .tooLarge }
    return -value
  }

  /// A byte count as expand_number reads it: a number in C syntax (so, decimal, octal or hexadecimal), optionally
  /// followed by a size suffix; characters after a suffix are ignored.
  func expandNumber(_ s : String) -> Int? {
    var chars = Array(s.utf8)[...]
    while let c = chars.first, isSpace(c) { chars = chars.dropFirst() }
    var negative = false
    if let c = chars.first, c == UInt8(ascii: "+") || c == UInt8(ascii: "-") {
      negative = c == UInt8(ascii: "-")
      chars = chars.dropFirst()
    }
    func digit(_ c : UInt8) -> UInt64? {
      switch c {
        case UInt8(ascii: "0")...UInt8(ascii: "9"): return UInt64(c - UInt8(ascii: "0"))
        case UInt8(ascii: "a")...UInt8(ascii: "f"): return UInt64(c - UInt8(ascii: "a")) + 10
        case UInt8(ascii: "A")...UInt8(ascii: "F"): return UInt64(c - UInt8(ascii: "A")) + 10
        default: return nil
      }
    }
    var base : UInt64 = 10
    if chars.first == UInt8(ascii: "0") {
      if chars.count > 2, chars[chars.startIndex + 1] | 0x20 == UInt8(ascii: "x"), digit(chars[chars.startIndex + 2]) != nil {
        base = 16
        chars = chars.dropFirst(2)
      } else {
        base = 8
      }
    }
    var value : UInt64 = 0
    var any = false
    while let c = chars.first, let d = digit(c), d < base {
      let (m, o1) = value.multipliedReportingOverflow(by: base)
      let (a, o2) = m.addingReportingOverflow(d)
      if o1 || o2 { return nil }
      value = a
      any = true
      chars = chars.dropFirst()
    }
    if !any { return nil }
    if let c = chars.first {
      let shift : UInt64
      switch c | 0x20 {
        case UInt8(ascii: "b"): shift = 0
        case UInt8(ascii: "k"): shift = 10
        case UInt8(ascii: "m"): shift = 20
        case UInt8(ascii: "g"): shift = 30
        case UInt8(ascii: "t"): shift = 40
        case UInt8(ascii: "p"): shift = 50
        case UInt8(ascii: "e"): shift = 60
        default: return nil
      }
      if value > (UInt64.max >> shift) { return nil }
      value <<= shift
    }
    if negative { value = 0 &- value }
    return Int(bitPattern: UInt(value))
  }

  /// A number given as an option argument, which must be positive (or, for the suffix length, not negative)
  func positiveOption(_ v : String, _ what : String, allowZero : Bool = false) throws(CmdErr) -> Int {
    do {
      let n = try parseInteger(v)
      if n < 0 || (n == 0 && !allowZero) { errx(EX_USAGE, "\(v): \(what) is too small") }
      return n
    } catch {
      switch error {
        case .tooLarge: errx(EX_USAGE, "\(v): \(what) is too large")
        case .invalid: errx(EX_USAGE, "\(v): \(what) is invalid")
      }
    }
  }

  func parseOptions() throws(CmdErr) -> CommandOptions {
    var options = CommandOptions()
    let supportedFlags = "0::1::2::3::4::5::6::7::8::9::a:b:cdl:n:p:"
    let go = BSDGetopt(supportedFlags)

    // FIXME: need to put the locale back in
//    let locale = Locale.current.identifier

    while true {
      let option : (Character, String)?
      do {
        option = try go.getopt()
      } catch {
        throw CmdErr(EX_USAGE, error.message)
      }
      guard let (k, v) = option else { break }
      switch k {
        case "0"..."9":
          // Undocumented Kludge: split was originally designed to take a number after a dash
          if options.numlines != 0 { throw CmdErr(EX_USAGE) }
          options.numlines = try positiveOption(String(k)+v, "line count")
        case "a": // suffix length
          options.sufflen = try positiveOption(v, "suffix length", allowZero: true)
          if options.sufflen == 0 { options.sufflen = 2 }
        case "b": // byte count
          guard let bc = expandNumber(v) else {
            errx(EX_USAGE, "\(v): byte count is invalid")
          }
          options.bytecnt = bc
        case "c": // continue, don't overwrite output files
          options.clobber = false
        case "d": // decimal suffix
          options.dflag = true
        case "l": // line count
          if options.numlines != 0 {
            throw CmdErr(EX_USAGE)
          }
          options.numlines = try positiveOption(v, "line count")
        case "n": // chunks
          options.chunks = try positiveOption(v, "number of chunks")
        case "p": // pattern matching
          let error = regcomp(&options.rgx, v, REG_EXTENDED | REG_NOSUB)
          if error != 0 {
            let s = regerror(error, options.rgx)
            errx(EX_USAGE, "\(v): regex is invalid: \(s)")
          }
          options.pflag = true
        default: throw CmdErr(EX_USAGE)
      }
    }

    var args = go.remaining

    if args.count > 0 { // input file
      if args[0] == "-" {
        options.ifd = FileDescriptor.standardInput
      } else {
        do {
          options.iurl = args[0]
          options.ifd = try FileDescriptor(forReading: args[0])
        } catch {
          errx(EX_NOINPUT, "\(args[0]): \(error)")
        }
      }
      args.removeFirst()
    }

    if args.count > 0 {
      options.fname = args[0]
      args.removeFirst()
    }

    if args.count > 0 {
      throw CmdErr(EX_USAGE)
    }

    if options.pflag && (options.numlines != 0 || options.bytecnt != 0 || options.chunks != 0) {
      throw CmdErr(EX_USAGE)
    }

    if options.numlines == 0 { options.numlines = DEFLINE }
    else if options.bytecnt != 0 || options.chunks != 0 {
      throw CmdErr(EX_USAGE)
    }

    if options.bytecnt != 0 && options.chunks != 0 {
      throw CmdErr(EX_USAGE)
    }

    return options
  }

  func runCommand() async throws(CmdErr) {
    if options.chunks != 0 {
      try split3()
    } else if options.bytecnt != 0 {
      try split1()
    } else {
      try split2()
    }
  }

  /// The whole of the input, when it had to be read to learn its size (-n on a pipe)
  var slurped : [UInt8]? = nil
  var slurpedPosition = 0

  /// The next piece of the input: empty at the end
  func readInput() throws(CmdErr) -> ArraySlice<UInt8> {
    if let slurped {
      let end = min(slurped.count, slurpedPosition + MAXBSIZE)
      defer { slurpedPosition = end }
      return slurped[slurpedPosition..<end]
    }
    do {
      return try ArraySlice(options.ifd.readUpToCount(MAXBSIZE))
    } catch {
      throw CmdErr(1, "read: \(error)")
    }
  }

  func writeOutput(_ state : splitState, _ bytes : ArraySlice<UInt8>) throws(CmdErr) {
    // (a negative count comes from a size that does not fit: nothing can be written)
    if options.bytecnt < 0 { throw CmdErr(74, "write: Invalid argument") }
    do {
      try state.ofd?.write(Array(bytes))
    } catch {
      throw CmdErr(74, "write: \(error)")
    }
  }

  /// Split the input by bytes
  func split1() throws(CmdErr) {

    var bcnt = 0
    var nfiles = 0
    var state = splitState(options)

    while true {
      var buffer = try readInput()
      guard buffer.count > 0 else { break }
      var len = buffer.count
      if state.ofd == nil {
        if options.chunks == 0 || nfiles < options.chunks {
          try newfile(&state)
          nfiles += 1
        }
      }

      if options.bytecnt < 0 || bcnt + len > options.bytecnt {
        if options.bytecnt < 0 { try writeOutput(state, buffer) }
        let dist = options.bytecnt - bcnt

        try writeOutput(state, buffer.prefix(dist))

        buffer = buffer.dropFirst(dist)
        len -= dist

        while len >= options.bytecnt {
          if options.chunks == 0 || nfiles < options.chunks {
            try newfile(&state)
            nfiles += 1
          }
          try writeOutput(state, buffer.prefix(options.bytecnt))
          buffer = buffer.dropFirst(options.bytecnt)
          len -= options.bytecnt
        }

        if len != 0 {
          if options.chunks == 0 || nfiles < options.chunks {
            try newfile(&state)
            nfiles += 1
          }
          try writeOutput(state, buffer)
        } else {
          try? state.ofd?.close()
          state.ofd = nil
        }
        bcnt = len
      } else {
        bcnt += len
        try writeOutput(state, buffer)
      }
    }
  }

  /// Split the input by lines (or at the lines that match a pattern)
  func split2() throws(CmdErr) {
    var state = splitState(options)
    var lcnt: Int = 0
    var rgx = options.rgx
    var line : [UInt8] = []

    /// Handle a line: `terminated` is whether it ends with a newline (which `line` then includes)
    func handle() throws(CmdErr) {
      if options.pflag {
        // as the system split does, leave off the last byte of the line when matching (that is, the newline)
        let subject = line.dropLast()
        var pmatch = Darwin.regmatch_t()
        pmatch.rm_so = 0
        pmatch.rm_eo = Darwin.regoff_t(subject.count)
        let matched = subject.withUnsafeBufferPointer { b -> Bool in
          var z = Array(b) + [0]
          return z.withUnsafeMutableBufferPointer { zp in
            zp.baseAddress!.withMemoryRebound(to: CChar.self, capacity: zp.count) { cp in
              Darwin.regexec(&rgx, cp, 0, &pmatch, REG_STARTEND) == 0
            }
          }
        }
        if matched { try newfile(&state) }
      } else {
        if lcnt == options.numlines {
          try newfile(&state)
          lcnt = 1
        } else {
          lcnt += 1
        }
      }
      if state.ofd == nil {
        try newfile(&state)
      }
      try writeOutput(state, line[...])
      line.removeAll(keepingCapacity: true)
    }

    while true {
      let buffer = try readInput()
      if buffer.isEmpty { break }
      for byte in buffer {
        line.append(byte)
        if byte == UInt8(ascii: "\n") { try handle() }
      }
    }
    if !line.isEmpty { try handle() }
  }

  /// Split the input into specified number of chunks
  func split3() throws(CmdErr) {
    var fs : UInt = 0
    if options.iurl != nil {
      do {
        fs = try fileSize(at: FilePath(options.iurl!))
      } catch {
        throw CmdErr(1, "Stat error: \(options.iurl!)")
      }
    } else {
      // the size of a pipe is not known until it has been read
      var all : [UInt8] = []
      while true {
        let piece = try readInput()
        if piece.isEmpty { break }
        all.append(contentsOf: piece)
      }
      slurped = all
      slurpedPosition = 0
      fs = UInt(all.count)
    }
    if options.chunks > fs {
      throw CmdErr(1, "can't split into more than \(fs) files")
    }

    options.bytecnt = Int(fs) / options.chunks
    try split1()
  }


  struct splitState {
    var fnum = 0
    var fname = ""
    var sufflen = 2
    var ofd : FileDescriptor?
    
    init(_ options: CommandOptions) {
      self.sufflen = options.sufflen
      self.fname = options.fname
    }
  }
  
  /// Open a new output file
  func newfile(_ state : inout splitState) throws(CmdErr) {
    var maxfiles = 1
//    var flags = Darwin.O_WRONLY | Darwin.O_CREAT | Darwin.O_TRUNC
    var patt = "0123456789"
    
    if let ofd = state.ofd {
      do {
        try ofd.close()
      } catch {
        throw CmdErr(1, "closing file: \(error)")
      }
    } else {
      if state.fname.isEmpty {
        state.fname = "x"
      }
    }
    
    while true { // again
      if options.dflag {
        patt = "0123456789"
      } else {
        patt = "abcdefghijklmnopqrstuvwxyz"
      }
      
      let pattlen = patt.count
      
      for i in 0..<state.sufflen {
        if Int.max / pattlen < maxfiles {
          throw CmdErr(EX_USAGE, "suffix is too long (max \(i))")
        } else {
          maxfiles *= pattlen
        }
      }
      
      if state.fnum >= maxfiles {
        throw CmdErr(EX_DATAERR, "too many files")
      }
      
      let fpnt = makeSuffix(state.fnum, state.sufflen, options.dflag)
      state.fnum += 1
      
      do {
        if !options.clobber {
          if let _ = try? FilePath(state.fname+fpnt).stat(followTargetSymlink: false) {
            continue
          }
        }
        state.ofd = try FileDescriptor.open(state.fname + fpnt, .writeOnly, options: [.create, .truncate], permissions: [.ownerReadWrite, .groupReadWrite, .otherReadWrite])   // (less the umask)
          break
      } catch {
        throw CmdErr(74, "\(state.fname + fpnt): \(error)")
      }
    }
  }
  
  func makeSuffix(_ fnum : Int, _ sufflen : Int, _ dflag : Bool) -> String {
    var tfnum = fnum
    var fpnt : [Character] = Array(repeating: " ", count: sufflen)
    let patt = Array(dflag ? "0123456789" : "abcdefghijklmnopqrstuvwxyz")
    
    
    for i in stride(from: sufflen, to: 0, by: -1) {
      fpnt[i-1] = patt[tfnum % patt.count]
      tfnum /= patt.count
    }
    return String(fpnt)
  }
  
}

public func fileSize(at path: FilePath) throws -> UInt {
  let statBuf = try path.stat()
  return UInt(statBuf.size)
}
