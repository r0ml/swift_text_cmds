
// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2024
// from a file with the following notice:

/*
  Copyright (c) 1980, 1987, 1991, 1993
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
 Differences from the system wc: none known in the counts (checked, in the C and en_US.UTF-8 locales, with valid and
 invalid UTF-8, an incomplete character at the end of the input, NULs and the white space of Unicode).
 - The command still uses libxo (xo_emit and the like, with the C standard output and error), `errno` for the warnings, and
   ___mb_cur_max() to ask the locale; the last needs an API in CMigration, the first two are libxo's way of working.
 - What a multibyte character is (-m) is decoded here (as UTF-8) rather than by mbrtowc, and what white space is (-w)
   is Swift's rather than iswspace's: in the C locale only the ASCII characters count.
 */

import CMigration

// FIXME: ios cannot resolve libxo
import libxo
// import Synchronization

// import stdlib_h

@main final class wc : ShellCommand {

  var usage : String = "usage: wc [-Lclmw] [file ...]"
  
  struct CommandOptions {
    var doline = false
    var doword = false
    var dochar = false
    var domulti = false
    var dolongline = false
    var stderr_handle : OpaquePointer? = nil
    var stdout_handle : OpaquePointer? = nil
    var args : [String] = CommandLine.arguments
  }

  var options : CommandOptions!

  func parseOptions() throws(CmdErr) -> CommandOptions {
    var options = CommandOptions()
    let supportedFlags = "clmwL"
    
    let argv = CommandLine.unsafeArgv
    var argc = CommandLine.argc
    argc = xo_parse_args(argc, argv)
    if argc < 0 {
      throw CmdErr(1)
    }
    
    let jj = (1..<argc).map { String(cString: argv[Int($0)]!) }
    let go = BSDGetopt(supportedFlags, args: ArraySlice(jj) )
    
    while let (k, _) = try go.getopt() {
      switch k {
        case "l": options.doline = true
        case "w": options.doword = true
        case "c": options.dochar = true
          options.domulti = false
        case "L": options.dolongline = true
        case "m": options.domulti = true
          options.dochar = false
        case "?": fallthrough
        default: throw CmdErr(1)
      }
    }
    options.args = go.remaining
    
    if (!(options.doline || options.doword || options.dochar || options.domulti || options.dolongline)) {
      options.doline = true
      options.doword = true
      options.dochar = true
      options.stderr_handle = xo_create_to_file(stderr, xo_style_t(XO_STYLE_TEXT), 0)
      options.stdout_handle = xo_create_to_file(stdout, xo_style_t(XO_STYLE_TEXT), 0)
    }
    
    return options
  }
  
  
  func runCommand() throws(CmdErr) {
    Signal.information.install(.handler(siginfo_handler))
    xo_open_container("wc")
    xo_open_list("file")
    
    var errors = 0
    var total = 0
    if options.args.count == 0 {
      xo_open_instance("file")
      if cnt(xfile: nil) {
        errors += 1
      }
      xo_close_instance("file")
    } else {
      for a in options.args {
        xo_open_instance("file")
        if cnt(xfile: a) {
          errors += 1
        }
        xo_close_instance("file")
        total += 1
      }
    }
    
    xo_close_list("file")
    
    if total > 1 {
      xo_open_container("total")
      show_cnt(file: "total", linect: tlinect, wordct: twordct, charct: tcharct, llct: tlongline)
      xo_close_container("total")
    }
    
    xo_close_container("wc")
    if xo_finish() < 0 {
      throw CmdErr( 1, "stdout")
    }
    if errors != 0 { throw CmdErr(1) }
  }
  
  func show_cnt(file : String, linect : UInt, wordct : UInt, charct : UInt, llct : UInt) {
    var xop : OpaquePointer?
    
    if !(siginfo != 0) {
      xop = nil
    } else {
      xop = options.stderr_handle!
      siginfo = 0
    }

    if options.doline {
      xo_emit_hv(xop, " {:lines/%7ju/%ju}", linect);
    }
    if options.doword {
      xo_emit_hv(xop, " {:words/%7ju/%ju}", wordct);
    }
    if (options.dochar || options.domulti) {
      xo_emit_hv(xop, " {:characters/%7ju/%ju}", charct);
    }
    if (options.dolongline) {
      xo_emit_hv(xop, " {:long-lines/%7ju/%ju}", llct);
    }
    if (file != "stdin") {
      // (the name is an argument: a name with a "/" in it would be taken for the parts of the field)
      file.withCString { name in
        _ = xo_emit_hv(xop, " {:filename/%s}\n", name)
      }
    }
    else {
      xo_emit_hv(xop, "\n");
    }

  }
  
