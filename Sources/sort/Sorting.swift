// Written by Robert "r0ml" Lefkowitz <code@liberally.net> in 2026, after the sort of FreeBSD
//
// The keys of the lines (cutting the fields, as -k says), how they compare, and the sorting, checking and merging.

import CMigration

/// The value of a key, in the form that is compared
enum KeyValue {
  case string([UInt8])
  case number(Number)
  case general(General?)
  case month(Int)
  case version([UInt8])
  case hash([UInt8])
}

/// A line, and the values of its keys
struct Line {
  var bytes : [UInt8]
  var keys : [KeyValue]
  var index : Int
}

extension sort {

  // MARK: cutting the fields

  /// The position where the field `fields` starts (the number of fields to skip is `fields` - 1)
  private func skipFieldsToStart(_ s : [UInt32], _ fields : Int) -> (Int, Bool) {
    if fields < 2 { return (0, s.isEmpty) }
    var fields = fields
    if !options.tflag {
      var cpos = 0
      var pb = true
      while cpos < s.count {
        let blank = isFieldBlank(s[cpos], options.compatibleBlanks)
        if blank && !pb {
          fields -= 1
          if fields <= 1 { return (cpos, false) }
        }
        pb = blank
        cpos += 1
      }
      return (cpos, fields > 1)
    }
    var cpos = 0
    while cpos < s.count {
      if s[cpos] == options.fieldSep {
        fields -= 1
        if fields <= 1 { return (cpos + 1, false) }
      }
      cpos += 1
    }
    return (cpos, fields > 1)
  }

  /// The position of the column `cols` of the field that starts at `start`
  private func skipColsToStart(_ s : [UInt32], _ cols : Int, _ start : Int, skipBlanks : Bool) -> (Int, Bool) {
    if cols < 1 { return (s.count + 1, false) }
    var start = start
    var cols = cols
    if skipBlanks { while start < s.count && isBlank(s[start]) { start += 1 } }
    while start < s.count && cols > 1 {
      cols -= 1
      start += 1
    }
    return (start, start >= s.count)
  }

  /// The end of the key
  private func findFieldEnd(_ s : [UInt32], _ ks : KeySpec) -> Int {
    if ks.f2 == 0 { return s.count + 1 }
    var nextFieldStart : Int
    var emptyField : Bool
    if ks.c2 == 0 {
      (nextFieldStart, emptyField) = skipFieldsToStart(s, ks.f2 + 1)
      if nextFieldStart > 0 && options.tflag && options.fieldSep == s[nextFieldStart - 1] { nextFieldStart -= 1 }
    } else {
      (nextFieldStart, emptyField) = skipFieldsToStart(s, ks.f2)
    }
    if emptyField || nextFieldStart >= s.count { return s.count + 1 }
    if ks.c2 != 0 {
      var (posEnd, _) = skipColsToStart(s, ks.c2, nextFieldStart, skipBlanks: ks.pos2b)
      if posEnd < s.count { posEnd += 1 }
      return posEnd
    }
    return nextFieldStart
  }

  /// The characters of the line that the key is
  private func cutField(_ s : [UInt32], _ ks : KeySpec) -> [UInt32] {
    let (fieldStart, emptyField) = skipFieldsToStart(s, ks.f1)
    var emptyKey = emptyField
    var keyStart = 0
    if !emptyField {
      (keyStart, emptyKey) = skipColsToStart(s, ks.c1, fieldStart, skipBlanks: ks.pos1b)
    }
    if emptyKey { return [] }
    let keyEnd = findFieldEnd(s, ks)
    let n = keyEnd < keyStart ? 0 : keyEnd - keyStart
    if n == 0 { return [] }
    return Array(s[keyStart..<min(s.count, keyStart + n)])
  }

  // MARK: the values of keys

  /// The change that the ordering options make
  private func transform(_ s : [UInt32], _ m : Mods) -> [UInt32] {
    var r = s
    if m.d { r = dictionaryOrder(r) } else if m.i { r = ignoreNonprinting(r) }
    if m.f || m.M { r = ignoreCase(r) }
    return r
  }

