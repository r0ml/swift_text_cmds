// Copyright (c) 1868 Charles Babbage
// Modernized by Robert "r0ml" Lefkowitz <code@liberally.net> in 2025

import ShellTesting

@Suite() class columnTest : ShellTest {
  
  let cmd = "column"
  let suiteBundle = "text_cmds_columnTest"
  
  @Test func basic01() async throws {
    let input = """
Name  Age  Location
Alice  30  New York
Bob  25  California
Charlie  35  Texas

"""
    let expected = """
Name     Age  Location
Alice    30   New         York
Bob      25   California
Charlie  35   Texas

"""
    
    try await run(withStdin: input, output: expected, args: "-t")
  }
  
  
  @Test func basic02() async throws {
    let input = """
Name,Age,Location
Alice,30,New York
Bob,25,California
Charlie,35,Texas

"""
    let expected = """
Name     Age  Location
Alice    30   New York
Bob      25   California
Charlie  35   Texas

"""
    
    try await run(withStdin: input, output: expected, args: "-t", "-s", ",")
  }
  
  
  @Test func basic03() async throws {
    let input = "A\tB\tC\n1\t2\t3\n4\t5\t6\n"
    let expected = """
A  B  C
1  2  3
4  5  6

"""
    
    try await run(withStdin: input, output: expected, args: "-t")
  }
  
  @Test func basic04() async throws {
    let input = """
Name  Age
Alice  30
Bob  25
Charlie

"""
    
    let expected = """
Name     Age
Alice    30
Bob      25
Charlie

"""
    
    try await run(withStdin: input, output: expected, args: "-t")
  }
  
  @Test func basic07() async throws {
    let input = """
名前  年齢  場所
アリス  30  ニューヨーク
ボブ  25  カリフォルニア

"""
    
    let expected = """
名前    年齢  場所
アリス  30    ニューヨーク
ボブ    25    カリフォルニア

"""
    
    try await run(withStdin: input, output: expected, args: "-t")
  }
  


  @Test func columns() async throws {
    let input = "Abcdefg\nBhijk\nlmnopq\nrstuvwxyz\nD\nE\nF\nG\nH\n"
    let expected = """
Abcdefg\t\tE
Bhijk\t\tF
lmnopq\t\tG
rstuvwxyz\tH
D

"""
    
    try await run(withStdin: input, output: expected, args: "-c", "40")
  }
  

  @Test(arguments: [10, 20]) func columns02(_ i : Int) async throws {
    let input = "Abcdefg\nBhijk\nlmnopq\nrstuvwxyz\nD\nE\nF\nG\nH\n"
    let expected = """
Abcdefg
Bhijk
lmnopq
rstuvwxyz
D
E
F
G
H

"""
    
    try await run(withStdin: input, output: expected, args: "-c", String(i))
  }
  

  @Test func xflag() async throws {
    let input = "Abcdefg\nBhijk\nlmnopq\nrstuvwxyz\nD\nE\nF\nG\nH\n"
    let expected = """
Abcdefg\t\tBhijk
lmnopq\t\trstuvwxyz
D\t\tE
F\t\tG
H

"""
    
    try await run(withStdin: input, output: expected, args: "-x", "-c", "40")
  }