  var tlinect : UInt = 0, twordct : UInt = 0, tcharct : UInt = 0,
      tlongline : UInt = 0
  
  func cnt(xfile : String?) -> Bool {
//    var buf = Data(capacity: Int(MAXBSIZE))
    //     var mbs = mbstate_t()
    // const char *p;
    var linect : UInt = 0, wordct : UInt = 0, charct : UInt = 0,
        llct : UInt = 0, tmpll : UInt = 0
    var len : UInt = 0
//    var clen : UInt
//    var fd : Int32
    var gotsp = false
    var warned = false
    var file : String
    var fh : FileDescriptor
    
    if xfile != nil {
      file = xfile!
//      let u = URL(filePath: file)
      do {
        let fhh = try FileDescriptor(forReading: file)
        fh = fhh
        //      fd = open(file, O_RDONLY)
        //      if (fd < 0) {
      } catch(let e) {
        xo_warn( "\(file): open \(e))")
        return true
      }
    } else {
      fh = FileDescriptor.standardInput
//      fd = STDIN_FILENO
      file = "stdin"
    }
    
    let mbcm = ___mb_cur_max()
    if !(options.doword || (options.domulti && mbcm != 1)) {
      /*
       * If all we need is the number of characters and it's a regular file,
       * just stat it.
       */
      if (!options.doline && !options.dolongline) {
        do {
          let sb = try fh.stat()
          if (sb.type == .regular) {
            reset_siginfo();
            charct = UInt(sb.size)
            show_cnt(file: file, linect: linect, wordct: wordct, charct: charct, llct: llct);
            tcharct += charct;
            try? fh.close()
            return false
          }
        } catch {
          xo_warn("\(file): fstat")
          try? fh.close()
          return true
        }
      }
      /*
       * For files we can't stat, or if we need line counting, slurp the
       * file.  Line counting is split out because it's a lot faster to get
       * lines than to get words, since the word count requires locale
       * handling.
       */
      while true {
        var buf : [UInt8]
        do {
          buf = try fh.readUpToCount(Int(MAXBSIZE))
          if buf.count == 0 { break }
          len = UInt(buf.count)
        } catch( let e) {
          xo_warn("\(file): read");
          try? fh.close()
          return true
        }
        if (siginfo != 0) {
          show_cnt(file: file, linect: linect, wordct: wordct, charct: charct, llct: llct);
        }
        charct += len;
        if (options.doline || options.dolongline) {
          for d in buf {
            if (d == Character("\n").asciiValue) {
              if (tmpll > llct) {
                llct = tmpll
              }
              tmpll = 0;
              linect += 1
            } else {
              tmpll += 1
            }
          }
        }
      }
      reset_siginfo();
      if (options.dochar) {
        tcharct += charct;
      }
    } else {
      /* Do it the hard way... */
      gotsp = true;
      warned = false;
//      var mbs = mbstate_t()
      var buf = [UInt8]()
      while true {
        do {
          let bufx = try fh.readUpToCount(Int(MAXBSIZE))
          if bufx.count == 0 { break }
          buf.append(contentsOf: bufx)
        } catch(let e) {
          xo_warn("\(file): read")
          try? fh.close()
          return true
        }
        
        var i = 0
        while i < buf.count {
          if (siginfo != 0) {
            show_cnt(file: file, linect: linect, wordct: wordct, charct: charct, llct: llct);
          }
          var clen : Int
          var wch : UInt32
          if (!options.domulti || mbcm == 1) {
            clen = 1;
            wch = UInt32(buf[i])
          } else {
            switch decodeCharacter(buf, i) {
              case .character(let v, let n):
                wch = v
                clen = n
              case .invalid:
                if (!warned) {
                  errno = EILSEQ;
                  xo_warn(file)
                  warned = true;
                }
                clen = 1;
                wch = UInt32(buf[i])
              case .incomplete:
                // the rest of the character comes with the next of the input
                wch = 0
                clen = 0
            }
            if clen == 0 { break }
          }
          charct += 1
          if (wch != UnicodeScalar("\n").value) {
            tmpll += 1
          }
          i += clen
          if (wch == UnicodeScalar("\n").value) {
            if (tmpll > llct) {
              llct = tmpll
            }
            tmpll = 0
            linect += 1
          }
          if isSpace(wch) {
            gotsp = true;
          } else if (gotsp) {
            gotsp = false;
            wordct += 1
          }
        }
        buf = Array(buf[i...])
        
      }
      // (what is left at the end is the start of a character that was cut short)
      let incomplete = !buf.isEmpty
      reset_siginfo();
      if (options.domulti && mbcm > 1) {
        if incomplete && !warned {
          errno = EILSEQ
          xo_warn(file);
        }
      }

      if (options.doword) {
        twordct += wordct;
      }
      if (options.dochar || options.domulti) {
        tcharct += charct
      }

    }
    if (options.doline) {
      tlinect += linect
    }
    if (options.dolongline && llct > tlongline) {
      tlongline = llct
    }

    show_cnt(file: file, linect: linect, wordct: wordct, charct: charct, llct: llct)
    try? fh.close()
    return false

  }

  
  
  
}

