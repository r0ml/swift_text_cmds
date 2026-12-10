// Written by Robert "r0ml" Lefkowitz <code@liberally.net> in 2026, after the behavior of the md5 command of macOS
// (which began with the md5 of FreeBSD: its message digests are in Digest.swift, in Swift).

/*
 Differences from the system md5:
 - The digests are computed in Swift (Digest.swift): there are md5, sha1, sha224, sha256, sha384 and sha512, with the
   commands of the same names, and the same names ending in `sum` (which have the output of md5sum of GNU), chosen by
   the name the command is run by.  (The sha512t224, sha512t256, rmd160 and skein digests of FreeBSD are not there:
   macOS doesn't have them either.)
 - The behavior of the system commands that is odd is kept: only the last -s string is digested, -s and files are
   not mixed, -p echoes the standard input and ignores the files, -c with the standard input prints nothing, the
   `md5sum -c` files of checksums are all read before any file is checked, and so on.
 - -t (the time trial) prints the same lines, and the same digest, but takes the time of this code: much longer in a
   debug build (the tests don't run it).
 */

import CMigration

@main final class md5 : ShellCommand {

  /// The digests that can be computed, and the name of the command for each
  enum Algorithm : String, CaseIterable {
    case md5, sha1, sha224, sha256, sha384, sha512

    /// The name of the digest in the output
    var label : String { rawValue.uppercased() }

    func make() -> AnyDigest {
      switch self {
        case .md5: .md5(MD5())
        case .sha1: .sha1(SHA1())
        case .sha224: .sha256(SHA256(short: true))
        case .sha256: .sha256(SHA256())
        case .sha384: .sha512(SHA512(short: true))
        case .sha512: .sha512(SHA512())
      }
    }
  }

  /// The digests, as one type
  enum AnyDigest {
    case md5(MD5)
    case sha1(SHA1)
    case sha256(SHA256)
    case sha512(SHA512)

    mutating func update(_ bytes : ArraySlice<UInt8>) {
      switch self {
        case .md5(var d): d.update(bytes); self = .md5(d)
        case .sha1(var d): d.update(bytes); self = .sha1(d)
        case .sha256(var d): d.update(bytes); self = .sha256(d)
        case .sha512(var d): d.update(bytes); self = .sha512(d)
      }
    }

    mutating func finalize() -> String {
      let b : [UInt8]
      switch self {
        case .md5(var d): b = d.finalize()
        case .sha1(var d): b = d.finalize()
        case .sha256(var d): b = d.finalize()
        case .sha512(var d): b = d.finalize()
      }
      return hex(b)
    }
  }

  struct CommandOptions {
    var algorithm = Algorithm.md5
    /// Run as md5sum (and the like)
    var sum = false
    var checkString : String?     // -c (md5): the digest to compare with
    var strings : [String] = []   // -s
    var pflag = false, qflag = false, rflag = false, tflag = false, xflag = false
    var bflag = false, cflag = false, wflag = false, zflag = false  // md5sum
    var args : [String] = []
  }

  var options : CommandOptions!

  var usage : String {
    programName.hasSuffix("sum") && programName.count > 3
      ? "usage: \(programName) [-bctwz] [files ...]"
      : "usage: \(programName) [-pqrtx] [-c string] [-s string] [files ...]"
  }

  func parseOptions() throws(CmdErr) -> CommandOptions {
    var options = CommandOptions()
    var name = programName
    if name.hasSuffix("sum") && name.count > 3 {
      options.sum = true
      name = String(name.dropLast(3))
    }
    if let a = Algorithm(rawValue: name) { options.algorithm = a }

    if options.sum {
      let go = BSDGetopt_long("bctwz", [])
      while let (k, _) = try go.getopt_long() {
        switch k {
          case "b": options.bflag = true
          case "c": options.cflag = true
          case "t": break
          case "w": options.wflag = true
          case "z": options.zflag = true
          default: throw CmdErr(1)
        }
      }
      options.args = go.remaining
      return options
    }

    let go = BSDGetopt_long("c:pqrs:tx", [])
    while let (k, v) = try go.getopt_long() {
      switch k {
        case "c": options.checkString = v
        case "p": options.pflag = true
        case "q": options.qflag = true
        case "r": options.rflag = true
        case "s": options.strings.append(v)
        case "t": options.tflag = true
        case "x": options.xflag = true
        default: throw CmdErr(1)
      }
    }
    options.args = go.remaining
    return options
  }

