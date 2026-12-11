// Written by Robert "r0ml" Lefkowitz <code@liberally.net> in 2026, after the sort of FreeBSD (coll.c, bwstring.c, vsort.c)
//
// The characters of lines, the changes that the ordering options make to them, and the comparisons of keys.

import CMigration

// for ___mb_cur_max, localeconv and nl_langinfo (what the locale says about characters, numbers and months)
import Darwin

/// What the locale says
enum Env {
  /// Whether the locale has characters of more than one byte
  static let wide = Darwin.___mb_cur_max() > 1

  /// The first character of a string of the locale (as a C string), or nil if it is empty
  private static func first(_ p : UnsafeMutablePointer<CChar>?) -> UInt32? {
    guard let p, p.pointee != 0 else { return nil }
    let s = String(cString: p)
    return wide ? s.unicodeScalars.first?.value : UInt32(s.utf8.first ?? 0)
  }

  static let decimalPoint : UInt32 = first(Darwin.localeconv().pointee.decimal_point) ?? 0x2e
  static let thousandsSep : UInt32? = first(Darwin.localeconv().pointee.thousands_sep)
  static let negativeSign : UInt32 = first(Darwin.localeconv().pointee.negative_sign) ?? 0x2d

  /// The abbreviations of the names of months, in capitals
  static let months : [[UInt32]] = (0..<12).map { i in
    let s = String(cString: Darwin.nl_langinfo(nl_item(Int(ABMON_1) + i)))
    return decode(Array(s.utf8)).map { toUpper($0) }
  }
}

// MARK: characters of a line

/// Characters that are not valid UTF-8 (in a locale with wide characters) are the byte, plus this
private let rawByte : UInt32 = 0x110000

/// The characters of a line: bytes, or in a locale with wide characters the Unicode characters (with the bytes that are
/// not UTF-8 as characters of their own)
func decode(_ b : [UInt8]) -> [UInt32] {
  if !Env.wide { return b.map { UInt32($0) } }
  var r = [UInt32]()
  r.reserveCapacity(b.count)
  var i = 0
  while i < b.count {
    let c = b[i]
    if c < 0x80 { r.append(UInt32(c)); i += 1; continue }
    let need = c >= 0xF0 ? 4 : c >= 0xE0 ? 3 : c >= 0xC0 ? 2 : 1
    if need > 1 && i + need <= b.count,
       let s = String(validating: b[i..<(i + need)], as: UTF8.self)?.unicodeScalars, s.count == 1 {
      r.append(s.first!.value)
      i += need
    } else {
      r.append(rawByte + UInt32(c))
      i += 1
    }
  }
  return r
}

/// The bytes of characters
func encode(_ c : ArraySlice<UInt32>) -> [UInt8] {
  if !Env.wide { return c.map { UInt8(truncatingIfNeeded: $0) } }
  var r = [UInt8]()
  r.reserveCapacity(c.count)
  for x in c {
    if x >= rawByte { r.append(UInt8(truncatingIfNeeded: x - rawByte)) }
    else if x < 0x80 { r.append(UInt8(x)) }
    else if let s = Unicode.Scalar(x) { r.append(contentsOf: Array(String(Character(s)).utf8)) }
  }
  return r
}

func isBlank(_ c : UInt32) -> Bool {
  if c == 0x20 || c == 0x09 { return true }
  if !Env.wide || c < 0x80 || c >= rawByte { return false }
  guard let s = Unicode.Scalar(c) else { return false }
  return s.properties.generalCategory == .spaceSeparator && c != 0xA0 && c != 0x2007 && c != 0x202F
}

/// Blank characters are separators of fields (and, with GNUSORT_COMPATIBLE_BLANKS, all white space)
func isFieldBlank(_ c : UInt32, _ compatibleBlanks : Bool) -> Bool {
  if isBlank(c) { return true }
  if compatibleBlanks { return c == 0x0a || c == 0x0b || c == 0x0c || c == 0x0d }
  return false
}

func isAlnum(_ c : UInt32) -> Bool {
  if c < 0x80 { return (c >= 0x30 && c <= 0x39) || (c >= 0x41 && c <= 0x5a) || (c >= 0x61 && c <= 0x7a) }
  guard Env.wide, c < rawByte, let s = Unicode.Scalar(c) else { return false }
  return s.properties.isAlphabetic || s.properties.numericType == .decimal
}

