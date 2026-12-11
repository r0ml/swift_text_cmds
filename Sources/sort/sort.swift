
// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2025
// from a file with the following notice:

/*-
 * SPDX-License-Identifier: BSD-2-Clause-FreeBSD
 *
 * Copyright (C) 2009 Gabor Kovesdan <gabor@FreeBSD.org>
 * Copyright (C) 2012 Oleg Moskalenko <mom040267@gmail.com>
 * All rights reserved.
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions
 * are met:
 * 1. Redistributions of source code must retain the above copyright
 *    notice, this list of conditions and the following disclaimer.
 * 2. Redistributions in binary form must reproduce the above copyright
 *    notice, this list of conditions and the following disclaimer in the
 *    documentation and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE AUTHOR AND CONTRIBUTORS ``AS IS'' AND
 * ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
 * IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
 * ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR OR CONTRIBUTORS BE LIABLE
 * FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
 * DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
 * OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
 * HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
 * LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
 * OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
 * SUCH DAMAGE.
 */
/*
 Differences from the system sort:
 - The sort is written afresh in Swift, after the sort of FreeBSD: all of the options are accepted, but the choice
   of the algorithm (--radixsort, --mergesort, --heapsort, --qsort), --parallel, --batch-size, --compress-program,
   -S and -T don't change how the sort is done: the lines are all read into memory and sorted with a stable sort.
 - --debug prints nothing extra.
 - The locale is asked for what the system does with it: ___mb_cur_max() (whether there are wide characters),
   localeconv() (the decimal point and thousands separator) and nl_langinfo() (the names of months), which still need
   an API in CMigration.  The order of strings is the one of collate().
 - The hash of the random sort (-R) is the SHA-256 of the seed and the key, as the system sort's is, so --random-source
   gives the same order.
 */

import CMigration

@main final class sort : ShellCommand {

  var usage : String = "Usage: sort [-bcCdfigMmnrsuz] [-kPOS1[,POS2] ... ] [+POS1 [-POS2]] [-S memsize] [-T tmpdir] [-t separator] [-o outfile] [--batch-size size] [--files0-from file] [--heapsort] [--mergesort] [--radixsort] [--qsort] [--mmap] [--parallel thread_no] [--human-numeric-sort] [--version-sort] [--random-sort [--random-source file]] [--compress-program program] [file ...]"

  static let version = "2.3-Apple (201)"

  // MARK: options

  /// The ordering options
  struct Mods {
    var b = false, d = false, f = false, g = false, i = false, M = false
    var n = false, R = false, r = false, V = false, h = false
    /// There is no ordering option (other than -b)
    var isEmpty : Bool { !(M || V || n || g || r || R || h || d || f || i) }
  }

  /// A key: the field and column of the start and the end (as -k says), and its ordering options
  struct KeySpec {
    var f1 = 0, c1 = 0, f2 = 0, c2 = 0
    var pos1b = false, pos2b = false
    var mods = Mods()
  }

  struct CommandOptions {
    var cflag = false, csilent = false, mflag = false, sflag = false, uflag = false, zflag = false
    var tflag = false
    var fieldSep : UInt32 = 0
    var kflag = false
    var complexSort = false
    var defaultMods = Mods()
    var keys : [KeySpec] = []
    var outfile : String?
    var randomSource : String?
    var needRandom = false
    var useMmap = false
    var compatibleBlanks = false
    var decimalPoint : UInt32? = Env.decimalPoint
    var thousandsSep : UInt32? = Env.thousandsSep
    var negativeSign : UInt32? = Env.negativeSign
    var inputFiles : [String] = []
  }

  var options : CommandOptions!

  /// The start of the hashes of the random sort
  var randomSeed = SHA256()

  /// The flags that exclude each other
  private static let exclusive : [Character] = ["M", "n", "g", "R", "h", "V"]