  // MARK: output

  private func out(_ s : String) { out(Array(s.utf8)) }

  private func out(_ b : [UInt8]) {
    try? FileDescriptor.standardOutput.writeAll(b)
  }

  /// The failure status of the command: 1 if a file could not be read, 2 if a digest was not the one that -c gave
  private var status = 0
  private var fileError = false

  func runCommand() throws(CmdErr) {
    if options.sum {
      runSum()
    } else {
      runDigest()
    }
    if fileError { status = 1 }
    if status != 0 { throw CmdErr(status) }
  }

  // MARK: md5, sha1 and the like

  /// The digest of what is read from a file
  private func digest(of fd : FileDescriptor, echo : Bool = false) throws -> String {
    var d = options.algorithm.make()
    while true {
      let chunk = try fd.readUpToCount(65536)
      if chunk.isEmpty { break }
      if echo { out(chunk) }
      d.update(chunk[...])
    }
    return d.finalize()
  }

  /// Writes the digest of a string or file, as `-c` and the other options say.  `name` is the file (nil for a string or
  /// the standard input)
  private func show(_ hexDigest : String, name : String?) {
    var failed = false
    if let check = options.checkString {
      failed = hexDigest.lowercased() != check.lowercased()
      if failed { status = 2 }
    }
    var line : String
    if options.qflag || name == nil {
      line = hexDigest
    } else if options.rflag {
      line = "\(hexDigest) \(name!)"
    } else {
      line = "\(options.algorithm.label) (\(name!)) = \(hexDigest)"
    }
    if failed && !options.qflag { line += " [ Failed ]" }
    out(line + "\n")
  }

  private func runDigest() {
    if options.xflag { testSuite() }
    if options.tflag { timeTrial() }
    let special = options.xflag || options.tflag

    // (only the last string of those given with -s is digested)
    if let string = options.strings.last {
      var d = options.algorithm.make()
      d.update(Array(string.utf8)[...])
      show(d.finalize(), name: nil)
      return
    }

    if options.pflag && !special {
      if let h = try? digest(of: FileDescriptor.standardInput, echo: true) {
        out(h + "\n")
      }
      return
    }

    if options.args.isEmpty {
      if special { return }
      do {
        let h = try digest(of: FileDescriptor.standardInput)
        if options.checkString == nil { out(h + "\n") }
      } catch {
        warnx("stdin: \(error)")
        status = 1
      }
      return
    }

    for f in options.args {
      do {
        let fd = f == "-" ? FileDescriptor.standardInput : try FileDescriptor(forReading: f)
        defer { if f != "-" { try? fd.close() } }
        show(try digest(of: fd), name: f)
      } catch {
        warnx("\(f): \(error)")
        fileError = true
      }
    }
  }

  // MARK: -x and -t

