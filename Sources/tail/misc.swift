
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

  /// Reports an error for a file, and goes on (the exit status will say there was one)
  func ierr(_ filename: String, _ error : any Error) {
    warnx("\(filename): \(error)")
    rval = 1
  }

  /// Writes bytes to the standard output
  func emit(_ bytes : ArraySlice<UInt8>) {
    try? FileDescriptor.standardOutput.writeAll(Array(bytes))
  }

  /// Writes bytes (that may be in a mapped file) to the standard output
  func emit(_ bytes : Span<UInt8>) {
    bytes.withUnsafeBufferPointer { b in
      try? FileDescriptor.standardOutput.writeAll(UnsafeRawBufferPointer(b))
    }
  }

  /// Prints a file name as a header; `newline` is whether there is something before it
  func printfn(_ filename: String, _ newline: Bool) {
    emit(Array(((newline ? "\n" : "") + "==> \(filename) <==\n").utf8)[...])
  }
}
