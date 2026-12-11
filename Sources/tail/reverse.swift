
// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2025 using an LLM
// from a file with the following notice:

/*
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

import CMigration

extension tail {

  /*
   * reverse -- display input in reverse order by line.
   *
   * There are six separate cases for this -- regular and non-regular
   * files by bytes, lines or the whole file.
   *
   * BYTES  display N bytes
   *  REG  read the file and display the lines
   *  NOREG  keep the last N bytes of the input
   *
   * LINES  display N lines
   *  REG  read the file and display the lines
   *  NOREG  keep the last N lines of the input
   *
   * FILE    display the entire file
   *  REG  read the file and display the lines
   *  NOREG  read the input and display the lines
   */
  func reverse(_ fp : FileDescriptor, _ fn : String) throws {
    if (options.style != .REVERSE && options.off == 0) {
      return;
    }

    if fp.isRegularFile {
      try r_reg(fp, fn, options)
    }  else {
      let off = Int(options.off)
      if off < 0 {
        // (a -b from the start comes out below zero)
        throw CmdErr(1, "failed to allocate memory: Cannot allocate memory")
      }
      switch options.style {
        case .FBYTES, .RBYTES:
          var (k, total) = try lastBytesAndTotal(fp, off)
          if total < off {
            // as in the system tail, when the input is shorter than the byte count the first line is lost
            if let nl = k.firstIndex(of: UInt8(ascii: "\n")) {
              k = Array(k[(nl + 1)...])
            } else {
              k = []
            }
          }
          reverseArray(k, .REVERSE, 0)
        case .FLINES, .RLINES:
          let k = try lastLines(fp, off)
          reverseArray(k, .REVERSE, 0)
        case .REVERSE:
          try r_buf(fp, fn)
        default:
          break
      }
    }
  }

  /*
   * r_reg -- display a regular file in reverse order by line.
   */
  func r_reg(_ fp : FileDescriptor, _ fn : String, _ options : CommandOptions) throws {
    // (the file is mapped, as the system tail does; it is read if it can't be)
    if let mapped = try? MappedFile(descriptor: fp) {
      if mapped.count == 0 { return }
      mapped.withSpan { reverseLines($0, options.style, Int(options.off)) }
      return
    }
    let size = Int(try fp.seek(offset: 0, from: .end))
    if size == 0 { return }
    try fp.seek(offset: 0, from: .start)
    var data = [UInt8]()
    data.reserveCapacity(size)
    while true {
      let k = try fp.readUpToCount(65536)
      if k.isEmpty { break }
      data.append(contentsOf: k)
    }
    reverseArray(data, options.style, Int(options.off))
  }

  /// Prints the lines of an array in reverse order (see `reverseLines`)
  func reverseArray(_ data : [UInt8], _ style : STYLE, _ off : Int) {
    data.withUnsafeBufferPointer { reverseLines(Span(_unsafeElements: $0), style, off) }
  }

  /// Prints the lines of `data` in reverse order (each with the newline that ends it).  For the styles that limit
  /// the output, `off` is the number of bytes or lines to show: as it is in the original, a line of which only the
  /// end is wanted is shown as far as it goes.
  func reverseLines(_ data : Span<UInt8>, _ style : STYLE, _ off : Int) {
    if data.isEmpty { return }
    var off = off
    /*
     * Last char is special, ignore whether newline or not.  Note that
     * size == 0 is dealt with above, and size == 1 sets curoff to -1.
     */
    var curoff = data.count - 2
    var lineend = data.count

    while curoff >= 0 {
      var i = curoff
      while i >= 0 {
        if style == .RBYTES {
          off -= 1
          if off == 0 { break }
        }
        if data[i] == UInt8(ascii: "\n") { break }
        i -= 1
      }
      /* `i' is either the offset of a '\n', or -1. */
      curoff = i
      if i < 0 { continue }

      /* Print the line and update offsets. */
      emit(data.extracting((curoff + 1)..<lineend))
      lineend = curoff + 1
      curoff -= 1

      if style == .RLINES {
        off -= 1
      }

      if off == 0 && style != .REVERSE {
        /* Avoid printing anything below. */
        curoff = 0
        break
      }
    }
    if curoff < 0 {
      emit(data.extracting(0..<lineend))
    }
  }

  /*
   * r_buf -- display a non-regular file in reverse order by line.
   *
   * The whole input is read and then displayed in reverse order.
   */
  func r_buf(_ fp: FileDescriptor, _ filename: String) throws {
    var data = [UInt8]()
    while true {
      let k = try fp.readUpToCount(65536)
      if k.isEmpty { break }
      data.append(contentsOf: k)
    }
    // (the system tail shows nothing for an input of a single character)
    if data.count == 1 { return }
    reverseArray(data, .REVERSE, 0)
  }
}