  /// The strings, and the digests of them, that -x checks
  private static let suite : [(String, [Algorithm : String])] = [
    ("", [.md5: "d41d8cd98f00b204e9800998ecf8427e",
          .sha1: "da39a3ee5e6b4b0d3255bfef95601890afd80709",
          .sha224: "d14a028c2a3a2bc9476102bb288234c415a2b01f828ea62ac5b3e42f",
          .sha256: "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
          .sha384: "38b060a751ac96384cd9327eb1b1e36a21fdb71114be07434c0cc7bf63f6e1da274edebfe76f65fbd51ad2f14898b95b",
          .sha512: "cf83e1357eefb8bdf1542850d66d8007d620e4050b5715dc83f4a921d36ce9ce47d0d13c5d85f2b0ff8318d2877eec2f63b931bd47417a81a538327af927da3e"]),
    ("a", [.md5: "0cc175b9c0f1b6a831c399e269772661",
           .sha1: "86f7e437faa5a7fce15d1ddcb9eaeaea377667b8",
           .sha224: "abd37534c7d9a2efb9465de931cd7055ffdb8879563ae98078d6d6d5",
           .sha256: "ca978112ca1bbdcafac231b39a23dc4da786eff8147c4e72b9807785afee48bb",
           .sha384: "54a59b9f22b0b80880d8427e548b7c23abd873486e1f035dce9cd697e85175033caa88e6d57bc35efae0b5afd3145f31",
           .sha512: "1f40fc92da241694750979ee6cf582f2d5d7d28e18335de05abc54d0560e0f5302860c652bf08d560252aa5e74210546f369fbbbce8c12cfc7957b2652fe9a75"]),
    ("abc", [.md5: "900150983cd24fb0d6963f7d28e17f72",
             .sha1: "a9993e364706816aba3e25717850c26c9cd0d89d",
             .sha224: "23097d223405d8228642a477bda255b32aadbce4bda0b3f7e36c9da7",
             .sha256: "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
             .sha384: "cb00753f45a35e8bb5a03d699ac65007272c32ab0eded1631a8b605a43ff5bed8086072ba1e7cc2358baeca134c825a7",
             .sha512: "ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f"]),
    ("message digest", [.md5: "f96b697d7cb7938d525a2f31aaf161d0",
                        .sha1: "c12252ceda8be8994d5fa0290a47231c1d16aae3",
                        .sha224: "2cb21c83ae2f004de7e81c3c7019cbcb65b71ab656b22d6d0c39b8eb",
                        .sha256: "f7846f55cf23e14eebeab5b4e1550cad5b509e3348fbc4efa3a1413d393cb650",
                        .sha384: "473ed35167ec1f5d8e550368a3db39be54639f828868e9454c239fc8b52e3c61dbd0d8b4de1390c256dcbb5d5fd99cd5",
                        .sha512: "107dbf389d9e9f71a3a95f6c055b9251bc5268c2be16d6c13492ea45b0199f3309e16455ab1e96118e8a905d5597b72038ddb372a89826046de66687bb420e7c"]),
    ("abcdefghijklmnopqrstuvwxyz", [.md5: "c3fcd3d76192e4007dfb496cca67e13b",
                                    .sha1: "32d10c7b8cf96570ca04ce37f2a19d84240d3a89",
                                    .sha224: "45a5f72c39c5cff2522eb3429799e49e5f44b356ef926bcf390dccc2",
                                    .sha256: "71c480df93d6ae2f1efad1447c66c9525e316218cf51fc8d9ed832f2daf18b73",
                                    .sha384: "feb67349df3db6f5924815d6c3dc133f091809213731fe5c7b5f4999e463479ff2877f5f2936fa63bb43784b12f3ebb4",
                                    .sha512: "4dbff86cc2ca1bae1e16468a05cb9881c97f1753bce3619034898faa1aabe429955a1bf8ec483d7421fe3c1646613a59ed5441fb0f321389f77f48a879c7b1f1"]),
    ("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789",
     [.md5: "d174ab98d277d9f5a5611c2c9f419d9f",
      .sha1: "761c457bf73b14d27e9e9265c46f4b4dda11f940",
      .sha224: "bff72b4fcb7d75e5632900ac5f90d219e05e97a7bde72e740db393d9",
      .sha256: "db4bfcbd4da0cd85a60c3c37d3fbd8805c77f15fc6b1fdfe614ee0a7c8fdb4c0",
      .sha384: "1761336e3f7cbfe51deb137f026f89e01a448e3b1fafa64039c1464ee8732f11a5341a6f41e0c202294736ed64db1a84",
      .sha512: "1e07be23c26a86ea37ea810c8ec7809352515a970e9253c26f536cfc7a9996c45c8370583e0a78fa4a90041d71a4ceab7423f19c71b9d5a3e01249f0bebd5894"]),
    ("12345678901234567890123456789012345678901234567890123456789012345678901234567890",
     [.md5: "57edf4a22be3c955ac49da2e2107b67a",
      .sha1: "50abf5706a150990a08b2c5ea40fa0e585554732",
      .sha224: "b50aecbe4e9bb0b57bc5f3ae760a8e01db24f203fb3cdcd13148046e",
      .sha256: "f371bc4a311f2b009eef952dd83ca80e2b60026c8e935592d0f9c308453c813e",
      .sha384: "b12932b0627d1c060942f5447764155655bd4da0c9afa6dd9b9ef53129af1b8fb0195996d2de9ca0df9d821ffee67026",
      .sha512: "72ec1ef1124a45b047e8b7c75a932195135bb61de24ec0d1914042246e0aec3a2354e093d76f3048b456764346900cb130d2a4fd5dd16abb5e30bcb850dee843"]),
    ("MD5 has not yet (2001-09-03) been broken, but sufficient attacks have been made that its security is in some doubt",
     [.md5: "b50663f41d44d92171cb9976bc118538",
      .sha1: "18eca4333979c4181199b7b4fab8786d16cf2846",
      .sha224: "5ae55f3779c8a1204210d7ed7689f661fbe140f96f272ab79e19d470",
      .sha256: "e6eae09f10ad4122a0e2a4075761d185a272ebd9f5aa489e998ff2f09cbfdd9f",
      .sha384: "99428d401bf4abcd4ee0695248c9858b7503853acfae21a9cffa7855f46d1395ef38596fcd06d5a8c32d41a839cc5dfb",
      .sha512: "e8a835195e039708b13d9131e025f4441dbdc521ce625f245a436dcd762f54bf5cb298d96235e6c6a304e087ec8189b9512cbdf6427737ea82793460c367b9c3"]),
  ]

