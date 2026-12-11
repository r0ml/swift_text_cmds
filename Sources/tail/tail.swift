
// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2024
// from a file with the following notice:

/*
  SPDX-License-Identifier: BSD-3-Clause
 
  Copyright (c) 1991, 1993
   The Regents of the University of California.  All rights reserved.
 
  This code is derived from software contributed to Berkeley by
  Edward Sze-Tyan Wang.
 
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
 Differences from the system tail:
 - The -f and -F code (forward.swift) still uses kqueue, kevent and lseek from Darwin: there is no wrapper for them
   in CMigration.
 - The behaviour of the system tail that looks like a bug is copied: -b counts bytes (the offset is not multiplied by
   512) but +N still has 512 taken from it, which makes it negative (a regular file reports `Invalid argument`; a pipe
   is read to the end and nothing is shown; with -r, `failed to allocate memory`); -r -c N on a pipe that has fewer
   than N bytes loses its first line; -r on a pipe of one byte shows nothing; the argument "-" is a file name.
 - Files are read with ordinary reads, except a regular file in the reverse case, which is mapped (MappedFile), as the
   original does (and is read if it can't be mapped).
 */

import CMigration

@main final class tail : ShellCommand {
  
  var usage : String = """
usage: tail [-F | -f | -r] [-q] [-b # | -c # | -n #] [file ...]
"""
  
  struct CommandOptions {
//    var byteOffset: Int64 = 0
    var off : Int64 = 0
//    var numLines: Int64 = 0
    var fflag: Bool = false
    var Fflag: Bool = false
    var qflag: Bool = false
    var vflag: Bool = false
    var rflag: Bool = false
    var style: STYLE = .NOTSET
    var filePaths: [String] = []
    var args : [String] = CommandLine.arguments
  }

  var options : CommandOptions!
  
  // Enum to define different tail styles
  enum STYLE {
    case NOTSET
    case FBYTES
    case FLINES
    case RBYTES
    case RLINES
    case REVERSE
  }
  
  var rval : Int32 = 0
  var action : Action = .USE_SLEEP
  
  func parseOptions() throws(CmdErr) -> CommandOptions {
    //    var args = CommandLine.arguments.dropFirst() // Ignore the first argument (executable name)
    var options = CommandOptions()
    let supportedFlags = "+Fb:c:fn:qrv"
    let longOptions : [LongOption] = [
      .init("blocks", .required_argument),
      .init("bytes", .required_argument),
      .init("lines", .required_argument),
      .init("quiet", .no_argument),
      .init("silent", .no_argument),
      .init("verbose", .no_argument),
    ]

    let argo = try obsolete(CommandLine.arguments.dropFirst())
    let go = BSDGetopt_long(supportedFlags, longOptions, argo)

    while let (k, v) = try go.getopt_long() {
      switch k {
        case "F":
          options.Fflag = true
          options.fflag = true
        case "f":
          options.fflag = true
        case "q", "silent", "quiet":
          options.qflag = true
          options.vflag = false
        case "v", "verbose":
          options.vflag = true
          options.qflag = false
        case "r":
          options.rflag = true
        case "b", "blocks":
          try ARG(&options, v, 512, .FBYTES, .RBYTES)
        case "c", "bytes":
          try ARG(&options, v, 1, .FBYTES, .RBYTES)
        case "n", "lines":
          try ARG(&options, v, 1, .FLINES, .RLINES)
        default:
          throw CmdErr(1)
      }
    }
    
    options.filePaths = go.remaining
    
    if options.rflag {
      if options.fflag {
        throw CmdErr(1)
      }
      if options.style == .FBYTES {
        options.style = .RBYTES
      } else if options.style == .FLINES {
        options.style = .RLINES
      }
    }
    
    if options.style == .NOTSET {
      if options.rflag {
        options.off = 0
        options.style = .REVERSE
      } else {
        options.off = 10
        options.style = .RLINES
      }
    }
    
    return options
  }
  
