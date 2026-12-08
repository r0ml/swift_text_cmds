// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2024
// from a file with the following notice:

/*-
  SPDX-License-Identifier: BSD-4-Clause

  Copyright (c) 1991 Keith Muller.
  Copyright (c) 1993
   The Regents of the University of California.  All rights reserved.

  This code is derived from software contributed to Berkeley by
  Keith Muller of the University of California, San Diego.

  Redistribution and use in source and binary forms, with or without
  modification, are permitted provided that the following conditions
  are met:
  1. Redistributions of source code must retain the above copyright
     notice, this list of conditions and the following disclaimer.
  2. Redistributions in binary form must reproduce the above copyright
     notice, this list of conditions and the following disclaimer in the
     documentation and/or other materials provided with the distribution.
  3. All advertising materials mentioning features or use of this software
     must display the following acknowledgement:
   This product includes software developed by the University of
   California, Berkeley and its contributors.
  4. Neither the name of the University nor the names of its contributors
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

extension pr {
  // Print files with only one column of output
  func onecol(_ options: CommandOptions) async throws(CmdErr) {
    var opts = options
    while let inf = nxtfile(&opts, dt: false) {
      defer { if inf != FileDescriptor.standardInput { try? inf.close() } }

      var ff = inf.bytes.lines.makeAsyncIterator()

      var eof = false
      var pagecnt = 1
      var lncnt = 0

      if opts.pgnm != 0 {
        // skip to specified page
        if try await inskip(&ff, opts.pgnm, opts.lines) {
          continue
        }
        pagecnt = opts.pgnm
      }

      // loop by page
      while !eof {
        await ttypause(pagecnt, options: opts)

        var pg = [String]()

        // loop by line
        for _ in 0 ..< options.lines {
          // The original code reads a line in in chunks if it is too large to fit in the buffer.
          // This version assumes a line will fit in memory
          do {
            guard let raw = try await ff.next() else { eof = true; break }
            let lbuf = expandInput(raw, options: opts)
            // a single column is not padded or cut to a column width: only the line number is added
            var lin = ""
            if opts.nmwd != 0 {
              lncnt += 1
              lin = addnum(opts.nmwd, lncnt) + String(opts.nmchar)
            }
            pg.append(lin + lbuf)
          } catch {
            eof = true
            break
          }
        }

        try printPage(&pagecnt, pg, options: opts)
      }
    }
  }
}
