
// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2024
// from a file with the following notice:

/*-
 SPDX-License-Identifier: BSD-2-Clause-FreeBSD

 Copyright (c) 2002 Tim J. Robbins.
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


/*
 * csplit -- split files based on context
 *
 * This utility splits its input into numbered output files by line number
 * or by a regular expression. Regular expression matches have an optional
 * offset with them, allowing the split to occur a specified number of
 * lines before or after the match.
 *
 * To handle negative offsets, we stop reading when the match occurs and
 * store the offset that the file should have been split at, then use
 * this output file as input until all the "overflowed" lines have been read.
 * The file is then closed and truncated to the correct length.
 *
 * We assume that the output files can be seeked upon (ie. they cannot be
 * symlinks to named pipes or character devices), but make no such
 * assumption about the input.
 */

/*
 Differences from the system csplit:
 - The regular expressions are Swift's (not POSIX basic regular expressions): this is left for the pass that converts
   the regular expressions.
 - Input is read as UTF-8 text: a byte that is not valid UTF-8 is replaced by U+FFFD where the system csplit copies it.
 - The message for an illegal option is not the system's (which has `X:` in place of the name of the command).
 */

import CMigration
import Synchronization


/// Size of the chunks read when winding the overflow file backwards (C's `BUFSIZ` on Darwin).
let bufferSize = 1024

let doclean = Mutex(false)
let filesToClean = Mutex<[String]>([])

@main final class csplit : ShellCommand {

  var usage : String = "usage: csplit [-ks] [-f prefix] [-n number] file args ..."

  struct CommandOptions {
    var kflag = false
    var sflag = false
    var prefix = "xx"
    var sufflen = 2
    var infn = ""
    var args : [String] = CommandLine.arguments
  }

  var options : CommandOptions!

  var currfile = ""
  var nfiles = 0
  var maxfiles = 0
  var lineno: Int64 = 0
  var truncofs: Int64 = 0
  var ofp: FileDescriptor!

  /// The input being read: the input file, or an overflow file (the lines that were written to a file and are to be read
  /// again).  `overFd` is the overflow file that is read (nil for the input), which is cut to `truncofs` when it has been
  /// read; the sources that were being read when an overflow began wait in `suspended`.
  var srcx : AsyncLineReader.AsyncIterator!
  var overFd : FileDescriptor?
  var suspended : [(src: AsyncLineReader.AsyncIterator, fd: FileDescriptor?, truncofs: Int64)] = []

  /// A line that is read again, as the first line of the next file
  var pushback : String?

  /// Whether the end of the input has been read (as with the system csplit, which then makes no file for the rest of it)
  var inputEnded = false

  // A repetition count used with patterns.
  var reps = 0


  func parseOptions() throws(CmdErr) -> CommandOptions {
    var options = CommandOptions()
    let supportedFlags = "ksf:n:"
    let go = BSDGetopt(supportedFlags)

    while let (k, v) = try go.getopt() {
      switch k {
        case "k":
          options.kflag = true
        case "s":
          options.sflag = true
        case "f":
          options.prefix = v
        case "n":
          guard let num = Int(v), num > 0 else {
            errx(1, "\(v): bad suffix length")
          }
          options.sufflen = num
        default: throw CmdErr(1)
      }
    }
    options.args = go.remaining

    // Make sure there is an input file.
    if options.args.count < 1 {
      throw CmdErr(1)
    }


    // Check that the output file name (prefix + suffix) won’t be too long.
    //    let PATH_MAX = 1024
    if options.prefix.count + options.sufflen >= MAXPATHLEN {
      throw CmdErr(1, "name too long")
    }

    options.infn = options.args.removeFirst()
    return options
  }

  func runCommand() async throws(CmdErr) {

    var infn = options.infn

    // Open the input file.
    if infn == "-" {
      srcx = FileDescriptor.standardInput.bytes.lines(true).makeAsyncIterator()
      // Use standard input.
      infn = "stdin"
    } else {

      do {
        srcx = try FileDescriptor(forReading: infn ).bytes.lines(true).makeAsyncIterator()
      } catch {
        throw CmdErr(1, "\(infn): \(error)")
      }
    }

    if !options.kflag {
      doclean.withLock { $0 = true }
      onExit { cleanup() }

      for sig in [Signal.hangUp, .interrupt, .terminate] {
        sig.install(.handler(handlesig))
      }
    }

    lineno = 0
    nfiles = 0
    truncofs = 0

    // Calculate maxfiles = 10^sufflen, ensuring we don’t overflow.
    if options.sufflen > 16 {
      throw CmdErr(1, "\(options.sufflen): suffix too long (limit 16)")
    }
    maxfiles = 10^options.sufflen

    var exprs = options.args

    // Create files based on supplied patterns
    while nfiles < maxfiles-1,
          !exprs.isEmpty {
      let expr = exprs.removeFirst()

      // Look ahead & see if thsi pattern has any repetitions
      if exprs.first?.first == "{" {
        let repss = exprs.removeFirst()
        let rs = repss.dropFirst()
        if rs.last == "}",
           let r = Int(rs.dropLast()), r >= 0 {
          reps = r
        } else {
          throw CmdErr(1, "\(rs): bad repetition count")
        }
      } else {
        reps = 0
      }

      // Dispatch the expression to the appropriate handler.
      if expr.first == "/" || expr.first == "%" {
        repeat {
          try await do_rexp(expr: expr)
          reps -= 1
        } while reps >= 0 && nfiles < maxfiles - 1
      } else if expr.first?.isNumber == true {
        try await do_lineno(expr: expr)
      } else {
        throw CmdErr(1, "\(expr): unrecognised pattern")
      }
    }

    try await restOfFile()
  }

