// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2024
// from a file with the following notice:

/*
  Copyright (c) 1989, 1993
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
     without specific prior written permfission.
 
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
 Differences from the system vis:
 - The classes of characters (alphanumeric, space, control) are Swift's, where the system vis uses the functions of the
   C library; in the C locale they are the ASCII characters (as the system's are) and in a locale with wide characters
   they are Unicode's.  The locale is asked with ___mb_cur_max(), which still needs an API in CMigration.
 - As in the system vis, characters of more than one byte are encoded a byte at a time (the system does not treat them as
   printable), and bytes that are not valid UTF-8 are encoded as they are; the output of -n is the bytes read.
 */

import CMigration

// for ___mb_cur_max (whether the locale has characters beyond ASCII)
import Darwin

let MB_CUR_MAX = 4

// The classes of characters of the locale: in the C locale (one byte per character) these are the ASCII characters;
// in the locales that have more, the characters of Unicode.
private var hasWideCharacters : Bool { Darwin.___mb_cur_max() > 1 }

private func isAlnum(_ v : UInt32) -> Bool {
  if v < 128 { return (v >= 0x30 && v <= 0x39) || (v >= 0x41 && v <= 0x5a) || (v >= 0x61 && v <= 0x7a) }
  guard hasWideCharacters, let s = Unicode.Scalar(v) else { return false }
  return Character(s).isLetter || Character(s).isNumber
}

private func isSpace(_ v : UInt32) -> Bool {
  if v < 128 { return v == 0x20 || (v >= 0x09 && v <= 0x0d) }
  guard hasWideCharacters, let s = Unicode.Scalar(v) else { return false }
  return s.properties.isWhitespace
}

private func isCntrl(_ v : UInt32) -> Bool {
  if v < 128 { return v < 0x20 || v == 0x7f }
  guard hasWideCharacters, let s = Unicode.Scalar(v) else { return false }
  return s.properties.generalCategory == .control
}

private func isGraphASCII(_ v : UInt32) -> Bool {
  v >= 0x21 && v <= 0x7e
}

private func isWGraph(_ v : UInt32) -> Bool {
  if v < 128 { return isGraphASCII(v) }
  guard hasWideCharacters, let s = Unicode.Scalar(v) else { return false }
  return s.iswgraph
}

@main final class vis : ShellCommand {
  
  var usage : String = "Usage: vis [-bcfhlMmNnoSstw] [-e extra] [-F foldwidth] [file ...]"
  
  struct CommandOptions {
    var eflags : visOptions = []
    var debug = 0
    var extra : String? = nil
    var foldwidth : Int = 80
    var fold = false
    var markeol = false
    var none = false
    var args : [String] = CommandLine.arguments
  }

  var options : CommandOptions!

  struct visOptions : OptionSet {
    var rawValue : Int = 0
    
    static let OCTAL = visOptions(rawValue: 1 << 0) // use octal \ddd format
    static let CSTYLE = visOptions(rawValue: 1 << 1) // use \[nrft0..] where appropriate
    
    // to alter set of characters encoded (default is to encode all
    // non-graphic except space, tab, and newline).
    static let SP = visOptions(rawValue: 1 << 2) // also encode space
    static let TAB = visOptions(rawValue: 1 << 3) // also encode tab
    static let NL = visOptions(rawValue: 1 << 4) // also encode newline

    static let WHITE : visOptions = [.SP, .TAB, .NL]

    static let SAFE = visOptions(rawValue: 1 << 5) // only encode "unsafe" characters
    static let DQ = visOptions(rawValue: 1 << 15)
    
    static let NOSLASH = visOptions(rawValue: 1 << 6)
    
    static let HTTPSTYLE = visOptions(rawValue: 1 << 7) // http-style escape % hex hex
    static let GLOB = visOptions(rawValue: 1 << 8) // encode glob(3) magic characters
    static let MIMESTYLE = visOptions(rawValue: 1 << 9) // mime-style escape = HEX HEX
    static let HTTP1866 = visOptions(rawValue: 1 << 10) // http-style &#num; or &string;
    static let NOESCAPE = visOptions(rawValue: 1 << 11) // don't decode `\'
    
    static let _END = visOptions(rawValue: 1 << 12) // for unvis
    static let SHELL = visOptions(rawValue: 1 << 13) // encode shell special characters [not glob]

    static let META : visOptions = [.WHITE, .GLOB, .SHELL]
    
