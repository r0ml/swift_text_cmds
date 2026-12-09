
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
   * bytes -- read bytes to an offset from the end and display.
   *
   * The last `off` bytes of the input.  (A wrap-around buffer, in effect: what comes before the last `off` bytes
   * is dropped as it is read.)
   */
  func lastBytes(_ fp: FileDescriptor, _ off : Int) throws -> [UInt8] {
    try lastBytesAndTotal(fp, off).0
  }

  /// The last `off` bytes, and how many bytes were read in all
  func lastBytesAndTotal(_ fp: FileDescriptor, _ off : Int) throws -> ([UInt8], Int) {
    var buffer = [UInt8]()
    var total = 0
    while true {
      let k = try fp.readUpToCount(65536)
      if k.isEmpty { break }
      total += k.count
      buffer.append(contentsOf: k)
      if buffer.count > 2 * off { buffer = Array(buffer.suffix(off)) }
    }
    return (Array(buffer.suffix(off)), total)
  }

  /*
   * lines -- read lines to an offset from the end and display.
   *
   * The last `off` lines of the input, each with its newline (the last line may not have one).
   */
  func lastLines(_ fp : FileDescriptor, _ off : Int) throws -> [UInt8] {
    var ring = [[UInt8]]()
    var current = [UInt8]()
    while true {
      let k = try fp.readUpToCount(65536)
      if k.isEmpty { break }
      for c in k {
        current.append(c)
        if c == UInt8(ascii: "\n") {
          ring.append(current)
          current.removeAll(keepingCapacity: true)
          if ring.count > 2 * off { ring.removeFirst(ring.count - off) }
        }
      }
    }
    if !current.isEmpty { ring.append(current) }
    return Array(ring.suffix(off).joined())
  }
}