  func runCommand() async throws(CmdErr) {
    if options.filePaths.count > 0 && options.fflag {
      var files = options.filePaths.map { (x : String) -> FileInfo in
        let fi = FileInfo(x)
        if !options.Fflag && fi.descriptor == nil {
          // report why (it is not an error to follow a file that will not open: the others are followed)
          do { try FileDescriptor(forReading: x).close() } catch { ierr(x, error) }
        }
        return fi
      }
      do {
        try await follow(&files)
      } catch {
        throw CmdErr(1, "\(error)")
      }
      if rval != 0 { throw CmdErr(Int(rval)) }
    } else if options.filePaths.count > 0 {
      var first = true
      for fn in options.filePaths {
        let fp : FileDescriptor
        do {
          fp = try FileDescriptor(forReading: fn)
        } catch {
          ierr(fn, error)
          continue
        }
        defer { try? fp.close() }
        if options.vflag || (!options.qflag && options.filePaths.count > 1) {
          printfn(fn, !first)
          first = false
        }
        do {
          if options.rflag {
            try reverse(fp, fn)
          } else {
            try forward(fp, fn)
          }
        } catch let e as CmdErr {
          throw e
        } catch {
          ierr(fn, error)
        }
      }
    } else {
      let fn = "stdin";
      var fflag = options.fflag
      /*
       * Determine if input is a pipe.  4.4BSD will set the SOCKET
       * bit in the st_mode field for pipes.  Fix this then.
       */
      if let fm = try? FileDescriptor.standardInput.stat(),
         fm.type == .fifo {
        fflag = false    /* POSIX.2 requires this. */
      }

      do {
        if (options.rflag) {
          try reverse(FileDescriptor.standardInput, fn)
        } else if fflag {
          var ff = [FileInfo()]
          try await follow(&ff)
        } else {
          try forward(FileDescriptor.standardInput, fn)
        }
      } catch let e as CmdErr {
        throw e
      } catch {
        ierr(fn, error)
      }
    }
    if rval != 0 { throw CmdErr(Int(rval)) }
  }

  /// A number as the offset of an option: a number in C syntax (so decimal, octal or hexadecimal) with an optional
  /// size suffix; anything after the suffix is ignored.
  func offsetValue(_ s : String) throws(OffsetError) -> Int64 {
    var chars = Array(s.utf8)[...]
    func space(_ c : UInt8) -> Bool { c == 0x20 || (c >= 0x09 && c <= 0x0d) }
    while let c = chars.first, space(c) { chars = chars.dropFirst() }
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
      if o1 || o2 { throw .tooLarge }
      value = a
      any = true
      chars = chars.dropFirst()
    }
    if !any { throw .invalid }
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
        default: throw .invalid
      }
      if value > (UInt64.max >> shift) { throw .tooLarge }
      value <<= shift
    }
    if value > UInt64(Int64.max) { throw .tooLarge }
    return negative ? -Int64(value) : Int64(value)
  }

  enum OffsetError : Error {
    case invalid, tooLarge
  }

  func ARG(_ options : inout CommandOptions, _ optarg : String, _ units : Int, _ forward : STYLE, _ backward : STYLE) throws(CmdErr) {
    if (options.style != .NOTSET) {
      throw CmdErr(1)
    }

    let value : Int64
    do {
      value = try offsetValue(optarg)
    } catch {
      switch error {
        case .invalid: errx(1, "illegal offset -- \(optarg): Invalid argument")
        case .tooLarge: errx(1, "illegal offset -- \(optarg): Result too large")
      }
    }
    // (as in the system tail, the offset is not multiplied by the unit of the option -- so -b counts bytes --
    // but a unit is taken off an offset that is measured from the start)
    options.off = value
    switch optarg.first {
      case "+":
        if (options.off != 0) {
          options.off -= Int64(units)
        }
        options.style = forward
      case "-":
        options.off = -options.off;
        fallthrough
      default:
        options.style = backward
    }
  }
}

// ==================================================


// **Example Usage**
/* do {
    print(try expandNumber("10K"))  // 10240
    print(try expandNumber("5M"))   // 5242880
    print(try expandNumber("2G"))   // 2147483648
    print(try expandNumber("1T"))   // 1099511627776
    print(try expandNumber("100"))  // 100 (default is bytes)
    print(try expandNumber("10P"))  // 11258999068426240
} catch {
    print("Error: \(error)")
}
*/

