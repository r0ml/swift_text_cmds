
// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2024
// from a file with the following notice:

/*-
  SPDX-License-Identifier: BSD-3-Clause
 
  Copyright (c) 1990, 1993
   The Regents of the University of California.  All rights reserved.
 
  This code is derived from software contributed to Berkeley by
  Kevin Ruddy.
 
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
 Differences from the system fold:
 - A NUL in a line: the system fold, reading C strings, drops what follows it in the line; this fold keeps it (the test nul_in_line
   is a known issue).
 - Input is read as UTF-8 characters, and columns are counted in characters (by the width of the character), where the system fold,
   in the C locale, counts the bytes of a multibyte character (with -b the bytes are counted here as there).  Input that is not
   valid UTF-8 has the bad bytes replaced by U+FFFD (the system fold passes them through).
 */

import CMigration

// Constants
let DEFLINEWIDTH = 80

@main final class fold : ShellCommand {
  

  var usage : String = "usage: fold [-bs] [-w width] [file ...]"
  
  struct CommandOptions {
    // Global Flags
    var bflag = false   // Count bytes, not columns
    var sflag = false   // Split on word boundaries
    var width : Int = DEFLINEWIDTH
    
    var args : [String] = CommandLine.arguments
  }

  var options : CommandOptions!
  
  func parseOptions() throws(CmdErr) -> CommandOptions {
    var options = CommandOptions()
    let supportedFlags = "0123456789bsw:"
    let go = BSDGetopt(supportedFlags)
    
    var previousCh: Character? = nil

    theWhile: while let (k, v) = try go.getopt() {
      switch k {
        case "-":
          break theWhile
        case "b":
          options.bflag = true
        case "s":
          options.sflag = true
        case "w":
            if let w = Int(v), w > 0 {
              options.width = w
            } else {
            throw CmdErr(1, "illegal width value")
          }
        case "0"..."9":
          if let prev = previousCh, ("0"..."9").contains(prev) {
            options.width = options.width * 10 + Int(String(k))!
          } else if options.width == DEFLINEWIDTH {
            options.width = Int(String(k))!
          }
        default: throw CmdErr(1)
      }
      previousCh = k
    }
    options.args = go.remaining
    return options
  }
  
  func runCommand() throws(CmdErr) {
    // Collect remaining arguments as files
    let files = options.args
    
    var rval = 0
    
    if files.isEmpty {
      // Read from standard input
      if let input = readStdin() {
        let folded = fold(width: options.width, input: input)
        print(folded, terminator: "")
      }
    } else {
      for file in files {
        // (as in the system fold, "-" is the name of a file, not the standard input)
        do {
          let input = try FilePath(file).readAsString(encoding: .utf8)
//          let input = try String(contentsOfFile: file, encoding: .utf8)
          let folded = fold(width: options.width, input: input)
          print(folded, terminator: "")
        } catch {
          var se = FileDescriptor.standardError
          print("fold: \(file): \(error)", to: &se)
          rval = 1
        }
      }
    }

    throw CmdErr(rval, "")
  }
  
  // ==========================================================
  
  
  /// The column after displaying a character that starts in column `col`.
  func newpos(col: Int, ch: Unicode.Scalar) -> Int {
    var column = col
    if options.bflag {
      // Count bytes, not columns
      column += ch.utf8.count
    } else {
      switch ch {
        case "\u{8}": // Backspace
          if column > 0 {
            column -= 1
          }
        case "\r": // Carriage return
          column = 0
        case "\t": // Tab
          column = (column + 8) & ~7
        default:
          let width = Character(ch).wcwidth
          if width > 0 {
            column += width
          }
      }
    }
    return column
  }
  
  /// Breaks the lines of `input` so that none is wider than `width` columns.
  func fold(width: Int, input: String) -> String {
    var output = ""
    var buf : [Unicode.Scalar] = []     // the line so far
    var col = 0

    func text(_ scalars : ArraySlice<Unicode.Scalar>) -> String {
      String(String.UnicodeScalarView(scalars))
    }

    for ch in input.unicodeScalars {
      if ch == "\n" {
        output += text(buf[...]) + "\n"
        buf.removeAll(keepingCapacity: true)
        col = 0
        continue
      }

      col = newpos(col: col, ch: ch)
      if col > width {
        // With -s, break after the last blank on the line, if there is one
        let space = options.sflag ? buf.lastIndex { $0 == " " || $0 == "\t" } : nil
        if let space {
          let cut = space + 1
          output += text(buf[..<cut]) + "\n"
          buf.removeFirst(cut)
          col = 0
          for c in buf { col = newpos(col: col, ch: c) }
        } else {
          output += text(buf[...]) + "\n"
          buf.removeAll(keepingCapacity: true)
          col = 0
        }
        col = newpos(col: col, ch: ch)
      }
      buf.append(ch)
    }

    // Whatever is left has no newline after it
    if !buf.isEmpty {
      output += text(buf[...])
    }
    return output
  }
  
  // Helper function to read from standard input
  func readStdin() -> String? {
    let inputHandle = FileDescriptor.standardInput
    let data = try? inputHandle.readToEnd()
    return String(decoding: data ?? [], as: UTF8.self)
  }
  
}