    static let NOLOCALE = visOptions(rawValue: 1 << 14) // encode using the C locale
  }
  
  func parseOptions() throws(CmdErr) -> CommandOptions {
    var options = CommandOptions()
    let supportedFlags = "bce:F:fhlMmNnoSstw"
    let go = BSDGetopt(supportedFlags)
    
    while let (k, v) = try go.getopt() {
      switch k {
        case "b" : options.eflags.insert(.NOSLASH)
        case "c" : options.eflags.insert(.CSTYLE)
        case "e" : options.extra = v
        case "F":
          if let foldwidth = Int(v),
             foldwidth >= 5 {
            options.foldwidth = foldwidth
            options.markeol = true
          } else {
            throw CmdErr(1, "can't fold lines to less than 5 cols")
          }
        case "f":
          options.fold = true
        case "h":
          options.eflags.insert(.HTTPSTYLE)
        case "l":
          options.markeol = true
        case "M":
          options.eflags.insert(.META)
        case "m":
          options.eflags.insert(.MIMESTYLE)
          if options.foldwidth == 80 {
            options.foldwidth = 76
          }
        case "N":
          options.eflags.insert(.NOLOCALE)
        case "n":
          options.none = true
        case "o":
          options.eflags.insert(.OCTAL)
        case "S":
          options.eflags.insert(.SHELL)
        case "s":
          options.eflags.insert(.SAFE)
        case "t":
          options.eflags.insert(.TAB)
        case "w":
          options.eflags.insert(.WHITE)
        case "?":
          throw CmdErr(1)
        default: throw CmdErr(1)
      }
      if options.eflags.contains(.HTTPSTYLE) && options.eflags.contains(.MIMESTYLE) {
        throw CmdErr(1, "Can't specify -m and -h at the same time")
      }
    }
    
    options.args = go.remaining
    return options
  }
  
  var rval = 0

  func runCommand() async throws(CmdErr) {
    if options.args.isEmpty {
      await process(fileHandle: FileDescriptor.standardInput)
    } else {
      for f in options.args {
        do {
          await process(fileHandle: try FileDescriptor(forReading: f))
        } catch(let e) {
          warnx("\(f): \(e)")
          rval = 1
        }
      }
    }
    if rval != 0 { throw CmdErr(rval) }
  }

  // The output is bytes (with -n the bytes of the input are passed through, which are not always UTF-8)
  var outbuf : [UInt8] = []
  func emit(_ s : String) {
    outbuf.append(contentsOf: Array(s.utf8))
    if outbuf.count > 65536 { flushOutput() }
  }
  func flushOutput() {
    try? FileDescriptor.standardOutput.writeAll(outbuf)
    outbuf.removeAll(keepingCapacity: true)
  }
  
  var col = 0

  // ================================================

  /// One logical input unit: either a genuinely-decoded Unicode scalar, or
  /// (matching real vis(1)'s mbrtowc-error fallback) a single raw byte that
  /// could not be decoded as part of a valid UTF-8 sequence. `rawByte` is
  /// non-nil only in the fallback case, and overrides the natural UTF-8
  /// encoding of `char` when re-emitting the original byte(s) for escaping.
  struct VisChar {
    var char : Character
    var rawByte : UInt8?

    static func valid(_ scalar : Unicode.Scalar) -> VisChar {
      VisChar(char: Character(scalar), rawByte: nil)
    }
    static func raw(_ b : UInt8) -> VisChar {
      VisChar(char: Character(UnicodeScalar(b)), rawByte: b)
    }
    var utf8Bytes : [UInt8] {
      if let rawByte { return [rawByte] }
      return Array(String(char).utf8)
    }
  }

  /// Decodes UTF-8 from a byte stream, falling back to single raw bytes
  /// (like mbrtowc's error handling in real vis(1)) instead of crashing
  /// when the input contains invalid or truncated multibyte sequences.
  final class Utf8FallbackDecoder {
    private var iterator : AsyncByteStream.AsyncIterator
    private var buffer : [UInt8] = []

    init(_ stream : AsyncByteStream) {
      self.iterator = stream.makeAsyncIterator()
    }

    private func fill(_ n : Int) async throws {
      while buffer.count < n, let b = try await iterator.next() {
        buffer.append(b)
      }
    }

