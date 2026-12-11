// Written by Robert "r0ml" Lefkowitz <code@liberally.net> in 2026
//
// SHA-256 (FIPS 180-4), for the hash of random sort (-R).

struct SHA256 {
  private var state : [UInt32] = [0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19]
  private var pending : [UInt8] = []
  private var length : UInt64 = 0

  private static let k : [UInt32] = [
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
    0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
    0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
  ]

  private static func rotr(_ x : UInt32, _ n : UInt32) -> UInt32 { (x >> n) | (x << (32 - n)) }

  private mutating func process(_ block : ArraySlice<UInt8>) {
    var w = [UInt32](repeating: 0, count: 64)
    let base = block.startIndex
    for i in 0..<16 {
      let j = base + i * 4
      w[i] = UInt32(block[j]) << 24 | UInt32(block[j + 1]) << 16 | UInt32(block[j + 2]) << 8 | UInt32(block[j + 3])
    }
    for i in 16..<64 {
      let s0 = SHA256.rotr(w[i - 15], 7) ^ SHA256.rotr(w[i - 15], 18) ^ (w[i - 15] >> 3)
      let s1 = SHA256.rotr(w[i - 2], 17) ^ SHA256.rotr(w[i - 2], 19) ^ (w[i - 2] >> 10)
      w[i] = w[i - 16] &+ s0 &+ w[i - 7] &+ s1
    }
    var v = state
    for i in 0..<64 {
      let s1 = SHA256.rotr(v[4], 6) ^ SHA256.rotr(v[4], 11) ^ SHA256.rotr(v[4], 25)
      let ch = (v[4] & v[5]) ^ (~v[4] & v[6])
      let t1 = v[7] &+ s1 &+ ch &+ SHA256.k[i] &+ w[i]
      let s0 = SHA256.rotr(v[0], 2) ^ SHA256.rotr(v[0], 13) ^ SHA256.rotr(v[0], 22)
      let maj = (v[0] & v[1]) ^ (v[0] & v[2]) ^ (v[1] & v[2])
      let t2 = s0 &+ maj
      v[7] = v[6]; v[6] = v[5]; v[5] = v[4]; v[4] = v[3] &+ t1
      v[3] = v[2]; v[2] = v[1]; v[1] = v[0]; v[0] = t1 &+ t2
    }
    for i in 0..<8 { state[i] = state[i] &+ v[i] }
  }

  mutating func update(_ bytes : [UInt8]) {
    length &+= UInt64(bytes.count)
    pending.append(contentsOf: bytes)
    var start = 0
    while pending.count - start >= 64 {
      process(pending[start..<(start + 64)])
      start += 64
    }
    pending.removeFirst(start)
  }

  /// The digest of what has been added
  mutating func finalize() -> [UInt8] {
    let bits = length &* 8
    var tail : [UInt8] = [0x80]
    let zeros = (64 - 8 - (pending.count + 1) % 64 + 64) % 64
    tail.append(contentsOf: [UInt8](repeating: 0, count: zeros))
    for i in (0..<8).reversed() { tail.append(UInt8(truncatingIfNeeded: bits >> (8 * UInt64(i)))) }
    update(tail)
    var out = [UInt8]()
    for w in state { for i in (0..<4).reversed() { out.append(UInt8(truncatingIfNeeded: w >> (8 * UInt32(i)))) } }
    return out
  }
}