  /// The value of a key of a line
  private func keyValue(_ s : [UInt32], _ m : Mods) -> KeyValue {
    if m.n || m.h {
      return .number(readNumber(s, options.thousandsSep, options.decimalPoint, options.negativeSign))
    }
    if m.g { return .general(readGeneral(s)) }
    if m.M { return .month(monthScore(s)) }
    if m.R {
      var b = [UInt8]()
      if Env.wide {
        for c in s { for i in 0..<4 { b.append(UInt8(truncatingIfNeeded: c >> (8 * UInt32(i)))) } }
      } else {
        b = encode(s[...])
      }
      var h = seed
      h.update(b)
      return .hash(h.finalize())
    }
    if m.V { return .version(encode(s[...])) }
    return .string(encode(s[...]))
  }

  /// The values of the keys of a line
  func makeKeys(_ bytes : [UInt8]) -> [KeyValue] {
    let chars = decode(bytes)
    if options.kflag {
      return options.keys.map { ks in keyValue(transform(cutField(chars, ks), ks.mods), ks.mods) }
    }
    let m = options.defaultMods
    var r = chars
    if m.b { r = ignoreLeadingBlanks(r) }
    return [keyValue(transform(r, m), m)]
  }

  // MARK: comparing

  /// How two values of a key compare
  private func compare(_ a : KeyValue, _ b : KeyValue, _ m : Mods) -> Int {
    switch (a, b) {
      case (.number(let x), .number(let y)): return compareNumbers(x, y, suffix: m.h && !m.n)
      case (.general(let x), .general(let y)): return compareGeneral(x, y)
      case (.month(let x), .month(let y)): return x < y ? -1 : x > y ? 1 : 0
      case (.version(let x), .version(let y)): return versionCompare(x, y)
      case (.hash(let x), .hash(let y)): return compareBytes(x, y)
      case (.string(let x), .string(let y)): return collateBytes(x, y)
      default: return 0
    }
  }

  /// How two lines compare, by their keys and then (unless the sort is stable) by the whole line
  func compareLines(_ a : Line, _ b : Line) -> Int {
    for (i, ks) in options.keys.enumerated() {
      let r = ks.mods.r ? compare(b.keys[i], a.keys[i], ks.mods) : compare(a.keys[i], b.keys[i], ks.mods)
      if r != 0 { return r }
    }
    if !options.sflag && options.complexSort {
      return options.defaultMods.r ? collateBytes(b.bytes, a.bytes) : collateBytes(a.bytes, b.bytes)
    }
    return 0
  }

  // MARK: the input

  /// The lines of the files (the standard input is "-")
  private func readLines(_ f : String) throws(CmdErr) -> [[UInt8]] {
    let term : UInt8 = options.zflag ? 0 : 10
    // --mmap: a regular file is mapped (anything else is read, and that finds the errors)
    if options.useMmap && f != "-", let mapped = try? MappedFile(forReading: f), mapped.count > 0 {
      return mapped.withSpan { (b : Span<UInt8>) -> [[UInt8]] in
        var lines = [[UInt8]]()
        var line = [UInt8]()
        var pending = false
        for i in 0..<b.count {
          if b[i] == term {
            lines.append(line)
            line = []
            pending = false
          } else {
            line.append(b[i])
            pending = true
          }
        }
        if pending { lines.append(line) }
        return lines
      }
    }
    let data : [UInt8]
    do {
      let fd = f == "-" ? FileDescriptor.standardInput : try FileDescriptor(forReading: f)
      defer { if f != "-" { try? fd.close() } }
      data = try fd.readToEnd()
    } catch {
      throw CmdErr(2, "\(error)")
    }
    var lines = [[UInt8]]()
    var start = 0
    for (i, c) in data.enumerated() where c == term {
      lines.append(Array(data[start..<i]))
      start = i + 1
    }
    if start < data.count { lines.append(Array(data[start...])) }
    return lines
  }

  private func makeLines(_ raw : [[UInt8]], from : Int = 0) -> [Line] {
    raw.enumerated().map { Line(bytes: $1, keys: makeKeys($1), index: from + $0) }
  }

  // MARK: the random seed

  /// The hash that starts the hash of every key of the random sort
  var seed : SHA256 { randomSeed }