func isPrint(_ c : UInt32) -> Bool {
  if c < 0x80 { return c >= 0x20 && c < 0x7f }
  guard Env.wide, c < rawByte, let s = Unicode.Scalar(c) else { return false }
  switch s.properties.generalCategory {
    case .control, .format, .surrogate, .privateUse, .unassigned, .lineSeparator, .paragraphSeparator: return false
    default: return true
  }
}

func isDigit(_ c : UInt32) -> Bool { c >= 0x30 && c <= 0x39 }

func toUpper(_ c : UInt32) -> UInt32 {
  if c < 0x80 { return (c >= 0x61 && c <= 0x7a) ? c - 32 : c }
  guard Env.wide, c < rawByte, let s = Unicode.Scalar(c) else { return c }
  let m = s.properties.uppercaseMapping.unicodeScalars
  return m.count == 1 ? m.first!.value : c
}

// MARK: the changes of the ordering options

/// -b: without the blanks at the start
func ignoreLeadingBlanks(_ s : [UInt32]) -> [UInt32] {
  Array(s.drop(while: { isBlank($0) }))
}

/// -d: only blanks and alphanumeric characters
func dictionaryOrder(_ s : [UInt32]) -> [UInt32] {
  s.filter { isAlnum($0) || isBlank($0) }
}

/// -i: only printable characters
func ignoreNonprinting(_ s : [UInt32]) -> [UInt32] {
  s.filter { isPrint($0) }
}

/// -f (and -M): in capitals
func ignoreCase(_ s : [UInt32]) -> [UInt32] {
  s.map { toUpper($0) }
}

// MARK: comparisons

/// Compares two strings as the locale collates them
func collateBytes(_ a : [UInt8], _ b : [UInt8]) -> Int {
  if Env.wide {
    if !a.contains(0) && !b.contains(0) {
      let r = collate(a, b)
      return r < 0 ? -1 : r > 0 ? 1 : 0
    }
    // (a string that has NUL bytes is compared a piece at a time, the pieces that the NULs end)
    let pa = a.split(separator: 0, omittingEmptySubsequences: false)
    let pb = b.split(separator: 0, omittingEmptySubsequences: false)
    for (x, y) in zip(pa, pb) {
      let r = collate(Array(x), Array(y))
      if r != 0 { return r < 0 ? -1 : 1 }
    }
    return pa.count < pb.count ? -1 : pa.count > pb.count ? 1 : 0
  }
  return compareBytes(a, b)
}

func compareBytes(_ a : [UInt8], _ b : [UInt8]) -> Int {
  let n = min(a.count, b.count)
  for i in 0..<n where a[i] != b[i] { return a[i] < b[i] ? -1 : 1 }
  return a.count < b.count ? -1 : a.count > b.count ? 1 : 0
}

/// A number, as -n and -h see it: the sign, the digits before the decimal point (with no leading zeros) and after it (with
/// no trailing zeros), and the suffix
struct Number {
  var sign = 0
  var main : [UInt32] = []
  var frac : [UInt32] = []
  var si : UInt8 = 0
}

private let maxNumSize = 128

/// The number at the start of a string (read_number of the system sort)
func readNumber(_ s : [UInt32], _ thousands : UInt32?, _ decimal : UInt32?, _ negative : UInt32?) -> Number {
  var n = Number()
  var i = 0
  func at(_ i : Int) -> UInt32 { i < s.count ? s[i] : 0 }
  while i < s.count && isBlank(s[i]) { i += 1 }
  if let negative, at(i) == negative {
    n.sign = -1
    i += 1
  }
  while at(i) == 0x30 { i += 1 }
  var prevThousand = false
  while i < s.count && n.main.count < maxNumSize {
    let c = s[i]
    if isDigit(c) {
      n.main.append(c)
      i += 1
      prevThousand = false
    } else if let thousands, !prevThousand, c == thousands {
      i += 1
      prevThousand = true
    } else {
      break
    }
  }
  if let decimal, at(i) == decimal {
    i += 1
    while i < s.count && isDigit(s[i]) && n.frac.count < maxNumSize {
      n.frac.append(s[i])
      i += 1
    }
    while n.frac.last == 0x30 { n.frac.removeLast() }
  }
  switch at(i) {
    case 0x6b, 0x4b: n.si = 1
    case 0x4d: n.si = 2
    case 0x47: n.si = 3
    case 0x54: n.si = 4
    case 0x50: n.si = 5
    case 0x45: n.si = 6
    case 0x5a: n.si = 7
    case 0x59: n.si = 8
    default: n.si = 0
  }
  if n.main.count + n.frac.count == 0 { n.sign = 0 }
  return n
}