    func next() async throws -> VisChar? {
      try await fill(1)
      guard !buffer.isEmpty else { return nil }
      let b0 = buffer[0]
      if b0 < 0x80 {
        buffer.removeFirst()
        return .valid(Unicode.Scalar(b0))
      }
      let expectedLen : Int
      let leadMask : UInt8
      switch b0 {
        case 0xC2...0xDF: expectedLen = 2; leadMask = 0x1F
        case 0xE0...0xEF: expectedLen = 3; leadMask = 0x0F
        case 0xF0...0xF4: expectedLen = 4; leadMask = 0x07
        default:
          buffer.removeFirst()
          return .raw(b0)
      }
      try await fill(expectedLen)
      if buffer.count >= expectedLen,
         buffer[1..<expectedLen].allSatisfy({ (0x80...0xBF).contains($0) }) {
        var value = UInt32(b0 & leadMask)
        for i in 1..<expectedLen {
          value = (value << 6) | UInt32(buffer[i] & 0x3F)
        }
        if let scalar = Unicode.Scalar(value) {
          buffer.removeFirst(expectedLen)
          return .valid(scalar)
        }
      }
      // Invalid or truncated sequence: process this one byte as a byte.
      buffer.removeFirst()
      return .raw(b0)
    }
  }

  func process(fileHandle: FileDescriptor) async {
    var last : Character = "\0"

    let decoder = Utf8FallbackDecoder(fileHandle.bytes)
    do {
      /* Read one multibyte character, and one readahead */
      var thischar : VisChar
      var readahead : VisChar = .raw(0)
      var first = true
      while let c = try await decoder.next() {
        if first {
          readahead = c
          first = false
          continue
        } else {
          thischar = readahead
          readahead = c
        }
        last = handleChar(thischar, readahead)
      }
      if !first {
        last = handleChar(readahead, nil)
      }
    } catch(let e) {
      fatalError("failed to read character:  \(e)")
    }
    if (options.fold && last != "\n") {
      emit(options.eflags.contains(.MIMESTYLE) ? "=\n" : "\\\n")
    }
    flushOutput()


  }

  func handleChar(_ thischar : VisChar, _ readahead : VisChar?) -> Character {
    var buff = ""
    if options.none {
      // the bytes as they were read (each is a column, for folding; a backslash is doubled)
      // (a backslash, doubled, is one unit; the bytes of a character of more than one are each one)
      let units : [[UInt8]] = thischar.char == "\\" ? [[UInt8(ascii: "\\"), UInt8(ascii: "\\")]] : thischar.utf8Bytes.map { [$0] }
      for u in units {
        if options.fold {
          col = foldit(String(String.UnicodeScalarView(u.map { UnicodeScalar($0) })), col, options.foldwidth, options.eflags)
        }
        outbuf.append(contentsOf: u)
      }
      return thischar.char == "\\" ? "\\" : thischar.char
    } else if options.markeol && thischar.char == "\n" {
      // handle -l flag
      if !options.eflags.contains(.NOSLASH) {
        buff.append("\\")
      }
      buff.append("$\n")
    } else {
      /*
       * Convert character using vis(3) library.
       * At this point we will process one character.
       * But we must pass the vis(3) library this
       * character plus the next one because the next
       * one is used as a look-ahead to decide how to
       * encode this one under certain circumstances.
       *
       * Since our characters may be multibyte, e.g.,
       * in the UTF-8 locale, we cannot use vis() and
       * svis() which require byte input, so we must
       * create a multibyte string and use strvisx().
       */
      /* Treat EOF as a NUL char. */
      var cerr : Int32 = 0
      // (the bytes of a character of more than one are each escaped, and folded, on their own)
      let pieces : [VisChar] = thischar.utf8Bytes.count > 1 ? thischar.utf8Bytes.map { VisChar.raw($0) } : [thischar]
      var written = ""
      for (i, piece) in pieces.enumerated() {
        let following = i + 1 < pieces.count ? pieces[i + 1] : (readahead ?? .raw(0))
        buff = mystrsenvisx([piece, following], options.eflags, options.extra ?? "", &cerr)
        if options.fold {
          col = foldit(buff, col, options.foldwidth, options.eflags)
        }
        emit(buff)
        written = buff
      }
      return written.last!
    }
    if options.fold {
      col = foldit(buff, col, options.foldwidth, options.eflags)
    }
    emit(buff)
    return buff.last!
  }
  
  
  