  func readSeed() throws(CmdErr) -> SHA256 {
    var bytes = [UInt8](repeating: 0, count: 32)
    var used = 32
    if let source = options.randomSource {
      let fd : FileDescriptor
      do { fd = try FileDescriptor(forReading: source) } catch { errx(66, "open: \(source): \(error)") }
      defer { try? fd.close() }
      let st = try? fd.stat()
      if st?.type == .regular {
        let size = Int(st?.size ?? 0)
        if size > 32 { errx(64, "random seed is too large (\(size) > 32)!") }
        if size < 1 { errx(64, "random seed is too small (0 bytes)") }
        let data = (try? fd.readToEnd()) ?? []
        used = min(data.count, size)
        for i in 0..<used { bytes[i] = data[i] }
      } else if st?.type == .characterSpecial {
        var g = SystemRandomNumberGenerator()
        for i in 0..<32 { bytes[i] = UInt8.random(in: 0...255, using: &g) }
      } else {
        errx(64, "random seed isn't a regular file or /dev/random: Undefined error: 0")
      }
    } else {
      var g = SystemRandomNumberGenerator()
      for i in 0..<32 { bytes[i] = UInt8.random(in: 0...255, using: &g) }
    }
    var h = SHA256()
    h.update(Array(bytes[0..<used]))
    return h
  }

  // MARK: running

  func runCommand() throws(CmdErr) {
    if options.needRandom { randomSeed = try readSeed() }
    let files = options.inputFiles.isEmpty ? ["-"] : options.inputFiles
    var result = 0

    if options.cflag {
      result = try check(files[0])
    } else if options.mflag {
      var lists = [[Line]]()
      var n = 0
      for f in files {
        let l = makeLines(try readLines(f), from: n)
        n += l.count
        lists.append(l)
      }
      try output(merge(lists))
    } else {
      var all = [Line]()
      for f in files { all += makeLines(try readLines(f), from: all.count) }
      all.sort { a, b in
        let c = compareLines(a, b)
        return c < 0 || (c == 0 && a.index < b.index)
      }
      try output(unique(all))
    }
    if result != 0 { throw CmdErr(result) }
  }

  /// With -u, the first of the lines that have the same key
  private func unique(_ lines : [Line]) -> [Line] {
    guard options.uflag else { return lines }
    var out = [Line]()
    for l in lines {
      if let last = out.last, compareLines(last, l) == 0 { continue }
      out.append(l)
    }
    return out
  }

  /// The files of lines that are in order, as one (with equal lines of the first files first)
  private func merge(_ lists : [[Line]]) -> [Line] {
    var heads = [Int](repeating: 0, count: lists.count)
    var out = [Line]()
    while true {
      var best : Int?
      for i in 0..<lists.count where heads[i] < lists[i].count {
        if let b = best {
          if compareLines(lists[i][heads[i]], lists[b][heads[b]]) < 0 { best = i }
        } else {
          best = i
        }
      }
      guard let b = best else { break }
      let l = lists[b][heads[b]]
      heads[b] += 1
      if options.uflag, let last = out.last, compareLines(last, l) == 0 { continue }
      out.append(l)
    }
    return out
  }

  /// With -c (or -C): 0 if the file is in order, otherwise 1 (and the line where it isn't is shown)
  private func check(_ f : String) throws(CmdErr) -> Int {
    let lines = makeLines(try readLines(f))
    var prev : Line?
    for (n, l) in lines.enumerated() {
      if let p = prev {
        let c = compareLines(p, l)
        if c > 0 || (options.uflag && c == 0) {
          if !options.csilent {
            let text = String(decoding: l.bytes, as: UTF8.self)
            FileDescriptor.standardError.write("\(programName): \(f):\(n + 1): disorder: \(text)\n")
          }
          return 1
        }
      }
      prev = l
    }
    return 0
  }

  /// Writes the lines to the standard output, or the file of -o
  private func output(_ lines : [Line]) throws(CmdErr) {
    let term : UInt8 = options.zflag ? 0 : 10
    var out = [UInt8]()
    for l in lines {
      out.append(contentsOf: l.bytes)
      out.append(term)
    }
    do {
      if let o = options.outfile {
        let fd = try FileDescriptor.open(o, .writeOnly, options: [.create, .truncate], permissions: [.ownerReadWrite, .groupReadWrite, .otherReadWrite])
        defer { try? fd.close() }
        try fd.writeAll(out)
      } else {
        try FileDescriptor.standardOutput.writeAll(out)
      }
    } catch {
      throw CmdErr(2, "\(error)")
    }
  }
}