private func compareDigits(_ a : [UInt32], _ b : [UInt32]) -> Int {
  let n = min(a.count, b.count)
  for i in 0..<n where a[i] != b[i] { return a[i] < b[i] ? -1 : 1 }
  return a.count < b.count ? -1 : a.count > b.count ? 1 : 0
}

/// The value of the digits before the decimal point, if it fits (the system sort goes by it first)
private func smallValue(_ d : [UInt32]) -> UInt64? {
  var v : UInt64 = 0
  for c in d {
    let (m, o1) = v.multipliedReportingOverflow(by: 10)
    let (a, o2) = m.addingReportingOverflow(UInt64(c - 0x30))
    if o1 || o2 { return nil }
    v = a
  }
  return v == UInt64.max ? nil : v
}

/// Compares two numbers (-n, and with the suffix -h)
func compareNumbers(_ n1 : Number, _ n2 : Number, suffix : Bool) -> Int {
  let e1 = n1.main.count + n1.frac.count == 0
  let e2 = n2.main.count + n2.frac.count == 0
  // First by the values of the digits before the decimal point, when they are small (the system sort does this, and
  // so the zeros that follow a thousands separator don't count)
  if let v1 = smallValue(n1.main), let v2 = smallValue(n2.main) {
    if e1 && e2 { return 0 }
    let neg1 = n1.sign < 0, neg2 = n2.sign < 0
    if neg1 && !neg2 { return -1 }
    if neg2 && !neg1 { return 1 }
    if e1 { return neg2 ? 1 : -1 }
    if e2 { return neg1 ? -1 : 1 }
    if suffix {
      let c = Int(n1.si) - Int(n2.si)
      if c != 0 { return neg1 ? -(c < 0 ? -1 : 1) : (c < 0 ? -1 : 1) }
    }
    if v1 < v2 { return neg1 ? 1 : -1 }
    if v1 > v2 { return neg1 ? -1 : 1 }
  }
  if e1 && e2 { return 0 }
  // the signs decide it if they are not the same
  if n1.sign < 0 && n2.sign >= 0 { return -1 }
  if n1.sign >= 0 && n2.sign < 0 { return 1 }
  if e1 { return n2.sign < 0 ? 1 : -1 }
  if e2 { return n1.sign < 0 ? -1 : 1 }
  if suffix {
    let c = Int(n1.si) - Int(n2.si)
    if c != 0 { return n1.sign < 0 ? -(c < 0 ? -1 : 1) : (c < 0 ? -1 : 1) }
  }
  var c : Int
  if n1.main.count < n2.main.count { c = -1 }
  else if n1.main.count > n2.main.count { c = 1 }
  else { c = compareDigits(n1.main, n2.main) }
  if c == 0 { c = compareDigits(n1.frac, n2.frac) }
  if c == 0 { return 0 }
  if n1.sign < 0 && n2.sign < 0 { c = -c }
  return c
}

