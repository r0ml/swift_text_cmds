// Tests for the file-creating and mode-handling paths of uuencode and uudecode,
// which the regression tests (that all decode to standard output) do not reach.

import ShellTesting

@Suite(.serialized) struct uuTest : ShellTest {
  let cmd = "bintrans"
  let suiteBundle = "text_cmds_bintransTest"

  /// "hello\n", uuencoded with mode 640 under the name "out.txt"
  let encoded640 = "begin 640 out.txt\n&:&5L;&\\*\n`\nend\n"

  /// The permission bits of a file
  func mode(_ p : FilePath) throws -> UInt16 {
    try p.stat().permissions.rawValue & 0o777
  }

  @Test("uudecode creates the named file with the mode from the header") func decode_creates_file() async throws {
    let cd = try tmpdir("uu_create")
    defer { rm(cd) }
    try await run(withStdin: encoded640, args: "uudecode", cd: cd)
    let f = cd.appending("out.txt")
    #expect(try f.readAsString() == "hello\n")
    #expect(try mode(f) == 0o640)
  }

  @Test("uudecode reads the mode as octal") func decode_octal_modes() async throws {
    let cd = try tmpdir("uu_octal")
    defer { rm(cd) }
    try await run(withStdin: "begin 755 prog\n&:&5L;&\\*\n`\nend\n", args: "uudecode", cd: cd)
    #expect(try mode(cd.appending("prog")) == 0o755)
  }

  @Test("uudecode accepts a symbolic mode") func decode_symbolic_mode() async throws {
    let cd = try tmpdir("uu_symbolic")
    defer { rm(cd) }
    try await run(withStdin: "begin u=rw,go=r sym\n&:&5L;&\\*\n`\nend\n", args: "uudecode", cd: cd)
    #expect(try mode(cd.appending("sym")) == 0o644)
  }

  @Test("uudecode -o overrides the name in the header") func decode_output_option() async throws {
    let cd = try tmpdir("uu_o")
    defer { rm(cd) }
    try await run(withStdin: encoded640, args: "uudecode", "-o", "other.txt", cd: cd)
    #expect(try cd.appending("other.txt").readAsString() == "hello\n")
    #expect(!cd.appending("out.txt").exists)
  }

  @Test("uudecode rejects a mode it cannot parse") func decode_bad_mode() async throws {
    let cd = try tmpdir("uu_badmode")
    defer { rm(cd) }
    try await run(withStdin: "begin zzz bad.txt\n&:&5L;&\\*\n`\nend\n", status: 1,
                  error: /unable to parse file mode/, args: "uudecode", cd: cd)
    #expect(!cd.appending("bad.txt").exists)
  }

  @Test("uudecode -i does not overwrite an existing file") func decode_no_overwrite() async throws {
    let cd = try tmpdir("uu_i")
    defer { rm(cd) }
    let existing = try tmpfile("uu_i/out.txt", "old\n")
    try await run(withStdin: encoded640, error: /File exists/, args: "uudecode", "-i", cd: cd)
    #expect(try existing.readAsString() == "old\n")
  }

  @Test("uudecode replaces an existing regular file") func decode_overwrite() async throws {
    let cd = try tmpdir("uu_over")
    defer { rm(cd) }
    let existing = try tmpfile("uu_over/out.txt", "old contents that are longer\n")
    try await run(withStdin: encoded640, args: "uudecode", cd: cd)
    #expect(try existing.readAsString() == "hello\n")
  }

  @Test("uudecode will not write over a directory") func decode_directory() async throws {
    let cd = try tmpdir("uu_dir")
    defer { rm(cd) }
    try cd.appending("adir").createDirectory(FilePermissions(rawValue: 0o700))
    try await run(withStdin: "begin 640 adir\n&:&5L;&\\*\n`\nend\n", status: 1,
                  error: /Is a directory/, args: "uudecode", cd: cd)
  }

  @Test("uudecode follows a symbolic link and sets the mode of its target") func decode_symlink() async throws {
    let cd = try tmpdir("uu_link")
    defer { rm(cd) }
    let target = try tmpfile("uu_link/target.txt", "old\n")
    try cd.appending("link.txt").createSymbolicLink(to: FilePath("target.txt"))
    try await run(withStdin: "begin 600 link.txt\n&:&5L;&\\*\n`\nend\n", args: "uudecode", cd: cd)
    #expect(try target.readAsString() == "hello\n")
    #expect(try mode(target) == 0o600)
  }