    /// Copy the rest of the input into a new file.

  func restOfFile() async throws(CmdErr) {
    // FIXME: need to check that there is more data to read
    //    if feof(inFile) {

    // (when the input has all been read, there is no file for what is left of it)
    if inputEnded && pushback == nil && overFd == nil {
      doclean.withLock { $0 = false }
      return
    }
    let first = try await getLine()
    ofp = try newfile()

    do {
      if let first { try ofp.writeAll(Array(first.utf8)) }
      while true {
        guard let p = try await getLine() else { break }
        try ofp.writeAll(Array(p.utf8))
      }

      if !options.sflag {
        let k = try ofp.seek(offset: 0, from: .current)
        print("\(k)")
      }
      try ofp.close()
    } catch {
      throw CmdErr(1, "read or write error: \(error)")
    }

    doclean.withLock { $0 = false }
    await Task.yield()
  }

  /*
   Explanation
   •  Signal Handling & Cleanup:
   The C code’s signal handler and atexit(3) registration are reproduced by installing our C–compatible handlesig function and registering cleanup with onExit.
   */


  /// Create a new output file based on the current nfiles count.
  /// The filename is created by concatenating the prefix with the nfiles number,
  /// zero–padded to the requested width.
  func newfile() throws(CmdErr) -> FileDescriptor {
    // Construct the file name.
    let digits = String(nfiles)
    let numStr = String(repeating: "0", count: max(0, options.sufflen - digits.count)) + digits
    currfile = options.prefix + numStr
    filesToClean.withLock { $0.append(currfile) }
    do {
      let fp = try FileDescriptor.open(currfile, .readWrite, options: [.create, .truncate], permissions: [.ownerReadWrite])
      try fp.seek(offset: 0, from: .start)
      nfiles += 1
      return fp
    } catch {
      throw CmdErr(1, "\(currfile): \(error)")
    }
  }


  /// Read the next line from the “input” (or overflow) and update the global line counter.
  /// Read the next line (with its line terminator) from the pushed back line, the overflow file or the input, and update
  /// the line counter.  When the overflow file has been read, it is cut to the length it should have had.
  func getLine() async throws(CmdErr) -> String? {
    if let line = pushback {
      pushback = nil
      lineno += 1
      return line
    }
    while true {
      do {
        if let line = try await srcx.next() {
          lineno += 1
          // (the end of the input is seen by reading the last line, if it has no newline)
          if overFd == nil && line.last != "\n" { inputEnded = true }
          return line
        }
        if overFd == nil { inputEnded = true }
      } catch {
        throw CmdErr(1, "reading: \(error)")
      }
      if let fd = overFd {
        do {
          try fd.resize(to: truncofs)
          try fd.close()
        } catch {
          throw CmdErr(1, "overflow: \(error)")
        }
        let prev = suspended.removeLast()
        srcx = prev.src
        overFd = prev.fd
        truncofs = prev.truncofs
        continue
      }
      return nil
    }
  }



  /// Conceptually rewind the input (as obtained by get_line()) back `n' lines.
  func toomuch(file: FileDescriptor?, _ nn: Int) throws(CmdErr) {
    var n = nn
    lineno -= Int64(n)

    do {
      // Wind the overflow file backwards to `n' lines before the
      // current one.

      var x = Int64.max
    outer:
      repeat {
        let k = try ofp.seek(offset: 0, from: .current)
        let kk = k < bufferSize ? 0 : k - Int64(bufferSize)
        try ofp.seek(offset: kk, from: .start)
        let buf = try ofp.readUpToCount(bufferSize)
        try ofp.seek(offset: kk, from: .start)
        for (i, c) in buf.reversed().enumerated() {
          if c == 10 {
            if n == 0 {
              x = kk + Int64(buf.count - i)
              break outer }
            n -= 1
          }
        }
        if kk == 0 {
          x = 0
          break;
        }
      } while n > 0
      try ofp.seek(offset: x, from: .start)

      // get_line() will read from here. Next call will truncate to
      // truncofs in this file.
      suspended.append((srcx, overFd, truncofs))
      srcx = ofp.bytes.lines(true).makeAsyncIterator()
      overFd = ofp
      truncofs = x
    } catch {
      throw CmdErr(1, "\(currfile): \(error)")
    }
  }


  // MARK: - Pattern Handlers