  /// -x: the digests of the strings, compared with the ones they should be
  private func testSuite() {
    let a = options.algorithm
    out("\(a.label) test suite:\n")
    for (text, expected) in md5.suite {
      var d = a.make()
      d.update(Array(text.utf8)[...])
      let h = d.finalize()
      out("\(a.label) (\"\(text)\") = \(h)")
      out(h == expected[a] ? " - verified correct\n" : " - INCORRECT RESULT!\n")
    }
  }

  /// -t: the time to digest 100000 blocks of 10000 bytes
  private func timeTrial() {
    let a = options.algorithm
    let blocks = 100000, size = 10000
    out("\(a.label) time trial. Digesting \(blocks) \(size)-byte blocks ... ")
    let block = (0..<size).map { UInt8(truncatingIfNeeded: $0) }
    var d = a.make()
    let clock = ContinuousClock()
    let start = clock.now
    for _ in 0..<blocks { d.update(block[...]) }
    let elapsed = start.duration(to: clock.now)
    let seconds = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
    let h = d.finalize()
    out("done\nDigest = \(h)\n")
    out("Time = \(seconds.formatted(.number.precision(.fractionLength(6)))) seconds\n")
    let rate = Double(blocks * size) / seconds / (1024 * 1024)
    out("Speed = \(rate.formatted(.number.precision(.fractionLength(6)))) MiB/second\n")
  }

  // MARK: md5sum

  private func runSum() {
    if options.cflag {
      checkSums()
      return
    }
    let files = options.args.isEmpty ? ["-"] : options.args
    let end : UInt8 = options.zflag ? 0 : 10
    for f in files {
      do {
        let fd = f == "-" ? FileDescriptor.standardInput : try FileDescriptor(forReading: f)
        defer { if f != "-" { try? fd.close() } }
        let h = try digest(of: fd)
        out(Array("\(h) \(options.bflag ? "*" : " ")\(f)".utf8) + [end])
      } catch {
        warnx("\(f): \(error)")
        status = 1
      }
    }
  }