  /// Complains if an ordering flag is used with another that it can't be used with
  private func checkExclusive(_ c : Character, _ seen : inout [Bool]) {
    var foundOthers = false, foundThis = false
    var other = 0
    for (i, mec) in sort.exclusive.enumerated() {
      if mec != c {
        if seen[i] {
          if foundThis { errx(1, "\(c):\(mec): mutually exclusive flags") }
          foundOthers = true
          other = i
        }
      } else {
        if foundOthers { errx(1, "\(c):\(sort.exclusive[other]): mutually exclusive flags") }
        seen[i] = true
        foundThis = true
      }
    }
  }

  /// Sets an ordering option; false if it is not one
  private func setModifier(_ m : inout Mods, _ c : Character, _ o : inout CommandOptions) -> Bool {
    switch c {
      case "b": m.b = true
      case "d": m.d = true
      case "f": m.f = true
      case "g": m.g = true
      case "i": m.i = true
      case "R": m.R = true; o.needRandom = true
      case "M": m.M = true
      case "n": m.n = true
      case "r": m.r = true
      case "V": m.V = true
      case "h": m.h = true
      default: return false
    }
    o.complexSort = true
    return true
  }

  /// A position of -k: field, column and options
  private func parsePos(_ s : Substring, _ ks : inout KeySpec, _ seen : inout [Bool], second : Bool, _ o : inout CommandOptions) -> Bool {
    var rest = s
    let digits = rest.prefix(while: { $0.isASCII && $0.isNumber })
    guard !digits.isEmpty, let f = Int(digits) else { return false }
    rest = rest.dropFirst(digits.count)
    var c : Int?
    if rest.first == "." {
      let cd = rest.dropFirst().prefix(while: { $0.isASCII && $0.isNumber })
      guard !cd.isEmpty, let cv = Int(cd) else { return false }
      c = cv
      rest = rest.dropFirst(1 + cd.count)
    }
    let flags = rest
    guard flags.allSatisfy({ "bdfirMngRhV".contains($0) }) else { return false }
    if f == 0 {
      warnx("0 field in key specs: Undefined error: 0")
      return false
    }
    if second {
      ks.f2 = f
      ks.c2 = c ?? 0
    } else {
      ks.f1 = f
      if c == 0 {
        warnx("0 column in key specs: Undefined error: 0")
        return false
      }
      ks.c1 = c ?? 1
    }
    for fl in flags {
      checkExclusive(fl, &seen)
      if fl == "b" {
        if second { ks.pos2b = true } else { ks.pos1b = true }
      } else if !setModifier(&ks.mods, fl, &o) {
        return false
      }
    }
    return true
  }

  private func parseKey(_ s : String, _ o : inout CommandOptions) -> KeySpec? {
    var ks = KeySpec()
    var seen = [Bool](repeating: false, count: 6)
    if s.isEmpty { return nil }
    let parts = s.split(separator: ",", maxSplits: 1, omittingEmptySubsequences: false)
    if parts.count == 1 {
      return parsePos(parts[0], &ks, &seen, second: false, &o) ? ks : nil
    }
    if parts[0].isEmpty { return nil }
    guard parsePos(parts[0], &ks, &seen, second: false, &o) else { return nil }
    return parsePos(parts[1], &ks, &seen, second: true, &o) ? ks : nil
  }

  /// A position of the old +POS -POS: the field, the column, and the options
  private func parseObsolete(_ s : Substring) -> (Int, Int, String)? {
    var rest = s
    let digits = rest.prefix(while: { $0.isASCII && $0.isNumber })
    guard !digits.isEmpty, let f = Int(digits) else { return nil }
    rest = rest.dropFirst(digits.count)
    var c = 0
    if rest.first == "." {
      let cd = rest.dropFirst().prefix(while: { $0.isASCII && $0.isNumber })
      guard !cd.isEmpty, let cv = Int(cd) else { return nil }
      c = cv
      rest = rest.dropFirst(1 + cd.count)
    }
    guard rest.allSatisfy({ $0.isASCII && $0.isLetter }) else { return nil }
    return (f, c, String(rest))
  }

