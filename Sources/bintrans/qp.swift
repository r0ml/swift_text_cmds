
// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2024
// from a file with the following notice:

/*
  SPDX-License-Identifier: BSD-2-Clause
 
  Copyright (c) 2020 Baptiste Daroussin <bapt@FreeBSD.org>
 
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

extension bintrans {

  /// Creates (or truncates) an output file as the system does: readable and writable by everybody, as far as the umask allows
  func createOutput(_ path : String) throws -> FileDescriptor {
    try FileDescriptor.open(path, .writeOnly, options: [.create, .truncate], permissions: [.ownerReadWrite, .groupReadWrite, .otherReadWrite])
  }

  
  private func hexval(_ c : UInt8) -> Int? {
    switch c {
      case UInt8(ascii: "0")...UInt8(ascii: "9"): return Int(c) - 48
      case UInt8(ascii: "A")...UInt8(ascii: "F"): return Int(c) - 55
      case UInt8(ascii: "a")...UInt8(ascii: "f"): return Int(c) - 87
      default: return nil
    }
  }

  /// A line is a C string for the system qp: it ends at a NUL byte
  private func cstring(_ line : [UInt8]) -> ArraySlice<UInt8> {
    if let z = line.firstIndex(of: 0) { return line[..<z] }
    return line[...]
  }

  func decode_quoted_printable(_ line : [UInt8], _ fpo : FileDescriptor) {
    let body = Array(cstring(line))
    var out = [UInt8]()
    var i = 0
    while i < body.count {
      let c = body[i]
      i += 1
      if c != UInt8(ascii: "=") {
        out.append(c)
        continue
      }
      let rest = body.count - i
      if rest < 1 {
        out.append(c)
      } else if rest >= 2 && body[i] == 13 && body[i + 1] == 10 {
        i += 2
      } else if body[i] == 10 {
        i += 1
      } else if body[i] == 13 {
        i += 1
        out.append(contentsOf: Array("=\r\n".utf8))
      } else if let h = hexval(body[i]), rest >= 2, let l = hexval(body[i + 1]) {
        out.append(UInt8(16 * h + l))
        i += 2
      } else {
        out.append(c)
      }
    }
    try? fpo.writeAll(out)
  }

  func hexstring( _ c : UInt8) -> String {
    let x = Array("0123456789ABCDEF")
    let a = x[ Int(c >> 4) ]
    let b = x[ Int(c & 0x0f) ]
    return String([a,b])
  }

  func encode_quoted_printable(_ line : [UInt8], _ fpo : FileDescriptor) {
    let body = Array(cstring(line))
    var out = [UInt8]()
    var prev : UInt8 = 0
    var linelen = 0
    for (i, c) in body.enumerated() {
      let next : UInt8? = i + 1 < body.count ? body[i + 1] : nil
      if linelen == 75 {
        out.append(contentsOf: Array("=\r\n".utf8))
        linelen = 0
      }
      if c >= 128 || c == UInt8(ascii: "=") || (c == UInt8(ascii: ".") && (next == 10 || next == 13)) {
        out.append(contentsOf: Array(("=" + hexstring(c)).utf8))
        linelen += 2
        prev = c
      } else if c < 33 && c != 10 {
        if (c == 32 || c == 9) && next != nil && next != 10 && next != 13 {
          out.append(c)
          prev = c
        } else {
          out.append(contentsOf: Array(("=" + hexstring(c)).utf8))
          linelen += 2
          prev = UInt8(ascii: "_")
        }
      } else if c == 10 {
        if prev == 32 || prev == 9 {
          out.append(UInt8(ascii: "="))
        }
        out.append(c)
        linelen = 0
        prev = 0
      } else {
        out.append(c)
        prev = c
      }
      linelen += 1
    }
    try? fpo.writeAll(out)
  }

  func qp(_ fp : FileDescriptor, _ fpo : FileDescriptor, _ encode : Bool) async throws(CmdErr)   {
    let codec = encode ? encode_quoted_printable : decode_quoted_printable

    do {
      // (a line at a time, with its newline: as the system qp reads with getline)
      var pending = [UInt8]()
      while true {
        let chunk = try fp.readUpToCount(65536)
        if chunk.isEmpty { break }
        pending.append(contentsOf: chunk)
        var start = 0
        while let nl = pending[start...].firstIndex(of: 10) {
          codec(Array(pending[start...nl]), fpo)
          start = nl + 1
        }
        pending.removeFirst(start)
      }
      if !pending.isEmpty { codec(pending, fpo) }
    } catch(let e) {
      throw CmdErr(1, "\(e)")
    }
  }

  var qp_usage : String {
    "usage: bintrans qp [-u] [-o outputfile] [file name]"
  }
  
  func parseOptions_quotedprintable(_ options : inout CommandOptions, _ bintflag : Bool) throws(CmdErr) {
  
    let go = BSDGetopt("o:u", args: CommandLine.arguments.dropFirst(bintflag ? 2 : 1))
    
    options.encode = true
    
    while let (k,v) = try go.getopt() {
      switch k {
        case "o":
          options.outFile = v
        case "u":
          options.encode = false
        default:
          throw CmdErr(1, qp_usage)
      }
    }
    
    options.args = go.remaining
    options.inFile = options.args.last
  }
  
  func main_quotedprintable(_ options : CommandOptions) async throws(CmdErr) {
    var fp = FileDescriptor.standardInput
    if let inf = options.inFile {
      do {
        fp = try FileDescriptor(forReading: inf)
      } catch(let e) {
        throw CmdErr(1, "unable to open \(inf) for input: \(e)")
      }
    }
    
    var fpo = FileDescriptor.standardOutput
    if let outf = options.outFile {
      do {
        fpo = try createOutput(outf)
      } catch(let e) {
        throw CmdErr(1,"unable to open \(outf) for output: \(e)")
      }
    }
    
    try await qp(fp, fpo, options.encode);
  }
}


