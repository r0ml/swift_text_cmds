
// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2024
// from a file with the following notice:

/*-
  SPDX-License-Identifier: BSD-3-Clause
 
  Copyright (c) 1991, 1993
   The Regents of the University of California.  All rights reserved.
 
  This code is derived from software contributed to Berkeley by
  David Hitz of Auspex Systems, Inc.
 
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
 Differences from the system look:
 - The file is mapped with mmap (MappedFile.swift) and searched through a Span, as the system look does.
 - In a locale with wide characters, text is decoded as UTF-8 (a byte that is not valid UTF-8 is a character of its
   own); in the C locale each byte is a character, as it is for the system look.  The locale is asked with
   ___mb_cur_max(), which still needs an API in CMigration.
 */

import CMigration

// for ___mb_cur_max (whether the locale has characters beyond ASCII)
import Darwin

@main final class look : ShellCommand {

  /// The words of the system: the file that is searched if no file is given
  static let pathWords = "/usr/share/dict/words"

  var usage : String = "usage: look [-df] [-t char] string [file ...]"

  struct CommandOptions {
    var dflag = false          // compare only letters and digits
    var fflag = false          // fold case
    var termchar : UInt32 = 0  // the character that ends the key
    var key : [UInt32] = []
    var files : [String] = []
  }

  var options : CommandOptions!

  func parseOptions() throws(CmdErr) -> CommandOptions {
    var options = CommandOptions()
    let go = BSDGetopt_long("+adft:", [])
    do throws(CmdErr) {
    while let (k, v) = try go.getopt_long() {
      switch k {
        case "a":
          // COMPATIBILITY: do nothing
          break
        case "d": options.dflag = true
        case "f": options.fflag = true
        case "t":
          // (one character: in the C locale, one byte)
          let chars : [UInt32] = look.wide ? v.unicodeScalars.map { $0.value } : v.utf8.map { UInt32($0) }
          if chars.count > 1 {
            errx(2, "invalid termination character")
          }
          options.termchar = chars.first ?? 0
        default:
          throw CmdErr(2)
      }
    }
    } catch {
      // (a bad option is a usage error: 2)
      throw CmdErr(2, error.message)
    }
    var args = go.remaining
    if args.isEmpty { throw CmdErr(2) }
    if args.count == 1 {
      // (with no file, the dictionary is searched, ignoring everything but letters and digits and the case)
      options.dflag = true
      options.fflag = true
    }
    options.key = look.prepkey(args.removeFirst(), options)
    options.files = args.isEmpty ? [look.pathWords] : args
    return options
  }

  // MARK: characters

  /// Whether the locale has characters of more than one byte
  static let wide = Darwin.___mb_cur_max() > 1

  /// The character that is lower case of this one
  private static func lower(_ c : UInt32) -> UInt32 {
    guard let s = Unicode.Scalar(c) else { return c }
    if !wide { return (c >= 0x41 && c <= 0x5a) ? c + 32 : c }
    let m = s.properties.lowercaseMapping.unicodeScalars
    return m.count == 1 ? m.first!.value : c
  }

  /// Whether the character is a letter or digit
  private static func isAlnum(_ c : UInt32) -> Bool {
    guard let s = Unicode.Scalar(c) else { return false }
    if s.isASCII || !wide {
      return (c >= 0x30 && c <= 0x39) || (c >= 0x41 && c <= 0x5a) || (c >= 0x61 && c <= 0x7a)
    }
    return s.properties.isAlphabetic || s.properties.numericType == .decimal
  }

  /// The character of the bytes at `i` (up to `back`) and its length; a byte that is not UTF-8 is a character
  private static func decode(_ b : Span<UInt8>, _ i : Int, _ back : Int) -> (UInt32, Int) {
    let c = b[i]
    if c < 0x80 || !wide { return (UInt32(c), 1) }
    let need = c >= 0xF0 ? 4 : c >= 0xE0 ? 3 : c >= 0xC0 ? 2 : 1
    if need > 1 && i + need <= back {
      var v = UInt32(c) & (need == 2 ? 0x1F : need == 3 ? 0x0F : 0x07)
      for k in 1..<need {
        let x = b[i + k]
        if x & 0xC0 != 0x80 { return (UInt32(c), 1) }
        v = v << 6 | UInt32(x & 0x3F)
      }
      let least : UInt32 = need == 2 ? 0x80 : need == 3 ? 0x800 : 0x10000
      if v >= least, Unicode.Scalar(v) != nil { return (v, need) }
    }
    return (UInt32(c), 1)
  }

