// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2025
// from a file containing the following notice:

/*-
  SPDX-License-Identifier: BSD-2-Clause-FreeBSD
 
  Copyright (c) 1999 James Howard and Dag-Erling Coïdan Smørgrav
  Copyright (C) 2008-2010 Gabor Kovesdan <gabor@FreeBSD.org>
  Copyright (C) 2010 Dimitry Andric <dimitry@andric.com>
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

import CMigration
import Darwin
import ArchiveKit


let MAXBUFSIZE = 32 * 1024

enum FILE {
  case STDIO
  /// --mmap: a regular file is mapped and its lines are cut from the mapping
  case MMAP
  case GZIP
  case BZIP
  case XZ
  case LZMA
}

class file {
  var fd : FileDescriptor
  var binary : Bool = false
  /// The first block has a NUL byte (whether or not -a says to treat it as text): the file has no locale
  var hasNul : Bool = false
  
  var buffer = [UInt8]()
  var bufrange : Range<Int> = 0..<0
  
  var name : String
  
  var behave : FILE = .STDIO

  var MAXBUFSIZ : Int { (32 * 1024) }
  var LNBUFBUMP : Int { 80 }
  
  /// The reader of a compressed file (gzip, bzip2, xz or lzma): libarchive, with its "raw" format, which has the one stream
  /// that the file holds
  private var archive : OpaquePointer?

  /// The compressed file has no data at all
  private var archiveEmpty = false

  /// The file, when it is mapped (--mmap), and the place of the next line in it
  private var mapped : MappedFile?
  private var mapPos = 0

  private func grep_refill() -> Bool {
    buffer = Array(buffer[bufrange])
    bufrange = 0..<0

    switch behave {
      case .GZIP, .BZIP, .XZ, .LZMA:
        guard let archive, !archiveEmpty else { return true }
        var chunk = [UInt8](repeating: 0, count: MAXBUFSIZ)
        let nr = chunk.withUnsafeMutableBytes { archive_read_data(archive, $0.baseAddress, MAXBUFSIZ) }
        if nr > 0 {
          buffer.append(contentsOf: chunk[..<nr])
          bufrange = 0..<buffer.count
        } else if nr < 0 {
          warn("read error \(name): \(String(cString: archive_error_string(archive)))")
          return false
        }
        return true

      default:
        do {
          let b = try fd.readUpToCount(MAXBUFSIZ)
          buffer.append(contentsOf: b)
          bufrange = 0..<buffer.count
          return true
        } catch {
          return false
        }
    }
  }

  func grep_fgetln(_ pc : inout grepDoer.parsec, _ options : grep.CommandOptions) -> String? {
    
    // A mapped file: the line is cut from the mapping
    var mappedLine : [UInt8]?
    if let mapped {
      if mapPos >= mapped.count {
        pc.ln.dat = ""
        return ""
      }
      let eol = options.fileeol.asciiValue!
      let start = mapPos
      let end = mapped.withSpan { (b : Span<UInt8>) -> Int in
        var i = start
        while i < b.count && b[i] != eol { i += 1 }
        return i < b.count ? i + 1 : i
      }
      mappedLine = mapped.withSpan { (b : Span<UInt8>) -> [UInt8] in
        var line = [UInt8]()
        line.reserveCapacity(end - start)
        for i in start..<end { line.append(b[i]) }
        return line
      }
      mapPos = end
    }

    // Fill the buffer, if necessary
    if mappedLine == nil && bufrange.count == 0 && !grep_refill() {
      pc.ln.dat = ""
      return nil
    }
    
    if mappedLine == nil && bufrange.count == 0 {
      // Return zero length to indicate EOF
      pc.ln.dat = ""
      return ""
    }
    
    // Look for a newline in the remaining part of the buffer
    let fileeold = [options.fileeol.asciiValue!]
    let str : ArraySlice<UInt8>
    
    
    // (a line that is not all in the buffer: read more, and look again)
    var more = mappedLine == nil
    while more, buffer.firstIndex(of: fileeold, in: bufrange) == nil {
      let had = bufrange.count
      if !grep_refill() { more = false; break }
      more = bufrange.count > had
    }

    if let mappedLine {
      str = mappedLine[...]
    } else if let tt = buffer.firstIndex(of: fileeold, in: bufrange) {
      str = buffer[bufrange.startIndex...tt]
      bufrange = tt + fileeold.count ..< bufrange.upperBound
    } else {
      str = buffer[bufrange.startIndex...]
      bufrange = bufrange.upperBound..<bufrange.upperBound
    }
    
    // A line is text in UTF-8 in a locale that has wide characters, if it is valid.  Otherwise (the C locale, or bytes that
    // are not UTF-8) each byte is a character (Latin-1), and the line is written out as the bytes that it was read from.
    // (a binary file has no locale: its bytes are characters)
    if !hasNul, Darwin.___mb_cur_max() > 1, let ss = String(validating: str, as: UTF8.self) {
      pc.ln.latin1 = false
      pc.ln.dat = ss
      return ss
    }
    let ss = String(String.UnicodeScalarView(str.map { Unicode.Scalar($0) }))
    pc.ln.latin1 = true
    pc.ln.dat = ss
    return ss
  }
  
  
  /// Opens a file for processing.
  init?(_ path : String?, _ behav : FILE, _ fileeol : Character, _ binbehav : grep.BINFILE) {
    self.behave = behav

    if let path {
      name = path
      do {
        fd = try FileDescriptor(forReading: path)
      } catch {
        return nil
      }
    } else {
      name = "stdin"
      // Processing stdin implies --line-buffered.
      // FIXME: is line buffering supported?
//      options.lbflag = true
      fd = FileDescriptor.standardInput
    }
    
    // --mmap: a regular file is mapped (and anything else is read)
    if behave == .MMAP {
      if let m = try? MappedFile(descriptor: fd), m.count > 0 {
        mapped = m
      } else {
        behave = .STDIO
      }
    }

    var wasBzip = false
    switch behave {
      case .GZIP, .BZIP, .XZ, .LZMA:
        guard let a = archive_read_new() else {
          try? fd.close()
          return nil
        }
        switch behave {
          case .GZIP: archive_read_support_filter_gzip(a)
          case .BZIP: archive_read_support_filter_bzip2(a)
          case .XZ: archive_read_support_filter_xz(a)
          default: archive_read_support_filter_lzma(a)
        }
        archive_read_support_format_raw(a)
        var entry : OpaquePointer?
        var compressed = false
        let opened = archive_read_open_fd(a, fd.rawValue, 64 * 1024)
        if opened != ARCHIVE_OK {
          // (nothing to read at all is an empty file)
          archiveEmpty = true
        }
        if opened == ARCHIVE_OK {
          let h = archive_read_next_header(a, &entry)
          if h == ARCHIVE_EOF {
            archiveEmpty = true
          } else if h < ARCHIVE_WARN {
            // (the "raw" format does not recognize an input that has no data: that is an empty file)
            if archive_errno(a) == 0 || String(cString: archive_error_string(a)).hasPrefix("Unrecognized archive format") {
              archiveEmpty = true
            } else {
              warn("read error \(name): \(String(cString: archive_error_string(a)))")
              archive_read_free(a)
              try? fd.close()
              return nil
            }
          }
        }
        compressed = archive_filter_count(a) > 0 && archive_filter_code(a, 0) != Int32(ARCHIVE_FILTER_NONE)
        self.archive = a
        if !compressed {
          switch behave {
            case .XZ, .LZMA:
              // not compressed: the system grep fails, with an error that has no errno
              errno = 0
              archive_read_free(a)
              try? fd.close()
              return nil
            case .BZIP:
              // Not bzip2 data.  The system grep goes back to the start of the file to read it as it is: that fails for a
              // pipe, and an empty file is an error for it (with no errno).
              wasBzip = true
              if (try? fd.stat())?.type != .regular {
                errno = ESPIPE
                archive_read_free(a)
                try? fd.close()
                return nil
              }
            default:
              break
          }
        }
      default:
        break
    }

    if let mapped {
      // (the first block is what is looked at for a NUL)
      hasNul = mapped.withSpan { (b : Span<UInt8>) -> Bool in
        var i = 0
        while i < min(b.count, MAXBUFSIZ) { if b[i] == 0 { return true }; i += 1 }
        return false
      }
      if binbehav != .TEXT && fileeol != "\0" && hasNul { self.binary = true }
      return
    }

    /// Fill read buffer, also catches errors early
    if !grep_refill() {
      try? fd.close()
      return nil
    }

    // (an empty file is not bzip2 data: the system grep fails, with an error that has no errno)
    if wasBzip && buffer.isEmpty {
      errno = 0
      try? fd.close()
      return nil
    }

    hasNul = buffer.contains(0)
    /// Check for binary stuff, if necessary
    if binbehav != .TEXT && fileeol != "\0" && buffer.contains(0) {
      self.binary = true
    }
  }

   /// Closes a file
  func grep_close() {
    /* Reset read buffer and line buffer */
    buffer = [UInt8]()
    bufrange = 0..<0
    mapped = nil
    if let archive { archive_read_free(archive); self.archive = nil }
    try? fd.close()
  }

  
}


