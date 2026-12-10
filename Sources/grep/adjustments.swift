// Copyright (c) 1868 Charles Babbage
// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2025

import CMigration

import Darwin

public func encodeLatin1Lossy(_ string: String) -> [UInt8] {
    string.unicodeScalars.map { scalar in
        scalar.value <= 0xFF ? UInt8(scalar.value) : UInt8(ascii: "?")
    }
}

/// Converts a BRE pattern string to an ERE-compatible pattern string.
public func convertBREtoERE(_ bre: String) -> String {
    var result = ""
    let chars = Array(bre)
    var i = 0

    while i < chars.count {
        let c = chars[i]

        if c == "\\" && i + 1 < chars.count {
            let next = chars[i + 1]
            switch next {
            case "(", ")", "{", "}", "+", "?", "|":
                result.append(next) // Escaped group/quantifier → remove \
                i += 2
            case "\\":
                result.append("\\") // Escaped backslash
                i += 2
            default:
                result.append("\\")
                result.append(next)
                i += 2
            }
        } else {
            switch c {
            case // "(", ")", "{", "}":
                "(", ")", "{", "}", "+", "?", "|":
                result.append("\\") // Literal parens → escape them
                result.append(c)
            default:
                result.append(c)
            }
            i += 1
        }
    }

    return result
}

public extension Array where Element: Equatable {
    /// Returns the first index of the subarray within the specified range, or `nil` if not found.
    func firstIndex(of subarray: [Element], in range: Range<Int>) -> Int? {
        guard !subarray.isEmpty else { return range.lowerBound }
        guard subarray.count <= self.count else { return nil }
        
        let upperLimit = Swift.min(self.count - subarray.count, range.upperBound - subarray.count)
        
        guard range.lowerBound <= upperLimit else { return nil }
        for i in range.lowerBound...upperLimit {
            if self[i..<i + subarray.count].elementsEqual(subarray) {
                return i
            }
        }
        return nil
    }
}
