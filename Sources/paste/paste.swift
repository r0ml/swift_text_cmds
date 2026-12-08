
// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2024
// from a file with the following notice:

/*-
  SPDX-License-Identifier: BSD-3-Clause
 
  Copyright (c) 1989, 1993
   The Regents of the University of California.  All rights reserved.
 
  This code is derived from software contributed to Berkeley by
  Adam S. Moskowitz of Menlo Consulting.
 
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


import CMigration

let EX_IOERR = 74

@main final class paste : ShellCommand {
  
  var usage : String = "usage: paste [-s] [-d delimiters] file ..."
  
  struct CommandOptions {
    var seq = false
    /// The delimiters, used in turn.  An empty one stands for "no delimiter" (`\0`).
    var delim : [String] = ["\t"]
    
    var args : [String] = CommandLine.arguments
  }

  var options : CommandOptions!

  func parseOptions() throws(CmdErr) -> CommandOptions {
    var options = CommandOptions()
    let supportedFlags = "d:s"
    let go = BSDGetopt(supportedFlags)
    
    while let (k, v) = try go.getopt() {
      switch k {
        case "d":
          let t = tr(v)
          if t.count == 0 {
            throw CmdErr(1, "no delimiters specified")
          }
          options.delim = t
        case "s":
          options.seq = true
        case "?":
          fallthrough
        default: throw CmdErr(1)
      }
    }
    options.args = go.remaining
    if options.args.count == 0 {
      throw CmdErr(1, usage)
    }
    
    return options
  }
  
  func runCommand() async throws(CmdErr) {
    if options.seq {
      try await sequential()
    } else {
      try await parallel()
    }
  }

  /// A source of lines.  Every "-" among the files reads from the same one, so each takes the next line in turn.
  final class LineSource {
    var iterator : AsyncLineReader.AsyncIterator
    var eof = false
    /// Whether the line last read was ended by a newline (the last line of a file may not be)
    var endedWithNewline = true
    init(_ fd : FileDescriptor) { iterator = fd.bytes.lines(true).makeAsyncIterator() }
    func next() async throws -> String? {
      if eof { return nil }
      guard let raw = try await iterator.next() else {
        eof = true
        return nil
      }
      endedWithNewline = raw.utf8.last == UInt8(ascii: "\n")
      return endedWithNewline ? String(raw.unicodeScalars.dropLast()) : raw
    }
  }

  /// Opens the files named on the command line ("-" is standard input).  Files that cannot be opened are
  /// reported, and left out when `skipFailures` is set.
  func openFiles(skipFailures : Bool) throws(CmdErr) -> (sources : [LineSource], failed : Bool) {
    let stdinSource = LineSource(FileDescriptor.standardInput)
    var sources = [LineSource]()
    var failed = false
    for p in options.args {
      if p == "-" {
        sources.append(stdinSource)
      } else {
        do {
          sources.append(LineSource(try FileDescriptor(forReading: p)))
        } catch {
          if !skipFailures { throw CmdErr(1, "\(p): \(error)") }
          warn("\(p): \(error)")
          failed = true
        }
      }
    }
    return (sources, failed)
  }

  func output(_ text : String) {
    try? FileDescriptor.standardOutput.writeAll(Array(text.utf8))
  }

  // MARK: - parallel()

  /// One line of output per round, made of the next line of each file, with the delimiters between
  /// them used in turn.  A file that has run out contributes nothing.
  func parallel() async throws(CmdErr)  {
    let (sources, _) = try openFiles(skipFailures: false)
    
    while true {
      var line = ""
      var any = false
      for (i, source) in sources.enumerated() {
        if i > 0 { line += options.delim[(i - 1) % options.delim.count] }
        do {
          if let text = try await source.next() {
            line += text
            any = true
          }
        } catch {
          throw CmdErr(EX_IOERR, "Error reading input; \(error)")
        }
      }
      if !any { break }
      output(line + "\n")
    }
  }
  
  // MARK: - sequential()

  /// Each file becomes one output line, its lines joined by the delimiters in turn.
  func sequential() async throws(CmdErr) {
    let (sources, failed) = try openFiles(skipFailures: true)
    
    for source in sources {
      var line = ""
      var count = 0
      do {
        while let text = try await source.next() {
          if count > 0 { line += options.delim[(count - 1) % options.delim.count] }
          line += text
          count += 1
        }
      } catch {
        throw CmdErr(1, "reading: \(error)")
      }
      // the line ends with a newline only if the file did
      if count > 0 { output(source.endedWithNewline ? line + "\n" : line) }
    }
    if failed { throw CmdErr(1) }
  }
  
  // MARK: - tr()

  /// Expands the escapes in a delimiter list: `\n`, `\t` and `\0` (no delimiter); any other
  /// escaped character stands for itself.  Each delimiter is one element of the result.
  func tr(_ s : String) -> [String] {
    var res = [String]()
    var inp = Substring(s)

    while !inp.isEmpty {
      let ch = inp.removeFirst()
      if ch == "\\" {
        if inp.isEmpty {
          // a backslash at the end stands for no delimiter
          res.append("")
        } else {
          let ch2 = inp.removeFirst()
          switch ch2 {
            case "n":
              res.append("\n")
            case "t":
              res.append("\t")
            case "0":
              res.append("")
            default:
              res.append(String(ch2))
          }
        }
      } else {
        res.append(String(ch))
      }
    }
    return res
  }
}