  /// Each case is: arguments, input, and the output of the system column
  @Test("Output matches the system column", arguments: [
    ([], "a\nb\nc\n", "a\tb\tc\n"),
    (["-c", "20"], "a\nb\nc\nd\ne\nf\n", "a\td\nb\te\nc\tf\n"),
    (["-c", "20", "-x"], "a\nb\nc\nd\ne\nf\n", "a\tb\nc\td\ne\tf\n"),
    (["-t"], "a b c\nddd e f\n", "a    b  c\nddd  e  f\n"),
    (["-t", "-s", ":"], "a:b:c\nddd:e:f\n", "a    b  c\nddd  e  f\n"),
    (["-t"], "a  b\n\nc d\n", "a  b\nc  d\n"),
    (["-t", "-s", ","], "a,,b\nc,d,e\n", "a  b\nc  d  e\n"),
    (["-c", "10"], "alpha\nbeta\ngamma\ndelta\n", "alpha\nbeta\ngamma\ndelta\n"),
    (["-t"], "héllo wörld\nx y\n", "héllo  wörld\nx      y\n"),
    (["-c", "5"], "toolongword\nb\n", "toolongword\nb\n"),
    (["-t"], "a\tb\n", "a  b\n"),
    (["-t"], "only\n", "only\n"),
    (["-c", "40"], "one two three\nfour five\n", "one two three\tfour five\n"),
    (["-x", "-c", "30"], "1\n2\n3\n4\n5\n6\n7\n8\n9\n10\n11\n12\n", "1\t2\t3\n4\t5\t6\n7\t8\t9\n10\t11\t12\n"),
    (["-c", "30"], "1\n2\n3\n4\n5\n6\n7\n8\n9\n10\n11\n12\n", "1\t5\t9\n2\t6\t10\n3\t7\t11\n4\t8\t12\n"),
    (["-t", "-s", "ab"], "1a2b3\n", "1  2  3\n"),
    (["-t"], "a b\nc\nd e f g\n", "a  b\nc\nd  e  f  g\n"),
    (["-t"], "   leading  spaces   here\n", "leading  spaces  here\n"),
    (["-c", "x"], "a\n", "a\n"),
    (["-t"], "日本 語\nab cd\n", "日本  語\nab    cd\n"),
    (["-t"], "ééc é bé\t ba日é \nxy\n", "ééc  é  bé  ba日é\nxy\n"),
    (["-t", "-s", "a"], "aé\nécc\téabé\t日b\t\nc\tab\nxy\n", "é\nécc\té  bé\t日b\t\nc\t     b\nxy\n"),
    (["-t", "-s", "a"], "日日bc\t\nb\t\na日b cbaaéé céc\nxy\n", "日日bc\t\nb\t\n日b cb  éé céc\nxy\n"),
    (["-c", "30"], "ba cé\ta\n\t日bbbcca\n\né\nxy\n", "ba cé\ta\n\t日bbbcca\né\nxy\n"),
    (["-c", "30"], "c c日éb日abba\tc日\t日é\t b céb\nxy\n", "c c日éb日abba\tc日\t日é\t b céb\nxy\n"),
    (["-c", "30", "-x"], "aa \t\n b\nxy\n", "aa \t\t b\txy\n"),
    (["-c", "30", "-x"], "bé\nxy\n", "bé\txy\n"),
    (["-c", "30", "-x"], "日aéa日日abbbb\t日\n日éééba\tbéacbéé\nxy\n", "日aéa日日abbbb\t日\n日éééba\tbéacbéé\nxy\n"),
    (["-c", "30"], "\nééc\n日\tc日cc日c\nc  é\nab\t bé\nxy\n", "ééc\n日\tc日cc日c\nc  é\nab\t bé\nxy\n"),
    (["-c", "30"], "\t\nxy\n", "xy\n"),
    (["-c", "30"], "\nbccé\t aéa c\t\n 日cb日日 \nxy\n", "bccé\t aéa c\t\n 日cb日日 \nxy\n"),
    (["-c", "30", "-x"], "bcc日b\t\n\ta\nbaé\n日\téacb日\nxy\n", "bcc日b\t\n\ta\nbaé\n日\téacb日\nxy\n"),
    (["-t"], " \t\t日c\t \téc\nxy\n", "日c  éc\nxy\n"),
    (["-t", "-s", "a"], "é日日\nxy\n", "é日日\nxy\n"),
    (["-t"], "c日a\t\nxy\n", "c日a\nxy\n"),
    (["-c", "30"], "\ncébéb\tc日a日日 ccc c\n \n\ncc\nxy\n", "cébéb\tc日a日日 ccc c\ncc\nxy\n"),
    (["-t"], "日 c日abc\n\nb\ncbé\nxy\n", "日   c日abc\nb\ncbé\nxy\n"),
    (["-t", "-s", "a"], "\n日é日\nxy\n", "日é日\nxy\n"),
    (["-t", "-s", "a"], "b日c\n\t\tb 日 \nxy\n", "b日c\n\t\tb 日 \nxy\n"),
    (["-c", "30"], "c\t\nxy\n", "c\t\txy\n"),
    (["-t", "-s", "a"], "é日ac日ab\t\t\nxy\n", "é日  c日  b\t\t\nxy\n"),
    (["-t", "-s", "a"], "a日é日\t日\t\n\té\t\t\taaca 日日\nxy\n", "日é日\t日\t\n\té\t\t\t        c   日日\nxy\n"),
    (["-t", "-s", "a"], "ba日ébca\n b\né 日é\t日\n \t\nxy\n", "b        日ébc\n b\né 日é\t日\nxy\n"),
    (["-t"], "cccaaa\t\t\nxy\n", "cccaaa\nxy\n"),
    (["-t"], "\néé\nc\n\né\nxy\n", "éé\nc\né\nxy\n"),
  ] as [([String], String, String)]) func matches_system(_ args : [String], _ input : String, _ expected : String) async throws {
    try await run(withStdin: input, output: expected, args: args)
  }

  /// Each case is: arguments, input, and the exit status of the system column
  @Test("Invalid usage is rejected as the system column does", arguments: [
    (["-c"], "a\n", 1),
    (["-z"], "a\n", 1),
  ] as [([String], String, Int)]) func rejected(_ args : [String], _ input : String, _ status : Int) async throws {
    try await run(withStdin: input, status: status, error: /./, args: args)
  }
}