  private func checkSums() {
    // (md5sum -c needs the names of files that have the checksums)
    if options.args.isEmpty {
      FileDescriptor.standardError.write("\(usage)\n")
      status = 1
      return
    }
    // The files of checksums are all read (and their lines examined) before any file is checked
    var entries : [(sum : String, name : String)] = []
    var improper = 0
    for f in options.args {
      let text : [UInt8]
      do {
        let fd = f == "-" ? FileDescriptor.standardInput : try FileDescriptor(forReading: f)
        defer { if f != "-" { try? fd.close() } }
        // (a directory has no lines)
        text = (try? fd.readToEnd()) ?? []
      } catch {
        warnx("\(f): \(error)")
        status = 1
        return
      }
      var lineno = 0
      // (the characters of a line are the bytes of it: the "\r" of a CRLF stays at the end of the name)
      let lines = String(decoding: text, as: UTF8.self).unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false)
      for ls in lines.dropLast(text.last == 10 || text.isEmpty ? 1 : 0) {
        lineno += 1
        if let e = parse(ls.map { Character($0) }) {
          entries.append(e)
        } else {
          improper += 1
          if options.wflag {
            warnx("\(f): \(lineno): improperly formatted \(options.algorithm.label) checksum line")
          }
        }
      }
    }
    var failed = 0
    for (sum, name) in entries {
      let fd : FileDescriptor
      do {
        fd = try FileDescriptor(forReading: name)
      } catch {
        // (the system shows a carriage return or tab in the name as `\r` or `\t`, with a space before it)
        let shown = name.replacing("\r", with: "\\r").replacing("\t", with: "\\t")
        warnx(" \(shown): \(error)")
        status = 1
        continue
      }
      defer { try? fd.close() }
      var ok = false
      if let h = try? digest(of: fd) { ok = h == sum.lowercased() }
      out("\(name): \(ok ? "OK" : "FAILED")\n")
      if !ok { failed += 1 }
    }
    if improper > 0 {
      warnx("WARNING: \(improper) line\(improper == 1 ? " is" : "s are") improperly formatted")
    }
    if failed > 0 {
      warnx("WARNING: \(failed) computed checksum\(failed == 1 ? "" : "s") did NOT match")
      status = 1
    }
  }

  /// The number of hexadecimal digits in a digest
  private var hexLength : Int {
    switch options.algorithm {
      case .md5: 32
      case .sha1: 40
      case .sha224: 56
      case .sha256: 64
      case .sha384: 96
      case .sha512: 128
    }
  }

  /// The checksum and file name in a line of a file of checksums: "checksum  name", "checksum *name", or
  /// "LABEL (name) = checksum"
  private func parse(_ line : [Character]) -> (String, String)? {
    let n = hexLength
    if line.count > n + 2, line[..<n].allSatisfy({ $0.isHexDigit }), line[n] == " ", line[n + 1] == " " || line[n + 1] == "*" {
      return (String(line[..<n]), String(line[(n + 2)...]))
    }
    let prefix = Array("\(options.algorithm.label) (")
    let suffix = Array(") = ")
    if line.count > prefix.count + suffix.count + n, Array(line[..<prefix.count]) == prefix,
       Array(line[(line.count - n - suffix.count)..<(line.count - n)]) == suffix,
       line[(line.count - n)...].allSatisfy({ $0.isHexDigit }) {
      return (String(line[(line.count - n)...]), String(line[prefix.count..<(line.count - n - suffix.count)]))
    }
    return nil
  }
}

/// The hexadecimal digits of bytes
func hex(_ b : [UInt8]) -> String {
  let digits = Array("0123456789abcdef")
  var s = ""
  s.reserveCapacity(b.count * 2)
  for x in b {
    s.append(digits[Int(x >> 4)])
    s.append(digits[Int(x & 15)])
  }
  return s
}
