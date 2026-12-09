
// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2024
// from a file with the following notice:

/*-
  SPDX-License-Identifier: BSD-3-Clause
 
  Copyright (c) 1987, 1992, 1993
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
 Differences from the system rev:
 - Input is read as bytes and reversed by Unicode scalar (not by grapheme cluster).  On input that is not valid UTF-8
   the reversed valid prefix of the line is written (nothing if there is none), `rev: NAME: Illegal byte sequence`
   is reported, the exit status is 1, and that input is abandoned.  (The system rev in the C locale passes the bytes
   through.)
 - Messages are prefixed with the short program name; the system rev uses the path the program was invoked by
   (the test for the usage message is a known issue for that reason).
 */

import CMigration

@main final class rev : ShellCommand {

  var usage : String = "usage: rev [file ...]"
  
  struct CommandOptions {
    var args : [String] = CommandLine.arguments
  }

  var options : CommandOptions!

  func parseOptions() throws(CmdErr) -> CommandOptions {
    var options = CommandOptions()
    let supportedFlags = ""
    let go = BSDGetopt(supportedFlags)
    
    while let (k, _) = try go.getopt() {
      switch k {
        case "?": fallthrough
        default: throw CmdErr(1)
      }
    }
    options.args = go.remaining
    return options
  }
  
  /// Reverses a line, by code point.  If the line is not valid UTF-8, returns what came before the
  /// first invalid sequence (reversed), and `false`.
  func reverse(_ line : [UInt8]) -> (text : String, valid : Bool) {
    var scalars = [Unicode.Scalar]()
    var iterator = line.makeIterator()
    var decoder = UTF8()
    var valid = true
    decode: while true {
      switch decoder.decode(&iterator) {
        case .scalarValue(let scalar): scalars.append(scalar)
        case .emptyInput: break decode
        case .error:
          valid = false
          break decode
      }
    }
    return (String(String.UnicodeScalarView(scalars.reversed())), valid)
  }

  /// Writes the lines of `fd` reversed.  Returns false if the input was not valid text.
  func process(_ fd : FileDescriptor, name : String) async throws -> Bool {
    var line = [UInt8]()
    var lines = fd.bytes.makeAsyncIterator()

    func finish() -> Bool {
      let (text, valid) = reverse(line)
      // nothing is written for a line that is invalid from its first character
      if valid || !text.isEmpty {
        FileDescriptor.standardOutput.write(text + "\n")
      }
      line.removeAll(keepingCapacity: true)
      return valid
    }

    while let byte = try await lines.next() {
      if byte == UInt8(ascii: "\n") {
        if !finish() { return false }
      } else {
        line.append(byte)
      }
    }
    // a last line that has no newline is reversed too
    if !line.isEmpty { return finish() }
    return true
  }

  func runCommand() async throws(CmdErr) {
    var rval = 0
    if options.args.isEmpty {
      do {
        if try await !process(FileDescriptor.standardInput, name: "stdin") {
          FileDescriptor.standardError.write("rev: stdin: Illegal byte sequence\n")
          rval = 1
        }
      } catch {
        throw CmdErr(1, "read failure on stdin: \(error)")
      }
    }
    for f in options.args {
      do {
        let fh = try FileDescriptor(forReading: f)
        if try await !process(fh, name: f) {
          FileDescriptor.standardError.write("rev: \(f): Illegal byte sequence\n")
          rval = 1
        }
        try fh.close()
      } catch {
        FileDescriptor.standardError.write("rev: \(f): \(error)\n")
        rval = 1
      }
    }
    if rval == 0 { return }

    throw CmdErr(rval, "")
  }
}
