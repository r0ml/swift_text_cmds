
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

// for kqueue and lseek
import Darwin

extension tail {

  // Structure to hold file information
  struct FileInfo {
    let name: String
    var descriptor: FileDescriptor?
    var inode: Int = 0
    var dev_t : Int = 0
    var nlink : Int = 0

    init(_ nm : String) {
      name = nm
      descriptor = try? FileDescriptor(forReading: name)
      if let descriptor {
        if let st = try? descriptor.stat() {
          inode = Int(st.inode.rawValue)
          dev_t = Int(st.deviceID.rawValue)
          nlink = st.linkCount
        } else {
          try? descriptor.close()
          self.descriptor = nil
        }
      }

    }

    init() {
      name = "stdin"
      descriptor = FileDescriptor.standardInput
    }
  }
    
  // Reads and prints file content based on the given style and offset
  func forward(_ fp : FileDescriptor, _ filename : String) throws {
    let regular = fp.isRegularFile
    let off = Int(options.off)

    switch options.style {
      case .FBYTES:
        if off != 0 {
          if off < 0 {
            // (an offset that comes out below zero: from a -b that counts from the start)
            if regular { throw Errno.invalidArgument }
            try drain(fp)
            return
          }
          if regular {
            let size = Int(try fp.seek(offset: 0, from: .end))
            try fp.seek(offset: Int64(min(off, size)), from: .start)
          } else {
            var remaining = off
            while remaining > 0 {
              let k = try fp.readUpToCount(min(remaining, 65536))
              if k.isEmpty { break }
              remaining -= k.count
            }
          }
        }

      case .FLINES:
        if off != 0 {
          // skip lines until the offset-th newline is passed
          var remaining = off
          skipping: while true {
            let k = try fp.readUpToCount(8192)
            if k.isEmpty { return }
            for (i, c) in k.enumerated() where c == UInt8(ascii: "\n") {
              remaining -= 1
              if remaining == 0 {
                emit(k[(i + 1)...])
                break skipping
              }
            }
          }
        }

      case .RBYTES:
        if regular {
          let size = Int(try fp.seek(offset: 0, from: .end))
          try fp.seek(offset: size >= off ? Int64(size - off) : 0, from: .start)
        } else if off == 0 {
          try drain(fp)
          return
        } else {
          emit(try lastBytes(fp, off)[...])
          return
        }

      case .RLINES:
        if regular {
          if off == 0 {
            try fp.seek(offset: 0, from: .end)
          } else {
            try rlines(fp, filename, off)
          }
        } else if off == 0 {
          try drain(fp)
          return
        } else {
          emit(try lastLines(fp, off)[...])
          return
        }

      default:
        break
    }

    // Print file contents from the current position
    try copyRest(fp)
  }

  /// Copies what is left of the file to the standard output
  func copyRest(_ fp : FileDescriptor) throws {
    while true {
      let k = try fp.readUpToCount(65536)
      if k.isEmpty { break }
      emit(k[...])
    }
  }

  /// Reads (and discards) what is left of the input
  func drain(_ fp : FileDescriptor) throws {
    while !(try fp.readUpToCount(65536)).isEmpty { }
  }

  // Positions a regular file at the start of its last `wanted` lines
  func rlines(_ fp: FileDescriptor, _ filename: String, _ wanted : Int) throws {
    /*
     * Using mmap on network filesystems can frequently lead
     * to distress, and even on local file systems other processes
     * truncating the file can also lead to upset.
     *
     * We scan the file from back to front, counting newlines until we
     * reach the desired number.  For our purposes, a newline marks
     * the beginning of the line it precedes, not the end of the line
     * it follows; we don't check the last character of the file.  If
     * we don't find the number of newline characters that we want, we
     * just print the whole file.
     */

    let size = Int(try fp.seek(offset: 0, from: .end))
    guard size > 0 else { return }

    do {
      try fp.lock(exclusive: false)
    } catch {
      throw CmdErr(1, "failed to lock file \(filename)")
    }
    defer { try? fp.unlock() }

    let blksize = 8192
    var found = 0
    var start = 0
    var end = size - 1       // the last character is not examined
    search: while end > 0 {
      let begin = max(0, end - blksize)
      try fp.seek(offset: Int64(begin), from: .start)
      let buf = try fp.readUpToCount(end - begin)
      guard buf.count == end - begin else {
        throw CmdErr(1, "short read")
      }
      for i in stride(from: buf.count - 1, through: 0, by: -1) where buf[i] == UInt8(ascii: "\n") {
        found += 1
        if found == wanted {
          start = begin + i + 1
          break search
        }
      }
      end = begin
    }
    try fp.seek(offset: Int64(start), from: .start)
  }

  func show(_ fp : FileDescriptor) async throws -> Bool {

    while true {
      let dd = try fp.readUpToCount(8192)
      // FIXME: put me back -- the filename changed
      /*      if (last != file) {
       if (vflag || (qflag == 0 && no_files > 1))
       printfn(file->file_name, 1);
       last = file;
       }
       */
      if dd.count == 0 { break }
      emit(dd[...])
    }
    // FIXME: if there is a file error, remove it from the list -- but keep the place in case it starts working again
//    fsync(FileDescriptor.standardOutput.rawValue)
    return true
  }

  
  
  
  
