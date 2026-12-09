// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2024
// from a file with the following notice:

/*-
  SPDX-License-Identifier: BSD-3-Clause
 
  Copyright (c) 1980, 1993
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
 Differences from the system expand:
 - Input is read as UTF-8 characters, and columns are counted in characters (by the width of the character), where
   the system expand, in the C locale, counts the bytes of a multibyte character: the spaces written after non-ASCII
   text are different in the C locale (the test width_in_characters is a known issue); in a UTF-8 locale they are the same.
 - A byte that is not valid UTF-8 is replaced by U+FFFD; the system expand, in the C locale, passes it through, and in a UTF-8
   locale reports `Illegal byte sequence` and goes on to the next file (the test invalid_utf8 is a known issue).
 */

import CMigration

let SILLY: Int = Int.max // Represents a value that should never be a genuine line length
let MAX_TABSTOPS = 100    // Maximum number of tab stops

@main final class expand : ShellCommand {
  
  var usage : String = "usage: expand [-t tablist] [file ...]"
  
  struct CommandOptions {
    var nstops: Int = 0
    var tabstops: [Int] = Array(repeating: 0, count: MAX_TABSTOPS)
    
    var args : [String] = CommandLine.arguments
  }

  var options : CommandOptions!

  func parseOptions() throws(CmdErr) -> CommandOptions {
    var options = CommandOptions()
    let supportedFlags = "0123456789t:"
    let go = BSDGetopt(supportedFlags)
    
    
    var digits = ""
    while let (k, v) = try go.getopt() {
      switch k {
        case "t":
          try getstops(cp: v, &options)
        case "0", "1", "2", "3", "4", "5", "6", "7", "8", "9":
          // -N is a shorthand for -t N; adjacent digits form a single number
          digits.append(k)
        case "?": fallthrough
        default: throw CmdErr(1)
      }
    }
    if !digits.isEmpty {
      try getstops(cp: digits, &options)
    }
    options.args = go.remaining
    return options
  }
  
  func runCommand() throws(CmdErr) {

    var rval : Int32 = 0

    if !options.args.isEmpty {
      for file in options.args {
        do {
          // (as in the system expand, "-" is the name of a file, not the standard input)
          let fileHandle = try FileDescriptor(forReading: file)
          try processInput(fileHandle: fileHandle, curfile: file)
          try fileHandle.close()
        } catch {
          warnx("\(file): \(error)")
          rval = 1
        }
      }
    } else {
      do {
        // No files provided, read from standard input
        try processInput(fileHandle: FileDescriptor.standardInput, curfile: "stdin")
      } catch {
        warnx("stdin: \(error)")
        rval = 1
      }
    }

    if rval != 0 { throw CmdErr(Int(rval), "") }
  }
  
  
  /// Parses the tab stops from a given string.
  /// - Parameter cp: A string containing comma or space-separated tab stop numbers.
  // FIXME: can I do this without passing CommandOptions around?
  func getstops(cp: String, _ options : inout CommandOptions) throws(CmdErr) {
    var currentIndex = cp.startIndex
    options.nstops = 0
    
    while currentIndex < cp.endIndex {
      // Skip any leading whitespace or commas
      while currentIndex < cp.endIndex && (cp[currentIndex].isWhitespace || cp[currentIndex] == ",") {
        currentIndex = cp.index(after: currentIndex)
      }
      
      // Parse the number
      var numberString = ""
      while currentIndex < cp.endIndex && cp[currentIndex].isNumber {
        numberString.append(cp[currentIndex])
        currentIndex = cp.index(after: currentIndex)
      }
      
      if numberString.isEmpty {
        errx(1, "bad tab stop spec")
      }
      
      if let number = Int(numberString), number > 0 {
        if options.nstops > 0 && number <= options.tabstops[options.nstops - 1] {
          errx(1, "bad tab stop spec")
        }
        if options.nstops >= MAX_TABSTOPS {
          errx(1, "too many tab stops")
        }
        options.tabstops[options.nstops] = number
        options.nstops += 1
      } else {
        errx(1, "bad tab stop spec")
      }
      
      // After a number, expect a comma or whitespace or end of string
      if currentIndex < cp.endIndex && cp[currentIndex] != "," && !cp[currentIndex].isWhitespace {
        errx(1, "bad tab stop spec")
      }
    }
    // (a list with no stops in it is no list)
    if options.nstops == 0 {
      errx(1, "bad tab stop spec")
    }
  }
  
  /// Writes a message to stderr.
  /// - Parameter message: The message to write.
  func warn(_ message: String) {
    FileDescriptor.standardError.write("\(message)\n")
  }
  

  
  /// Processes input from a given file handle.
  /// - Parameters:
  ///   - fileHandle: The file handle to read from.
  ///   - curfile: The current file name being processed.
  func processInput(fileHandle: FileDescriptor, curfile: String) throws {
    var column = 0
    
    // Read data in chunks
    var pending : [UInt8] = []   // the start of a character that is cut short by the end of a chunk
    while true {
      var data = pending
      let more = try fileHandle.readUpToCount(4096)
      data.append(contentsOf: more)
      pending = []
      if more.count == 0 && data.isEmpty { break }
      if more.count > 0 {
        let keep = incompleteTail(data)
        if keep > 0 {
          pending = Array(data.suffix(keep))
          data.removeLast(keep)
        }
      }
      
      // Convert data to a string using the current locale's encoding
      let string = String(decoding: data, as: UTF8.self)
      //else {
      //  warn("Warning: Could not decode data from \(curfile)")
      //  exit(EXIT_FAILURE)
      // }
      
      // Iterate over each Unicode scalar in the string (a Character can be several: a carriage return with the
      // newline after it is one)
      for sc in string.unicodeScalars {
        let wc = Character(sc)

        switch wc {
          case "\t":
            if options.nstops == 0 {
              // Default tab stops every 8 columns
              let nextTab = ((column / 8) + 1) * 8
              let spacesToAdd = nextTab - column
              for _ in 0..<spacesToAdd {
                print(" ", terminator: "")
                column += 1
              }
            } else if options.nstops == 1 {
              // Single tab stop
              // always at least one space, up to the next multiple of the tab stop
              let tabStop = options.tabstops[0]
              repeat {
                print(" ", terminator: "")
                column += 1
              } while column % tabStop != 0
            } else {
              // Multiple tab stops
              var n: Int = 0
              while n < options.nstops && options.tabstops[n] <= column {
                n += 1
              }
              if n == options.nstops {
                print(" ", terminator: "")
                column += 1
              } else {
                let tabStop = options.tabstops[n]
                while column < tabStop {
                  print(" ", terminator: "")
                  column += 1
                }
              }
            }
            
          case "\u{08}":
            if column > 0 {
              column -= 1
            }
            print("\u{08}", terminator: "")
            
          case "\n":
            print("\n", terminator: "")
            column = 0
            
          default:
            print(wc, terminator: "")
            let width = wc.wcwidth
            if width > 0 {
              column += width
            }
        }
      }
    }
  }
  
}

/// The number of bytes at the end of the data that are the start of a UTF-8 character that is not all there
func incompleteTail(_ d : [UInt8]) -> Int {
  var back = 0
  var i = d.count - 1
  while i >= 0 && back < 4 {
    let b = d[i]
    back += 1
    if b & 0xC0 == 0x80 {          // a continuation byte: look further back for the start
      i -= 1
      continue
    }
    let need = b >= 0xF0 ? 4 : b >= 0xE0 ? 3 : b >= 0xC0 ? 2 : 1
    return need > back ? back : 0
  }
  return 0
}