  /// The key, as the characters that are compared: folded if -f, with only letters and digits if -d, and ending
  /// with the termination character
  static func prepkey(_ string : String, _ o : CommandOptions) -> [UInt32] {
    var key = [UInt32]()
    // (the characters of the argument: its bytes, in the C locale)
    let chars : [UInt32] = wide ? string.unicodeScalars.map { $0.value } : string.utf8.map { UInt32($0) }
    for sc in chars {
      var ch = sc
      if o.fflag { ch = lower(ch) }
      if !o.dflag || isAlnum(ch) { key.append(ch) }
    }
    if o.termchar != 0, let p = key.firstIndex(of: o.termchar) {
      key.removeSubrange((p + 1)...)
    }
    return key
  }

  // MARK: searching

  private enum Order { case less, equal, greater }

  /// How the key compares with the line that starts at `s`: `.equal` if the key is a prefix of it
  private func compare(_ b : Span<UInt8>, _ start : Int, _ back : Int) -> Order {
    var k = 0
    var s = start
    let key = options.key
    while k < key.count && s < back && b[s] != 10 {
      var (ch, len) = look.decode(b, s, back)
      if options.fflag { ch = look.lower(ch) }
      if options.dflag && !look.isAlnum(ch) {
        // (a character that is not a letter or digit is skipped)
        s += len
        continue
      }
      if key[k] != ch { return key[k] < ch ? .less : .greater }
      k += 1
      s += len
    }
    return k < key.count ? .greater : .equal
  }

  /// The position after the newline that ends the line that `p` is in
  private func skipPastNewline(_ b : Span<UInt8>, _ p : Int, _ back : Int) -> Int {
    var p = p
    while p < back {
      let c = b[p]
      p += 1
      if c == 10 { break }
    }
    return p
  }

  private func binarySearch(_ b : Span<UInt8>, _ front : Int, _ back : Int) -> Int {
    var front = front, back = back
    var p = skipPastNewline(b, front + (back - front) / 2, back)
    // (if the file changes underneath, this doesn't go on for ever)
    while p < back && back > front {
      if compare(b, p, back) == .greater {
        front = p
      } else {
        back = p
      }
      p = skipPastNewline(b, front + (back - front) / 2, back)
    }
    return front
  }

  private func linearSearch(_ b : Span<UInt8>, _ front : Int, _ back : Int) -> Int? {
    var front = front
    while front < back {
      switch compare(b, front, back) {
        case .equal: return front
        case .less: return nil
        case .greater: break
      }
      front = skipPastNewline(b, front, back)
    }
    return nil
  }

  /// Writes the lines that the key begins; false if there are none
  private func lookIn(_ b : Span<UInt8>) -> Bool {
    let back = b.count
    let bs = binarySearch(b, 0, back)
    guard var front = linearSearch(b, bs, back) else { return false }
    var out = [UInt8]()
    while front < back && compare(b, front, back) == .equal {
      while front < back && b[front] != 10 {
        out.append(b[front])
        front += 1
      }
      out.append(10)
      front += 1
    }
    try? FileDescriptor.standardOutput.writeAll(out)
    return true
  }

  func runCommand() throws(CmdErr) {
    var match = 1
    for file in options.files {
      let mapped : MappedFile
      do {
        // (the system look maps the file: that fails for a directory)
        mapped = try MappedFile(forReading: file)
      } catch {
        throw CmdErr(2, "\(file): \(error)")
      }
      if mapped.count == 0 { continue }
      if mapped.withSpan({ lookIn($0) }) { match = 0 }
    }
    if match != 0 { throw CmdErr(1) }
  }
}
