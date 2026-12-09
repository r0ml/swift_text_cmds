
// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2025 using an LLM
// from a file with the following notice:

/*
  SPDX-License-Identifier: BSD-3-Clause
 
  Copyright (c) 1988, 1993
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

import CMigration

// for __mb_cur_max
import Darwin

// Define Character Set Size
let NCHARS_SB = 256
let OOBCH = -1  // Out-Of-Bounds Character Placeholder

// Define Structure for Pattern Matching
class STR {
  enum State {
    case eos, infinite, normal, range, sequence, cclass, cclassUpper, cclassLower, set, equiv
  }

  var state: State = .normal
  var str : Substring
  var originalStr: String
  var lastch: UnicodeScalar? = nil // UnicodeScalar(0)
  var cnt: Int = 0
  var cclass: ((UnicodeScalar)->Bool)?
  var set: [UnicodeScalar] = []
  var equiv: UnicodeScalar?
  var is_octal = false

  init(_ str: String) {
    self.originalStr = str
    self.str = Substring(str)
  }


  // Apple-Specific Collation Lookup Cache

  var collationWeightCache = [Int](repeating: -1, count: NCHARS_SB)
  var isWeightCached = false

  /// Retrieves the next character from a given STR object.
  func next() throws(CmdErr) -> Bool {
    is_octal = false

    switch state {
      case .eos:
        return false
      case .infinite:
        if str.isEmpty {
          state = .normal
          return true
        }
        return true
      case .normal:
        guard !str.isEmpty else {
          state = .eos
          return false
        }

        let ch = str.removeFirst()
        switch ch {
          case "\\":
            lastch = backslash()
          case "[":
            if try bracket() {
              return try next()
            }
            fallthrough
          default:
            // FIXME: what if there is a second unicode scalar for this character?
            lastch = ch.unicodeScalars.first!
        }

        // Handle Ranges
        if str.first == "-" {
          let beforeDash = str
          str.removeFirst()
          if genrange() {
            return try next()
          }
          // not a range after all: the dash is a character of its own
          str = beforeDash
        }
        return true
      case .range:
        if cnt == 0 {
          state = .normal
          return try next()
        }
        cnt -= 1
        if lastch == nil {
          lastch = UnicodeScalar(0)
        } else {
          lastch = UnicodeScalar(lastch!.value + 1)!
        }
        return true
      case .sequence:
        if cnt == 0 {
          state = .normal
          return try next()
        }
        cnt -= 1
        return true
      case .cclass, .cclassUpper, .cclassLower:
        let nw = nextwctype( cnt == 0 ? UnicodeScalar(0) : lastch!)
        cnt += 1
        if nw == nil {
          // (the last character of the class stays the last character: string2 repeats it)
          cnt = 0
          state = .normal
          return try next()
        } else {
          lastch = nw! // UnicodeScalar(UInt32(nw!))!
          return true
        }

        //        fatalError("next on cclass")
        /*
         let ch = nextwctype(wint_t(lastch.value), cclass!)
         if ch == -1 {
         state = .normal
         return next()
         }
         lastch = UnicodeScalar(ch)!
         return true
         */
      case .set:
        if cnt >= set.count {
          state = .normal
          return try next()
        }
        lastch = UnicodeScalar(set[cnt])
        cnt += 1
        return true
      case .equiv:
        cnt += 1
        // as in the system tr, in the C locale the characters of the equivalence class include the character itself
        // twice (it is found again in the collation table)
        let times = (equiv.map { $0.value >= 1 && $0.value < 256 } ?? false) && Darwin.___mb_cur_max() == 1 ? 2 : 1
        if cnt <= times {
          lastch = equiv
          return true
        }
        state = .normal
        cnt = 0
        return try next()
    }
  }

  /// Parses bracketed expressions in a pattern.
  func bracket() throws(CmdErr) -> Bool {
    guard !str.isEmpty else { return false }

    let nextChar = str.first

    switch nextChar {
      case ":": // [:class:]
        guard let p = str.firstIndex(of: "]") else { return false }
        guard str[str.index(before: p)] == ":" else {
          return try gotoRepeat()
        }
        let nstr = str.suffix(from: p).dropFirst()

        let k = str.prefix(upTo: p).dropFirst().dropLast()
        try genclass( String(k) )
        str = nstr
        return true

      case "=": // [=equiv=]

        guard let p = str.dropFirst(3).firstIndex(of: "]")  else {
          return false
        }
        if str[str.index(before: p)] != "=" {
          return try gotoRepeat()
        }
        let nstr = str[...p].dropFirst().dropLast(2)
        if nstr.isEmpty {
          return try gotoRepeat()
        }
        str = str.dropFirst()
        try genequiv()
        return true
      default:
        return try gotoRepeat()
    }

    // "[\###*n]" or "[#*n]" (the "[" has been taken from the string already)
    func gotoRepeat() throws(CmdErr) -> Bool {
      guard let p = str.dropFirst(1).firstIndex(where: { "*]".contains($0) } ) else { return false }
      if str[p] != "*" || !str[p...].contains("]") {
        return false
      }
      try genseq()
      return true
    }

    //    return false
  }

  /// Generates a character class.
  func genclass(_ className : String) throws(CmdErr) {
    guard let c = classes[className] else {
      throw CmdErr(1, "unknown class \(className)")
    }
    cclass = c
    //    cclass = CharacterSet(charactersIn: className)
    state = .cclass
    cnt = 0
  }


  /// Generates equivalent character set.
  func genequiv() throws(CmdErr) {
    //    throw CmdErr(1, "equivalence classes not implemented")
    // the original relies on __collate_lookup_l which is an internal function in libc and not available to me.
    // does the following expression work to simulate the desired outcome:
    // "e".compare("é", options: [.diacriticInsensitive, .widthInsensitive]).rawValue

    // if so, there is no way to do this in the current flow because there is no way to find the set of characters for which the "insensitive" compare yields true.
    // Either I have to run through all possible characters and generate such a list (which seems intensive)
    // or the flow which does the compare (and currently relies on a CharacterSet,
    // needs to change to use a "CharacterSetDescription" which implements different compare strategies for different members of the set.

    if str.first == "\\" {
      equiv = backslash()
      if (str.first != "=") {
        throw CmdErr(1, "misplaced equivalence equals sign")
      }
      str = str.dropFirst(2)
    } else {
      equiv = str.first!.unicodeScalars.first!
      if (str.dropFirst().first != "=") {
        throw CmdErr(1, "misplaced equivalence equals sign")
      }
      str = str.dropFirst(2)
    }

    /*
     /*
      * Partially supporting multi-byte locales; only finds equivalent
      * characters within the first NCHARS_SB entries of the
      * collation table
      */
     var tprim : Int32
     var tsec : Int32
     var len : Int32
     __collate_lookup_l(equiv, &len, &tprim, &tsec, LC_GLOBAL_LOCALE);

     if (tprim != -1) {
     for (p = 1, i = 1; i < NCHARS_SB; i++) {
     int cprim;
     if (is_weight_cached) {
     /*
      * retrieve primary weight from cache
      */
     cprim = collation_weight_cache[i];
     } else {
     /*
      * perform lookup of primary weight and fill cache
      */
     int csec;
     __collate_lookup_l((__darwin_wchar_t *)&i, &len, &cprim, &csec, LC_GLOBAL_LOCALE);
     collation_weight_cache[i] = cprim;
     }

     /*
      * If a character does not exist in the collation
      * table, just skip it
      */
     if (cprim == -1) {
     continue;
     }

     /*
      * Only compare primary weights to determine multi-byte
      * character equivalence
      */
     if (cprim == tprim) {
     s->equiv[p++] = i;
     }
     }
     s->equiv[p] = OOBCH;

     if (!is_weight_cached) {
     is_weight_cached = 1;
     }
     }
     */
    cnt = 0;
    state = .equiv
  }

  /// Generates a range of characters.
  func genrange() -> Bool {
    let was_octal = is_octal
    is_octal = false
    let savestart = str
    guard !str.isEmpty else { return false }

    let stopval: UnicodeScalar

    if str.first == "\\" {
      str.removeFirst()
      stopval = backslash()
    } else {
      // FIXME: what if multiple unicode scalars?
      stopval = str.removeFirst().unicodeScalars.first!
    }

    if is_octal || was_octal || Darwin.___mb_cur_max() > 1 {
      if let lastch, stopval.value < lastch.value {
        // FIXME: what about savestart?
        str = savestart
        return false
      }
      state = .range
      let z = lastch == nil ? 0 : lastch!.value
      cnt = Int(stopval.value - z + 1)
      lastch = lastch!.value == 0 ? nil : UnicodeScalar(lastch!.value - 1)
      return true
    }
    if let lastch, stopval < lastch {
      str = savestart
      return false
    }
    cnt = 0
    state = .set
    set = (lastch!.value...stopval.value).map { UnicodeScalar($0)! }
    return true
  }

  func genseq() throws(CmdErr) {
    var ep: String.Index?

    if str.first == "\\" {
      lastch = backslash()
    } else {
      let firstIndex = str.startIndex
      let clen = str[firstIndex].utf16.count

      if let scalar = str.unicodeScalars.first {
        lastch = scalar
        str.removeFirst(clen)
      } else {
        throw CmdErr(1, "misplaced sequence asterisk")
      }
    }

    guard str.first == "*" else {
      throw CmdErr(1, "misplaced sequence asterisk")
    }

    str.removeFirst()

    switch str.first {
      case "\\":
        lastch = backslash()
        str.removeFirst()
      case "]":
        cnt = 0
        str.removeFirst()
      default:
        if let firstChar = str.first, firstChar.isNumber {
          if let numEndIndex = str.firstIndex(where: { !$0.isNumber }) {
            let numStr = String(str[..<numEndIndex])
            cnt = Int(numStr) ?? 0
            ep = numEndIndex

            if ep != nil && str[ep!] == "]" {
              str = str[str.index(after: ep!)...]
            } else {
              throw CmdErr(1, "illegal sequence count")
            }
          } else {
            throw CmdErr(1, "illegal sequence count")
          }
        } else {
          throw CmdErr(1, "illegal sequence count")
        }
    }

    state = cnt > 0 ? .sequence : .infinite
  }
  /// Processes escape sequences in a string.
  func backslash() -> UnicodeScalar {
    var val = 0
    var count = 0

    while let ch = str.first,
          let n = Array("01234567").firstIndex(of: ch) {
      val = val * 8 + n
      count += 1
      str.removeFirst()
      if count == 3 { break }
    }

    if count > 0 {
      is_octal = true
      return UnicodeScalar(val) ?? "?"
    } else {
      is_octal = false
    }

    let ch = str.first
    switch ch  {
      case "n": str.removeFirst()
        return "\n"
      case "t": str.removeFirst()
        return "\t"
      case "r": str.removeFirst()
        return "\r"
      case "a": str.removeFirst()
        return "\u{7}"
      case "b": str.removeFirst()
        return "\u{8}"
      case "f": str.removeFirst()
        return "\u{c}"
      case "v": str.removeFirst()
        return "\u{b}"
      default:
        if !str.isEmpty { str.removeFirst() }
        return (ch ?? "\0").unicodeScalars.first ?? "?"
    }
  }

  let classes : [String : (UnicodeScalar) -> Bool ] = [
    "alnum" : { Character($0).isLetter || Character($0).isNumber }, // CharacterSet.alphanumerics,
    "alpha" : { Character($0).isLetter }, // CharacterSet.letters,
    "blank" : { Character($0).isWhitespace && !Character($0).isNewline }, // CharacterSet.whitespaces,
    "cntrl" : { $0.properties.generalCategory == .control }, //  CharacterSet.controlCharacters,
    "digit" : { Character($0).isWholeNumber }, // CharacterSet.decimalDigits,
    "graph" : { $0.isGraphic },
    "lower" : { Character($0).isLowercase }, // CharacterSet.lowercaseLetters,
    "print" : { $0.isPrintable  },
    "punct" : { Character($0).isPunctuation }, // CharacterSet.punctuationCharacters,
    "space" : { Character($0).isWhitespace }, // CharacterSet.whitespacesAndNewlines,
    "upper" : { Character($0).isUppercase }, // CharacterSet.uppercaseLetters,
    "xdigit" : { Character($0).isHexDigit }, //  CharacterSet.init(charactersIn: "0123456789ABCDEFabcdef")
  ]

  /// Return the next character after `ch` (as a Unicode scalar) that satisfies the given class, or nil if none found.
  func nextwctype(_ ch: Unicode.Scalar) -> Unicode.Scalar? {
    var value = ch.value + 1
    // (the C locale has only the ASCII characters)
    let last : UInt32 = Darwin.___mb_cur_max() > 1 ? 0x10FFFF : 0x7F
    if let t = cclass {
      while value <= last {
        if let scalar = Unicode.Scalar(value) {
          if t(scalar) {
            return scalar
          }
        }
        value += 1
      }
    }
    return nil
  }
}