/// The general number at the start of a string (-g): what strtold reads, or nil if there is none
func readGeneral(_ s : [UInt32]) -> General? {
  var i = 0
  while i < s.count && isBlank(s[i]) { i += 1 }
  let start = i
  // (the text as ASCII, up to the first character that cannot be part of a number)
  var t = [UInt8]()
  var j = i
  while j < s.count && s[j] < 0x80 && t.count < 4096 { t.append(UInt8(s[j])); j += 1 }
  var p = 0
  func at(_ k : Int) -> UInt8 { k < t.count ? t[k] : 0 }
  func lower(_ c : UInt8) -> UInt8 { (c >= 0x41 && c <= 0x5a) ? c + 32 : c }
  func matches(_ k : Int, _ w : String) -> Bool {
    let u = Array(w.utf8)
    for (x, c) in u.enumerated() where lower(at(k + x)) != c { return false }
    return true
  }
  var neg = false
  if at(p) == 0x2b || at(p) == 0x2d { neg = at(p) == 0x2d; p += 1 }
  if matches(p, "infinity") || matches(p, "inf") { return General(value: neg ? -Double.infinity : Double.infinity, overflow: false) }
  if matches(p, "nan") { return General(value: Double.nan, overflow: false) }
  var q = p
  var text = neg ? "-" : ""
  if at(q) == 0x30 && lower(at(q + 1)) == 0x78 {
    // a hexadecimal number
    var k = q + 2
    var digits = 0
    func isHex(_ c : UInt8) -> Bool { (c >= 0x30 && c <= 0x39) || (lower(c) >= 0x61 && lower(c) <= 0x66) }
    while isHex(at(k)) { k += 1; digits += 1 }
    if at(k) == 0x2e { k += 1; while isHex(at(k)) { k += 1; digits += 1 } }
    if digits > 0 {
      if lower(at(k)) == 0x70 {
        var e = k + 1
        if at(e) == 0x2b || at(e) == 0x2d { e += 1 }
        if isDigit(UInt32(at(e))) { while isDigit(UInt32(at(e))) { e += 1 }; k = e }
      }
      text += String(decoding: t[q..<k], as: UTF8.self).lowercased()
      if !text.contains("p") { text += "p0" }
      return Double(text).map { General(value: $0, overflow: $0.isInfinite) }
    }
    // (just the "0")
    q += 1
    return Double(text + "0").map { General(value: $0, overflow: false) }
  }
  var digits = 0
  var k = q
  while isDigit(UInt32(at(k))) { k += 1; digits += 1 }
  if at(k) == 0x2e { k += 1; while isDigit(UInt32(at(k))) { k += 1; digits += 1 } }
  if digits == 0 { _ = start; return nil }
  if lower(at(k)) == 0x65 {
    var e = k + 1
    if at(e) == 0x2b || at(e) == 0x2d { e += 1 }
    if isDigit(UInt32(at(e))) { while isDigit(UInt32(at(e))) { e += 1 }; k = e }
  }
  text += String(decoding: t[q..<k], as: UTF8.self)
  return Double(text).map { General(value: $0, overflow: $0.isInfinite) }
}

/// The value of a general number; `overflow` if it was too large to be a number (which is not an infinity that is written)
struct General {
  var value : Double
  var overflow : Bool
}

/// How the numbers of -g compare: the strings that are not numbers first, then the NaNs, then the others (with the
/// numbers that are too large after the infinities that are written)
func compareGeneral(_ a : General?, _ b : General?) -> Int {
  guard let a else { return b == nil ? 0 : -1 }
  guard let b else { return 1 }
  let d1 = a.value, d2 = b.value
  if d1.isNaN { return d2.isNaN ? 0 : -1 }
  if d2.isNaN { return 1 }
  func order() -> Int { d1 < d2 ? -1 : d1 > d2 ? 1 : 0 }
  if a.overflow || b.overflow {
    let hm1 = a.overflow && d1 < 0, hm2 = b.overflow && d2 < 0
    if hm1 { return hm2 ? order() : -1 }
    if hm2 { return 1 }
    let hp1 = a.overflow && d1 > 0, hp2 = b.overflow && d2 > 0
    if hp1 { return hp2 ? order() : 1 }
    if hp2 { return -1 }
  }
  return order()
}

/// -M: the number of the month that the string starts with (0 if it doesn't)
func monthScore(_ s : [UInt32]) -> Int {
  var i = 0
  while i < s.count && isBlank(s[i]) { i += 1 }
  let rest = s[i...]
  for m in stride(from: 11, through: 0, by: -1) {
    let name = Env.months[m]
    if !name.isEmpty && rest.starts(with: name) { return m + 1 }
  }
  return 0
}

// MARK: version sort