  /// The arguments, with +POS1 -POS2 as -kPOS1,POS2
  private func fixObsoleteKeys(_ args : [String]) -> [String] {
    var out = [String]()
    var i = 0
    while i < args.count {
      let a = args[i]
      i += 1
      if a == "--" {
        out.append(a)
        out.append(contentsOf: args[i...])
        return out
      }
      if a.count > 1, a.first == "+", let (f1, c1, s1) = parseObsolete(a.dropFirst()) {
        if i < args.count, args[i].first == "-", let (f2, c2, s2) = parseObsolete(args[i].dropFirst()) {
          i += 1
          out.append("-k\(f1 + 1).\(c1 + 1)\(s1),\(f2 + (c2 > 0 ? 1 : 0)).\(c2)\(s2)")
        } else {
          out.append("-k\(f1 + 1).\(c1 + 1)\(s1)")
        }
      } else {
        out.append(a)
      }
    }
    return out
  }

  func parseOptions() throws(CmdErr) -> CommandOptions {
    var o = CommandOptions()
    if Environment["GNUSORT_COMPATIBLE_BLANKS"] != nil { o.compatibleBlanks = true }
    let numericCompatible = Environment["GNUSORT_NUMERIC_COMPATIBILITY"] != nil

    let longOptions : [LongOption] = [
      .init("batch-size", .required_argument), .init("buffer-size", .required_argument),
      .init("check", .optional_argument), .init("compress-program", .required_argument),
      .init("debug", .no_argument), .init("dictionary-order", .no_argument),
      .init("field-separator", .required_argument), .init("files0-from", .required_argument),
      .init("general-numeric-sort", .no_argument), .init("heapsort", .no_argument),
      .init("help", .no_argument), .init("human-numeric-sort", .no_argument),
      .init("ignore-leading-blanks", .no_argument), .init("ignore-case", .no_argument),
      .init("ignore-nonprinting", .no_argument), .init("key", .required_argument),
      .init("merge", .no_argument), .init("mergesort", .no_argument), .init("mmap", .no_argument),
      .init("month-sort", .no_argument), .init("numeric-sort", .no_argument),
      .init("output", .required_argument), .init("parallel", .required_argument),
      .init("qsort", .no_argument), .init("radixsort", .no_argument),
      .init("random-sort", .no_argument), .init("random-source", .required_argument),
      .init("reverse", .no_argument), .init("sort", .required_argument), .init("stable", .no_argument),
      .init("temporary-directory", .required_argument), .init("unique", .no_argument),
      .init("version", .no_argument), .init("version-sort", .no_argument),
      .init("zero-terminated", .no_argument),
    ]
    let go = BSDGetopt_long("bcCdfghik:Mmno:RrsS:t:T:uVz", longOptions, fixObsoleteKeys(Array(CommandLine.arguments.dropFirst())))

    /// The ordering option that a name stands for
    func letter(_ k : String) -> Character? {
      switch k {
        case "b", "ignore-leading-blanks": "b"
        case "d", "dictionary-order": "d"
        case "f", "ignore-case": "f"
        case "g", "general-numeric-sort": "g"
        case "h", "human-numeric-sort": "h"
        case "i", "ignore-nonprinting": "i"
        case "M", "month-sort": "M"
        case "n", "numeric-sort": "n"
        case "R", "random-sort": "R"
        case "r", "reverse": "r"
        case "V", "version-sort": "V"
        default: nil
      }
    }

    var mutual = [Bool](repeating: false, count: 6)
    var extraFiles : [String] = []
    var haveFiles0 = false
    do throws(CmdErr) {
      while let (k, v) = try go.getopt_long() {
        if let c = letter(k) {
          checkExclusive(c, &mutual)
          var m = o.defaultMods
          _ = setModifier(&m, c, &o)
          o.defaultMods = m
          continue
        }
        switch k {
          case "c", "C", "check":
            o.cflag = true
            if k == "C" {
              o.csilent = true
            } else if k == "check" && !v.isEmpty {
              if v == "diagnose-first" {
              } else if v == "silent" || v == "quiet" {
                o.csilent = true
              } else {
                errx(2, "Unknown feature: \(v)")
              }
            }
          case "k", "key":
            o.complexSort = true
            o.kflag = true
            guard let ks = parseKey(v, &o) else { errx(2, "-k \(v): Invalid argument") }
            o.keys.append(ks)
          case "m", "merge": o.mflag = true
          case "o", "output": o.outfile = v
          case "s", "stable": o.sflag = true
          case "S", "buffer-size":
            // (the size is only checked)
            let digits = v.prefix(while: { $0.isASCII && $0.isNumber })
            let suffix = v.dropFirst(digits.count)
            if digits.isEmpty {
              warnx("Wrong memory buffer specification: Invalid argument")
            } else if suffix.count > 1 || (suffix.count == 1 && !"%bKMGTPEZY".contains(suffix.first!)) {
              warnx("\(v): Invalid argument")
            }
          case "T", "temporary-directory": break
          case "t", "field-separator":
            var vv = Substring(v)
            while vv.count > 1 {
              if vv.first != "\\" { errx(2, "\(v): Invalid argument") }
              vv = vv.dropFirst()
              if vv.first == "0" {
                vv = "\0"
                break
              }
            }
            o.tflag = true
            o.fieldSep = vv.unicodeScalars.first?.value ?? 0
            if !numericCompatible {
              if o.decimalPoint == o.fieldSep { o.decimalPoint = nil }
              if o.thousandsSep == o.fieldSep { o.thousandsSep = nil }
              if o.negativeSign == o.fieldSep { o.negativeSign = nil }
            }
          case "u", "unique":
            o.uflag = true
            // (a stable sort, for the right lines of the same key)
            o.sflag = true
          case "z", "zero-terminated": o.zflag = true
          case "sort":
            let names : [String : Character] = ["general-numeric": "g", "human-numeric": "h", "numeric": "n", "month": "M", "random": "R"]
            guard let c = names[v] else {
              if v.isEmpty { break }
              errx(2, "Unknown feature: \(v)")
            }
            checkExclusive(c, &mutual)
            var m = o.defaultMods
          _ = setModifier(&m, c, &o)
          o.defaultMods = m
          case "mmap": o.useMmap = true
          case "parallel", "qsort", "mergesort", "heapsort", "radixsort", "compress-program", "debug": break
          case "random-source": o.randomSource = v
          case "files0-from":
            haveFiles0 = true
            do {
              let fd = try FileDescriptor(forReading: v)
              defer { try? fd.close() }
              let data = try fd.readToEnd()
              for name in data.split(separator: 0, omittingEmptySubsequences: true) {
                extraFiles.append(String(decoding: name, as: UTF8.self))
              }
            } catch {
              errx(2, "\(v): \(error)")
            }
          case "batch-size":
            if Int(v) == nil { errx(2, "--batch-size: Invalid argument") }
          case "version":
            print(sort.version)
            exit(0)
          case "help":
            print(usage)
            exit(0)
          default: throw CmdErr(2)
        }
      }
    } catch {
      // (a bad option is a usage error: 2)
      throw CmdErr(error.code == 1 ? 2 : error.code, error.message)
    }
    o.inputFiles = haveFiles0 ? extraFiles + go.remaining : go.remaining

    if o.cflag && o.mflag { errx(1, "m:c: mutually exclusive flags") }

    if o.keys.isEmpty {
      var k = KeySpec()
      k.c1 = 1
      k.pos1b = o.defaultMods.b
      k.pos2b = o.defaultMods.b
      k.mods = o.defaultMods
      o.keys.append(k)
    }
    for i in 0..<o.keys.count {
      if o.keys[i].mods.isEmpty && !o.keys[i].pos1b && !o.keys[i].pos2b {
        o.keys[i].pos1b = o.defaultMods.b
        o.keys[i].pos2b = o.defaultMods.b
        o.keys[i].mods = o.defaultMods
      }
    }
    return o
  }
}