  /// Handle /regexp/ and %regexp% patterns.
  func do_rexp(expr: String) async throws(CmdErr) {

    guard !expr.isEmpty else {
      throw CmdErr(1, "empty regexp")
    }

    let delim: Character = expr.first!
    var re = expr.dropFirst()
    // the closing delimiter is the last one that is not escaped
    var ofs = 0
    if let z = re.lastIndex(of: delim), z == re.startIndex || re[re.index(before: z)] != "\\" {
      let pofs = re[z...].dropFirst()
      re = re[re.startIndex..<z]
      if !pofs.isEmpty {
        if let oo = Int(pofs) {
          ofs = oo
        } else {
          throw CmdErr(1, "\(pofs): bad offset")
        }
      }
    } else {
      throw CmdErr(1, "\(re): bad offset")
    }

    // FIXME: convert the string to a Basic regex (see grep or sed)
    // Compile the regex.
    if re.isEmpty {
      throw CmdErr(1, ": bad regular expression")
    }
    var regex : Regex<Substring>
    do {
      regex = try Regex(String(re))
    } catch {
      throw CmdErr(1, "\(re): bad regular expression")
    }

    // For a '/' pattern we create a permanent new file.
    // For a '%' pattern we create a temporary file.
    if delim == "/" {
      ofp = try newfile()
    } else {
      // Create a temporary file (that is removed at once: it goes away when it is closed)
      let tempName = globallyUniqueString()
      do {
        ofp = try FileDescriptor.open(tempName, .readWrite, options: [.create], permissions: [.ownerReadWrite])
        try FilePath(tempName).removeFile()
        try ofp.seek(offset: 0, from: .start)
      } catch {
        throw CmdErr(1, "tmpfile open failed: \(error)")
      }
    }

    // (the first line of a file is not tested: it is the line that the last pattern left, or the first of the input)
    var first = true
    var matched = false
    do {
      while let line = try await getLine() {
        if !first {
          var text = line
          if text.last == "\n" { text.removeLast() }
          if try regex.firstMatch(in: text) != nil {
            matched = true
            if ofs > 0 {
              try ofp.writeAll(Array(line.utf8))
            } else if ofs == 0 {
              // the line goes to the next file
              pushback = line
              lineno -= 1
            } else {
              try ofp.writeAll(Array(line.utf8))
            }
            break
          }
        }
        try ofp.writeAll(Array(line.utf8))
        first = false
      }
    } catch let e as CmdErr {
      throw e
    } catch {
      throw CmdErr(1, "read error: \(error)")
    }

    // If no match was found, clean up and exit.
    if !matched {
      throw CmdErr(1, "\(re): no match")
    }

    if ofs < 0 {
      // For negative offset: “rewind” by the lines after the split (the matching line, and -ofs before it).
      try toomuch(file: ofp, 1 - ofs)
    } else if ofs > 1 {
      // For positive offset: copy the requested number of lines (the matching line is the first of them)
      for _ in 1..<ofs {
        guard let line = try await getLine() else { break }
        do { try ofp.writeAll(Array(line.utf8)) } catch { throw CmdErr(1, "write error: \(error)") }
      }
    }

    if !options.sflag && delim == "/" {
      let oo = try! ofp.seek(offset: 0, from: .current)
      print("\(oo)")
    }
    if overFd?.rawValue != ofp.rawValue {
      do {
        try ofp.close()
      } catch {
        throw CmdErr(1, "\(currfile): \(error)")
      }
    }
  }

  /// Handle splits based on line number.
  func do_lineno(expr: String) async throws(CmdErr) {
    guard let tgtline = Int(expr), tgtline > 0 else {
      throw CmdErr(1, "\(expr): bad line number")
    }
    var lastline = tgtline
    if lastline <= Int(lineno) {
      throw CmdErr(1, "\(expr): can't go backwards")
    }

    while nfiles < Int(maxfiles) - 1 {
      var ofp = try newfile()
      // Write lines until we have written (lastline - 1) lines.
      while (lineno + 1) != lastline {
        guard let line = try await getLine() else {
          throw CmdErr(1, "\(lastline): out of range")
        }
        do { try ofp.writeAll(Array(line.utf8)) } catch { throw CmdErr(1, "write error: \(error)") }
      }

      if !options.sflag {
        let oo = try! ofp.seek(offset: 0, from: .current)
        print("\(oo)")
      }
      do {
        try ofp.close()
      } catch {
        throw CmdErr(1, "\(currfile): \(error)")
      }
      if reps <= 0 { break }
      reps -= 1
      lastline += tgtline
    }
  }

}

/// Our signal handler. (In the __APPLE__ case we re–raise the signal after cleanup.)
@_cdecl("handlesig")
func handlesig(signal: Int32) {
  // On non–Apple systems we could simply _exit(2), but here we do cleanup and re–raise.
  // Reset to default handler and re–raise:
  Signal(signal).install(.default)
  Signal(signal).raiseHere()
}

/// Remove any partial output files created.
func cleanup() {
  if (doclean.withLock { $0 } ) {
    let k = filesToClean.withLock { $0 }
    //    let fm = FileManager.default
    for i in k {
      try? FilePath(i).removeFile()
    }
  }
}

enum StringEncodingError: Error {
  case invalid(String)
}


// ============

public func globallyUniqueString() -> String {
  uuidString().uppercased()
}