  @Test("uudecode of base64 creates the file with the mode") func decode_base64_file() async throws {
    let cd = try tmpdir("uu_b64")
    defer { rm(cd) }
    try await run(withStdin: "begin-base64 640 b.txt\naGVsbG8K\n====\n", args: "uudecode", cd: cd)
    let f = cd.appending("b.txt")
    #expect(try f.readAsString() == "hello\n")
    #expect(try mode(f) == 0o640)
  }

  @Test("uudecode of a file that is not uuencoded") func decode_no_begin() async throws {
    try await run(withStdin: "garbage\n", status: 1, error: /missing or bad "begin" line/, args: "uudecode")
  }

  @Test("uudecode of a missing input file") func decode_missing_input() async throws {
    try await run(status: 1, error: /nosuch/, args: "uudecode", "/nonexistent/nosuch")
  }

  @Test("uuencode uses the mode of its input file", arguments: [
    (0o640, "640"), (0o755, "755"), (0o600, "600"),
  ]) func encode_file_mode(_ bits : UInt16, _ text : String) async throws {
    let f = try tmpfile("uu_enc_\(text)", "hello\n")
    defer { rm(f) }
    try f.setPermissions(FilePermissions(rawValue: bits), followTargetSymlink: true)
    try await run(output: "begin \(text) n\n&:&5L;&\\*\n`\nend\n", args: "uuencode", f, "n")
  }

  @Test("uuencode of standard input uses mode 644") func encode_stdin_mode() async throws {
    try await run(withStdin: "hello\n", output: "begin 644 n\n&:&5L;&\\*\n`\nend\n", args: "uuencode", "n")
  }

  @Test("uuencode -m of a file uses the mode of the file") func encode_base64_file_mode() async throws {
    let f = try tmpfile("uu_enc_b64", "hello\n")
    defer { rm(f) }
    try f.setPermissions(FilePermissions(rawValue: 0o640), followTargetSymlink: true)
    try await run(output: "begin-base64 640 n\naGVsbG8K\n====\n", args: "uuencode", "-m", f, "n")
  }

  @Test("uuencode writes to the file named by -o") func encode_output_option() async throws {
    let cd = try tmpdir("uu_enc_o")
    defer { rm(cd) }
    try await run(withStdin: "hello\n", args: "uuencode", "-o", "result.uu", "n", cd: cd)
    #expect(try cd.appending("result.uu").readAsString() == "begin 644 n\n&:&5L;&\\*\n`\nend\n")
  }

  @Test("uuencode -o replaces the whole contents of an existing, longer output file") func encode_output_truncates() async throws {
    let j = try tmpfile("uu_enc_trunc", String(repeating: "stale data that is longer than the output\n", count: 3))
    defer { rm(j) }
    try await run(withStdin: "hello\n", args: "uuencode", "-o", j, "n")
    #expect(try j.readAsString() == "begin 644 n\n&:&5L;&\\*\n`\nend\n")
  }

  @Test("uuencode without arguments prints a usage message") func encode_usage() async throws {
    try await run(status: 1, error: /usage:/, args: "uuencode")
  }

  @Test("uuencode of a missing input file") func encode_missing_input() async throws {
    try await run(status: 1, error: /nosuch/, args: "uuencode", "/nonexistent/nosuch", "n")
  }

  @Test("uuencode and uudecode round trip") func round_trip() async throws {
    let cd = try tmpdir("uu_round")
    defer { rm(cd) }
    let src = try tmpfile("uu_round/src.bin", [UInt8](0...255) + [UInt8](0...255))
    try src.setPermissions(FilePermissions(rawValue: 0o640), followTargetSymlink: true)
    try await run(args: "uuencode", "-o", "enc.uu", src, "copy.bin", cd: cd)
    try await run(args: "uudecode", "enc.uu", cd: cd)
    let copy = cd.appending("copy.bin")
    #expect(try copy.readAllBytes() == src.readAllBytes())
    #expect(try mode(copy) == 0o640)
  }
}