  enum Action {
    case USE_SLEEP
    case USE_KQUEUE
    case ADD_EVENTS
  }
  
  func set_events(_ files : [FileInfo], _ options : CommandOptions) throws(CmdErr) -> (Int32, [kevent]) {
    var ts = timespec(tv_sec: 0, tv_nsec: 0)

    var evs : [kevent] = []
    
    action = Action.USE_KQUEUE
    for (n, fi) in files.enumerated() {
      guard let fp = fi.descriptor else { continue }
      if let fsm = try? FileSystemMetadata(for: fp), !fsm.flags.contains(.LOCAL) {
        action = .USE_SLEEP;
        return (-1, [])
      }

      if (options.Fflag && fp != FileDescriptor.standardInput) {
        var ev = kevent(ident: UInt(fp.rawValue), filter: Int16(EVFILT_VNODE),
                        flags: UInt16(EV_ADD | EV_ENABLE | EV_CLEAR),
                        fflags: UInt32(NOTE_DELETE | NOTE_RENAME),
                        data: 0,
                        udata: nil)
        evs.append(ev)
      }
      var ev = kevent(ident: UInt(fp.rawValue),
                      filter: Int16(EVFILT_READ),
                      flags: UInt16(EV_ADD | EV_ENABLE | EV_CLEAR),
                      fflags: 0,
                      data: 0,
                      udata: nil)
      evs.append(ev)
    }

    let kq = kqueue()
    guard kq >= 0 else { throw CmdErr(1, "kqueue error")  }

    if (kevent(kq, evs, Int32(evs.count), nil, 0, &ts) < 0) {
      action = .USE_SLEEP;
    }
    return (kq, evs)
  }
  
  
  // Displays the file content and handles event-driven following (`-f` flag)
  func follow(_ files: inout [FileInfo]) async throws {

    var active = false
    
    for fi in files {
      guard fi.descriptor != nil else { continue }
      active = true
      
      if options.vflag || (!options.qflag && files.count > 1) {
        printfn(fi.name, false)
      }
      
      try forward(fi.descriptor!, fi.name)
    }
    
    if (!options.Fflag && !active) { return }
    
    // Now we implement the "follow" event
    // This could be modernized in Swift by using DispatchSource
    // for now, will simply port the existing kqueue
    // implementation
    
    var lastFile = files.last
    
    var (kq, keventList) = try set_events(files, options)

    var ts = timespec(tv_sec: 1, tv_nsec: 0)
    
    var ev_change = false
    while true {
      ev_change = false
      if options.Fflag {

// FIXME: here is where I open the file if it was missing
        for (i, fi ) in files.enumerated() {
          if fi.descriptor == nil {
            let fo = FileInfo(fi.name)
            if fo.descriptor != nil {
              ev_change = true
              files[i] = fo
            }
              continue
            }
          if fi.descriptor == FileDescriptor.standardInput {
            continue
          }

          let ftmp = FileInfo(fi.name)

          /*
          // FIXME: check to see if the error was ENOENT
           // FIXME: there are also checks here to see if the file
           // is regular
          let ftmp = try? FileDescriptor(forReading: nam)
          var sb2 = stat()
          if let ftmp, fstat(ftmp.rawValue, &sb2) == -1 {
//            if (errno != ENOENT) {
//              ierr(file->file_name);
//            }
              show(file)
              if (file->fp != NULL) {
                fclose(file->fp);
                file->fp = NULL;
              }
              try? ftmp.close()

              ev_change = true
              continue
            }
*/
          if ftmp.inode != fi.inode ||
              ftmp.dev_t != fi.dev_t ||
              ftmp.nlink == 0 {
            if let fp = fi.descriptor {
              try? await show(fp)
            }
                try? fi.descriptor?.close()
                files[i] = ftmp
                ev_change = true
            } else {
              try? ftmp.descriptor?.close()
            }


        }
      }
      
      for fi in files {
        // here there is code which will detect when a file
        // gets created when it wasn't there at the beginning
        
        guard let fp = fi.descriptor else {continue}
        if try await !show(fp) {
          ev_change = true
        }
      }
      
      if (ev_change) {
        (kq, keventList) = try set_events(files, options)
      }
      
      switch action {
        case .USE_KQUEUE:
          ts.tv_sec = 1
          ts.tv_nsec = 0
          var n : Int32 = 0
          repeat {
            withUnsafeMutablePointer(to: &ts) {
              n = kevent(Int32(kq), nil, Int32(0), &keventList, 1, options.Fflag ? $0 : nil)
            }
          } while n < 0
          if n == 0 {
            break // timeout
          } else if keventList[0].filter == EVFILT_READ && keventList[0].data < 0 {
            // file shrank, reposition to end
            if lseek(Int32(keventList[0].ident), 0, SEEK_END) == -1 {
//              ierr(fn)
              // what file name to use here?
              print("what file name to use here?")
            }
          }
          
        case .USE_SLEEP:
          try await Task.sleep(for: .milliseconds(250))
        case .ADD_EVENTS:
          fatalError("action ADD_EVENTS not implemented")
      }
    }
  }
  
  // Helper function to round up to block size
  func roundup(_ num: Int, _ multiple: Int) -> Int {
    return (num + multiple - 1) / multiple * multiple
  }
}