private func isDigitC(_ c : UInt8) -> Bool { c >= 0x30 && c <= 0x39 }
private func isAlphaC(_ c : UInt8) -> Bool { (c >= 0x41 && c <= 0x5a) || (c >= 0x61 && c <= 0x7a) }
private func isAlnumC(_ c : UInt8) -> Bool { isDigitC(c) || isAlphaC(c) }

/// The length of the part of a version before its suffix
private func findSuffix(_ s : ArraySlice<UInt8>) -> Int {
  var sfx = false
  var expectAlpha = false
  var len = 0
  var clen = 0
  for c in s {
    if expectAlpha {
      expectAlpha = false
      if !isAlphaC(c) && c != 0x7e { sfx = false }
    } else if c == 0x2e {
      expectAlpha = true
      if !sfx { sfx = true; len = clen }
    } else if !isAlnumC(c) && c != 0x7e {
      sfx = false
    }
    clen += 1
  }
  return sfx ? len : clen
}

private func cmpChars(_ c1 : UInt8, _ c2 : UInt8) -> Int {
  if c1 == c2 { return 0 }
  if c1 == 0x7e { return -1 }
  if c2 == 0x7e { return 1 }
  if isDigitC(c1) || c1 == 0 { return (isDigitC(c2) || c2 == 0) ? 0 : -1 }
  if isDigitC(c2) || c2 == 0 { return 1 }
  if isAlphaC(c1) { return isAlphaC(c2) ? Int(c1) - Int(c2) : -1 }
  if isAlphaC(c2) { return 1 }
  return Int(c1) - Int(c2)
}

private func cmpVersions(_ s1 : ArraySlice<UInt8>, _ s2 : ArraySlice<UInt8>) -> Int {
  var i1 = s1.startIndex, i2 = s2.startIndex
  let e1 = s1.endIndex, e2 = s2.endIndex
  while i1 < e1 || i2 < e2 {
    var diff = 0
    while (i1 < e1 && !isDigitC(s1[i1])) || (i2 < e2 && !isDigitC(s2[i2])) {
      let c = cmpChars(i1 < e1 ? s1[i1] : 0, i2 < e2 ? s2[i2] : 0)
      if c != 0 { return c }
      if i1 < e1 { i1 += 1 }
      if i2 < e2 { i2 += 1 }
    }
    while i1 < e1 && s1[i1] == 0x30 { i1 += 1 }
    while i2 < e2 && s2[i2] == 0x30 { i2 += 1 }
    while i1 < e1 && i2 < e2 && isDigitC(s1[i1]) && isDigitC(s2[i2]) {
      if diff == 0 { diff = Int(s1[i1]) - Int(s2[i2]) }
      i1 += 1
      i2 += 1
    }
    if i1 < e1 && isDigitC(s1[i1]) { return 1 }
    if i2 < e2 && isDigitC(s2[i2]) { return -1 }
    if diff != 0 { return diff }
  }
  return 0
}

/// -V: compares versions (in the C locale)
func versionCompare(_ s1 : [UInt8], _ s2 : [UInt8]) -> Int {
  if s1 == s2 { return 0 }
  let bytewise = compareBytes(s1, s2)
  if s1.isEmpty { return -1 }
  if s2.isEmpty { return 1 }
  var i1 = 0, i2 = 0
  let c1 = s1[0], c2 = s2[0]
  if c1 == 0x2e && s1.count == 1 { return -1 }
  if c2 == 0x2e && s2.count == 1 { return 1 }
  if s1.count == 2 && c1 == 0x2e && s1[1] == 0x2e { return -1 }
  if s2.count == 2 && c2 == 0x2e && s2[1] == 0x2e { return 1 }
  if c1 == 0x2e && c2 != 0x2e { return -1 }
  if c1 != 0x2e && c2 == 0x2e { return 1 }
  if c1 == 0x2e && c2 == 0x2e { i1 = 1; i2 = 1 }
  let l1 = findSuffix(s1[i1...])
  let l2 = findSuffix(s2[i2...])
  let r1 = s1[i1..<(i1 + l1)], r2 = s2[i2..<(i2 + l2)]
  if l1 == l2 && r1.elementsEqual(r2) { return bytewise }
  let c = cmpVersions(r1, r2)
  return c == 0 ? bytewise : c
}