  func foldit(_ chunk : String, _ incol : Int, _ max : Int, _ flags : visOptions) -> Int {
    /*
     * Keep track of column position. Insert hidden newline
     * if this chunk puts us over the limit.
     */
    var col = incol
    again: while true {
      var cp = Substring(chunk)
      while !cp.isEmpty {
        switch cp.first! {
          case "\n", "\r":
            col = 0
          case "\t":
            col = (col + 8) & ~07;
          case "\u{08}":
            col = col > 0 ? incol - 1 : 0;
            break;
          default:
            col = col + 1
        }
        if (col > (max - 2)) {
          emit(flags.contains(.MIMESTYLE) ? "=\n" : "\\\n")
          col = 0;
          continue again
        }
        cp.removeFirst()
      }
      return col
    }
  }
  
  
  
  
  
  /*
   * istrsenvisx()
   *   The main internal function.
   *  All user-visible functions call this one.
   */
  func mystrsenvisx(_ mbsrc : [VisChar], _ flags : visOptions,  _ mbextra : String,  _ cerr_ptr : inout Int32) -> String
  {
    //    var mbbuf = Data(capacity: MB_CUR_MAX)
    //    wchar_t *dst, *src, *pdst, *psrc, *start, *extra;
    //    size_t len, olen;
    //    uint64_t bmsk, wmsk;
    //    wint_t c;
    //    visfun_t f;
    //    int clen = 0, cerr, error = -1, i, shft;
    //    char *mbdst, *mbwrite, *mdst;
    //    ssize_t mbslength;
    //    size_t maxolen;
    //    mbstate_t mbstate;
    
    //    _DIAGASSERT(mbdstp != NULL);
    //    _DIAGASSERT(mbsrc != NULL || mblength == 0);
    //    _DIAGASSERT(mbextra != NULL);
    
    /*
     * When inputing a single character, must also read in the
     * next character for nextc, the look-ahead character.
     */
    //    let mbslength = mblength == 1 ? 2 : mblength
    
    /*
     * Input (mbsrc) is a char string considered to be multibyte
     * characters.  The input loop will read this string pulling
     * one character, possibly multiple bytes, from mbsrc and
     * converting each to wchar_t in src.
     *
     * The vis conversion will be done using the wide char
     * wchar_t string.
     *
     * This will then be converted back to a multibyte string to
     * return to the caller.
     */
    
    /* Allocate space for the wide char strings */
    //    psrc = pdst = extra = NULL;
    //    mdst = NULL;
    //    if ((psrc = calloc(mbslength + 1, sizeof(*psrc))) == NULL)
    //      return -1;
    //    if ((pdst = calloc((16 * mbslength) + 1, sizeof(*pdst))) == NULL)
    //      goto out;
    //    if (*mbdstp == NULL) {
    //      if ((mdst = calloc((16 * mbslength) + 1, sizeof(*mdst))) == NULL)
    //        goto out;
    //      *mbdstp = mdst;
    //    }
    
    //    mbdst = *mbdstp;
    //    dst = pdst;
    //    src = psrc;
    
    let extra = makeextralist(flags) + mbextra
    
    let cerr = if (flags.contains(.NOLOCALE)) {
      /* Do one byte at a time conversion */
      Int32(1)
    } else {
      /* Use caller's multibyte conversion error flag. */
      cerr_ptr
    }
    
    /*
     * Input loop.
     * Handle up to mblength characters (not bytes).  We do not
     * stop at NULs because we may be processing a block of data
     * that includes NULs.
     */
    /*    while (mbslength > 0) {
     /* Convert one multibyte character to wchar_t. */
     if (!cerr)
     clen = mbrtowc(src, mbsrc, MIN(mbslength, MB_LEN_MAX),
     &mbstate);
     if (cerr || clen < 0) {
     /* Conversion error, process as a byte instead. */
     *src = (wint_t)(u_char)*mbsrc;
     clen = 1;
     cerr = 1;
     }
     if (clen == 0) {
     /*
      * NUL in input gives 0 return value. process
      * as single NUL byte and keep going.
      */
     clen = 1;
     }
     /* Advance buffer character pointer. */
     src++;
     /* Advance input pointer by number of bytes read. */
     mbsrc += clen;
     /* Decrement input byte count. */
     mbslength -= clen;
     }
     len = src - psrc;
     src = psrc;
     
     /*
      * In the single character input case, we will have actually
      * processed two characters, c and nextc.  Reset len back to
      * just a single character.
      */
     if (mblength < len)
     len = mblength;
     