/// Set by the SIGINFO handler, read (and cleared) by the counting code.  As in the C original, a `sig_atomic_t` is all
/// that a signal handler may safely touch.
nonisolated(unsafe) var siginfo : sig_atomic_t = 0

let siginfo_handler : @convention(c) (Int32) -> Void = { _ in siginfo = 1 }

func reset_siginfo() {
  Signal.information.install(.default)
  siginfo = 0
}


func xo_warn(_ fmt : String, _ args : CVarArg...) {
  let code = errno
  withVaList( args ) {
    //    va_start(vap, fmt);
    xo_warn_hcv(nil, code, 0, fmt, $0);
    //    va_end(vap);
  }
}

@discardableResult
func xo_emit_hv(_ xop : OpaquePointer?, _ fmt : String, _ args : CVarArg...) -> Int {
  return withVaList( args ) { args in
    xo_emit_hv(xop, fmt, args)
  }
}



/// What a character of the input is: a valid one (and how many bytes it is), or one that is not valid, or the start of
/// one that is cut short by the end of what has been read.
enum DecodedCharacter {
  case character(UInt32, Int)
  case invalid
  case incomplete
}

/// Decodes the UTF-8 character at an index of the bytes (as mbrtowc does in a UTF-8 locale).
func decodeCharacter(_ b : [UInt8], _ i : Int) -> DecodedCharacter {
  let b0 = b[i]
  if b0 < 0x80 { return .character(UInt32(b0), 1) }
  let n : Int
  var lo : UInt8 = 0x80, hi : UInt8 = 0xBF   // the range of the second byte
  switch b0 {
    case 0xC2...0xDF: n = 2
    case 0xE0: n = 3; lo = 0xA0
    case 0xE1...0xEC, 0xEE...0xEF: n = 3
    case 0xED: n = 3; hi = 0x9F
    case 0xF0: n = 4; lo = 0x90
    case 0xF1...0xF3: n = 4
    case 0xF4: n = 4; hi = 0x8F
    default: return .invalid
  }
  var v = UInt32(b0) & (n == 2 ? 0x1F : n == 3 ? 0x0F : 0x07)
  for k in 1..<n {
    if i + k >= b.count { return .incomplete }
    let c = b[i + k]
    let (l, h) = k == 1 ? (lo, hi) : (UInt8(0x80), UInt8(0xBF))
    if c < l || c > h { return .invalid }
    v = (v << 6) | UInt32(c & 0x3F)
  }
  return .character(v, n)
}

/// Whether a character is white space (in the C locale, only the ASCII ones are: the locale is queried the way the rest
/// of the command does)
func isSpace(_ v : UInt32) -> Bool {
  if v < 128 { return v == 0x20 || (v >= 0x09 && v <= 0x0d) }
  guard ___mb_cur_max() > 1, let s = Unicode.Scalar(v) else { return false }
  return s.properties.isWhitespace
}