     /* Convert extra argument to list of characters for this mode. */
     extra = makeextralist(flags, mbextra);
     if (!extra) {
     if (dlen && *dlen == 0) {
     errno = ENOSPC;
     goto out;
     }
     *mbdst = '\0';  /* can't create extra, return "" */
     error = 0;
     goto out;
     }
     */
    /* Look up which processing function to call. */
    // f = getvisfun(flags);
    
    let fn = flags.contains(.HTTPSTYLE) ? do_hvis : flags.contains(.MIMESTYLE) ? do_mvis : do_svis
    
    /*
     * Main processing loop.
     * Call do_Xvis processing function one character at a time
     * with next character available for look-ahead.
     */
    
    let dst = fn(mbsrc[0], flags, mbsrc[1], extra);
    return dst
    
    
    /*    if (dst == nil) {
     errno = ENOSPC;
     return -1
     }
     */
    
    /*
     * Output loop.
     * Convert wchar_t string back to multibyte output string.
     * If we have hit a multi-byte conversion error on input,
     * output byte-by-byte here.  Else use wctomb().
     */
    
    /*
     len = wcslen(start);
     maxolen = dlen ? *dlen : (wcslen(start) * MB_LEN_MAX + 1);
     olen = 0;
     bzero(&mbstate, sizeof(mbstate));
     dst = start
     while len > 0 {
     len -= 1
     if (!cerr) {
     /*
      * If we have at least MB_CUR_MAX bytes in the buffer,
      * we'll just do the conversion in-place into mbdst.  We
      * need to be a little more conservative when we get to
      * the end of the buffer, as we may not have MB_CUR_MAX
      * bytes but we may not need it.
      */
     if (maxolen - olen > MB_CUR_MAX)
     mbwrite = mbdst;
     else
     mbwrite = mbbuf;
     clen = wcrtomb(mbwrite, *dst, &mbstate);
     if (clen > 0 && mbwrite != mbdst) {
     /*
      * Don't break past our output limit, noting
      * that maxolen includes the nul terminator so
      * we can't write past maxolen - 1 here.
      */
     if (olen + clen >= maxolen) {
     errno = ENOSPC;
     goto out;
     }
     
     memcpy(mbdst, mbwrite, clen);
     }
     }
     if (cerr || clen < 0) {
     /*
      * Conversion error, process as a byte(s) instead.
      * Examine each byte and higher-order bytes for
      * data.  E.g.,
      *  0x000000000000a264 -> a2 64
      *  0x000000001f00a264 -> 1f 00 a2 64
      */
     clen = 0;
     wmsk = 0;
     for (i = sizeof(wmsk) - 1; i >= 0; i--) {
     shft = i * NBBY;
     bmsk = (uint64_t)0xffLL << shft;
     wmsk |= bmsk;
     if ((*dst & wmsk) || i == 0) {
     if (olen + clen + 1 >= maxolen) {
     errno = ENOSPC;
     return error
     }
     
     mbdst[clen++] = (char)(
     (uint64_t)(*dst & bmsk) >>
     shft);
     }
     }
     cerr = 1;
     }
     
     /*
      * We'll be dereferencing mbdst[clen] after this to write the
      * nul terminator; the above paths should have checked for a
      * possible overflow already.
      */
     assert(olen + clen < maxolen);
     
     /* Advance output pointer by number of bytes written. */
     mbdst += clen;
     /* Advance buffer character pointer. */
     dst++;
     /* Incrment output character count. */
     olen += clen;
     }
     
     /* Terminate the output string. */
     *mbdst = '\0';
     
     if (flags & VIS_NOLOCALE) {
     /* Pass conversion error flag out. */
     if (cerr_ptr)
     *cerr_ptr = cerr;
     }
     return olen
     out:
     return error;
     */
  }
  
  
  
  
  /*
   * This is do_hvis, for HTTP style (RFC 1808)
   */
  func do_hvis(_ c : VisChar, _ flags : visOptions, _ nextc : VisChar, _ extra : String) -> String
  {
    let cc = c.char.unicodeScalars.first!.value
    // (a character of more than one byte is escaped byte by byte)
    if c.utf8Bytes.count > 1 || c.rawByte != nil {
      return c.utf8Bytes.map { b in
        var d = "%"
        let hex = "0123456789abcdef"
        d.append(hex[hex.index(hex.startIndex, offsetBy: Int(b >> 4))])
        d.append(hex[hex.index(hex.startIndex, offsetBy: Int(b & 0xf))])
        return d
      }.joined()
    }
    if isAlnum(cc)
        /* safe */
        || "$-_.+!*'(),".contains(c.char)
    {
      return do_svis(c, flags, nextc, extra);
    }
    else {
      var dst = "%"
      let hex = "0123456789abcdef"
      dst.append( hex[hex.index(hex.startIndex, offsetBy: Int((cc >> 4 ) & 0xf) ) ] )
      dst.append( hex[hex.index(hex.startIndex, offsetBy: Int(cc & 0xf) ) ] )
      return dst
    }
  }
  
  /*
   * This is do_mvis, for Quoted-Printable MIME (RFC 2045)
   * NB: No handling of long lines or CRLF.
   */
  func do_mvis(_ c : VisChar, _ flags : visOptions, _ nextc : VisChar,  _ extra : String ) -> String
  {
    let cc = c.char.unicodeScalars.first!.value
    var dst = ""
    // (a character of more than one byte is escaped byte by byte)
    if c.utf8Bytes.count > 1 || c.rawByte != nil {
      for b in c.utf8Bytes {
        dst.append("=")
        let hex = "0123456789ABCDEF"
        dst.append(hex[hex.index(hex.startIndex, offsetBy: Int(b >> 4))])
        dst.append(hex[hex.index(hex.startIndex, offsetBy: Int(b & 0xf))])
      }
      return dst
    }
    if (c.char != "\n" &&
        /* Space at the end of the line */
        (((isSpace(cc)) && (nextc.char == "\r" || nextc.char == "\n")) ||
         /* Out of range */
         ((!isSpace(cc)) && (cc < 33 || (cc > 60 && cc < 62) || cc > 126)) ||
         /* Specific char to be escaped */
         "#$@[\\]^`{|}~".contains(c.char))) {
      dst.append("=")
      let hex = "0123456789ABCDEF"
      dst.append( hex[hex.index(hex.startIndex, offsetBy: Int((cc >> 4 ) & 0xf) ) ] )
      dst.append( hex[hex.index(hex.startIndex, offsetBy: Int(cc & 0xf) ) ] )
    } else {
      dst.append( do_svis(c, flags, nextc, extra) )
    }
    return dst;
  }
  
  /*
   * This is do_vis, the central code of vis.
   * dst:        Pointer to the destination buffer
   * c:        Character to encode
   * flags:     Flags word
   * nextc:     The character following 'c'
   * extra:     Pointer to the list of extra characters to be
   *        backslash-protected.
   */
  func do_svis(_ c : VisChar, _ flags : visOptions, _ nextc : VisChar, _ extra : String) -> String {
    //    int iswextra, i, shft;
    //    uint64_t bmsk, wmsk;

    let iswextra = extra.contains(c.char)

    if (!iswextra && (ISGRAPH(flags, c.char)
                      || (c.rawByte == nil && iswwhite(flags, c.char))
                      || (flags.contains(.SAFE)
                          && iswsafe(c.char)))) {
      return String(c.char)
    }

    /* See comment in istrsenvisx() output loop, below. */
    let cx = c.utf8Bytes
    var dst = ""
    for cj in cx {
        dst.append(do_mbyte( cj, flags, nextc.char, iswextra))
    }

    return dst
  }
  
  
  /*
   * Output single byte of multibyte character.
   */
  func do_mbyte(_ c : UInt8, _ flags : visOptions, _ nextc : Character, _ iswextra : Bool)  -> String  {
    if flags.contains(.CSTYLE) {
      switch (c) {
        case UInt8(ascii: "\n"):
          return "\\n"
        case UInt8(ascii: "\r"):
          return "\\r"
        case 8:
          return "\\b"
        case 7:
          return "\\a"
        case 0x0b:
          return "\\v"
        case UInt8(ascii: "\t"):
          return "\\t"
        case 0x0c:
          return "\\f"
        case UInt8(ascii: " "):
          return "\\s"
        case 0:
          var dst = "\\0"
          if "01234567".contains(nextc) {
            dst.append("00")
          }
          return dst
          /* We cannot encode these characters in VIS_CSTYLE
           * because they special meaning */
        case UInt8(ascii: "n"), UInt8(ascii: "r"), UInt8(ascii: "b"),
          UInt8(ascii: "a"), UInt8(ascii: "v"), UInt8(ascii: "t"),
          UInt8(ascii: "f"), UInt8(ascii: "s"), UInt8(ascii: "0"),
          UInt8(ascii: "M"), UInt8(ascii: "^"), UInt8(ascii: "$"): /* vis(1) -l */
          break;
        default:
          let cc = Character(UnicodeScalar(c))
          // (an octal digit cannot be written after a backslash: it would be read as an octal escape)
          if ISGRAPH(flags, cc) && !"01234567".contains(cc) {
            return "\\\(cc)"
          }
      }
    }
    var dst = ""
    var cc = c
    if (iswextra || ((cc & 0x7f) == 0x20) || flags.contains(.OCTAL) || cc == 0) {
      dst.append("\\")
      dst.append( Character( UnicodeScalar( UInt8(((cc >> 6) & 0x3) + 0x30 ))))
      dst.append( Character( UnicodeScalar( UInt8(((cc >> 3) & 0x7) + 0x30 ))))
      dst.append( Character( UnicodeScalar( UInt8(( cc       & 0x7) + 0x30 ))))
    } else {
      if !flags.contains(.NOSLASH) {
        dst.append("\\")
      }
      
      if 0 != (cc & 0x80) {
        cc &= 0x7f
        dst.append("M")
      }
      
      if isCntrl(UInt32(cc)) {
        dst.append("^")
        if (cc == 0x7f) {
          dst.append("?")
        }
        else {
          dst.append(
            Character(UnicodeScalar(UInt8(cc) + Character("@").asciiValue!) ) )
        }
      } else {
        dst.append("-")
        dst.append(Character(UnicodeScalar(cc)))
      }
    }
    return dst
  }
  
  
  func ISGRAPH(_ flags : visOptions, _ c : Character ) -> Bool {
    // vis(1) is byte-oriented and never performs genuine multibyte decoding,
    // so any character wider than a single ASCII byte must always be
    // escaped byte-by-byte rather than treated as printable via the
    // ambient locale's iswgraph (which would make output depend on LANG).
    if !flags.contains(.NOLOCALE) && c.unicodeScalars.first!.value > 0x7f {
      return false
    }
    return
    (flags.contains(.NOLOCALE) && !"01234567".contains(c) ? /* isgraph_l(c, LC_C_LOCALE */ isGraphASCII(c.unicodeScalars.first!.value) : isWGraph(c.unicodeScalars.first!.value))
  }
  
  func iswwhite(_ flags : visOptions, _ c : Character) -> Bool {
    let cc = c.unicodeScalars.first!.value
    return c == " " || c == "\t" || c == "\n" ||
    (!flags.contains(.NOLOCALE) && cc > 0x7f && isSpace(cc))
  }
  
  func iswsafe(_ c : Character) -> Bool {
    return c == "\u{8}" || c == "\u{7}" || c == "\r"
  }
  
  /*
   * Expand list of extra characters to not visually encode.
   */
  func makeextralist(_ flags : visOptions) -> String {
/*    wchar_t *dst, *d;
    size_t len;
    const wchar_t *s;
    mbstate_t mbstate;
*/
    /*
    bzero(&mbstate, sizeof(mbstate));
    len = strlen(src);
    if ((dst = calloc(len + MAXEXTRAS, sizeof(*dst))) == NULL)
      return NULL;
*/
    // FIXME: put this back in -- it does something
    /*
    if ((flags & VIS_NOLOCALE) || mbsrtowcs(dst, &src, len, &mbstate) == (size_t)-1) {
      size_t i;
      for (i = 0; i < len; i++)
        dst[i] = (wchar_t)(u_char)src[i];
      d = dst + len;
    } else
      d = dst + wcslen(dst);
*/
    var dst = ""

    if flags.contains(.GLOB) {
      let char_glob = "*?[#";
      dst.append(contentsOf: char_glob)
    }

    if flags.contains(.SHELL) {
      let char_shell = "'`\";&<>()|{}]\\$!^~"
      dst.append(contentsOf: char_shell)
    }

    if flags.contains(.SP) { dst.append(" ") }
    if flags.contains(.TAB) { dst.append("\t") }
    if flags.contains(.NL)  { dst.append("\n") }
    if flags.contains(.DQ) { dst.append("\"") }
    if !flags.contains(.NOSLASH) { dst.append("\\") }
    return dst;
  }
  
  
  
}
