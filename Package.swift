// swift-tools-version: 6.4

/*
  The MIT License (MIT)
  Copyright © 2024 Robert (r0ml) Lefkowitz

  Permission is hereby granted, free of charge, to any person obtaining a copy of this software
  and associated documentation files (the “Software”), to deal in the Software without restriction,
  including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense,
  and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so,
  subject to the following conditions:

  The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

  THE SOFTWARE IS PROVIDED “AS IS”, WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED,
  INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.
  IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY,
  WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE
  OR OTHER DEALINGS IN THE SOFTWARE.
 */

import PackageDescription
import Foundation

// run tests like this:
// PATH=/usr/bin:/bin:/sbin TEST_ORIGINAL=1 swift test --no-parallel
private func packageRoot() -> URL {
  let manifestURL = URL(fileURLWithPath: #filePath)
  return manifestURL.deletingLastPathComponent()

}

let package = Package(
  name: "text_cmds",
  // Mutex is only available in v15 or newer
  platforms: [.macOS(.v15), .macCatalyst(.v18), .iOS(.v18) ],
  dependencies: [
//    .package(name: "libxo", path: "../libxo"),
    .package(url: "https://github.com/r0ml/libxo", branch: "main"),

    //    .package(name: "ShellTesting", path: "../ShellTesting"),
    .package(url: "https://github.com/r0ml/ShellTesting.git" , branch: "main"),
// .package(name: "CMigration", path: "../CMigration"),
    .package(url: "https://github.com/apple/swift-atomics.git", from: "1.2.0"),
    .package(url: "https://github.com/r0ml/CMigration.git", branch: "main"),
    // grep reads gzip, bzip2, xz and lzma compressed files through libarchive
    .package(url: "https://github.com/Lakr233/libarchive.xcframework.git", from: "1.0.2"),
  ],
  targets:
    // Targets are the basic building blocks of a package, defining a module or a test suite.
    // Targets can depend on other targets in this package and products from dependencies.
//  [
//    .target(name: "Shared", path: "Shared")
//    ]
  generateTargets()
  + generateTestTargets()
)

func generateTargets() -> [Target] {
    var res = [Target]()
  let sourceURL = packageRoot().appendingPathComponent("Sources")
  let cd = try! FileManager.default.contentsOfDirectory(atPath: sourceURL.path)

  let skipForNow = ["ed", "look", "md5", "sort"]

  for i in cd {
    if i == ".DS_Store" { continue}
    if skipForNow.contains(i) { continue }
    var deps : [Target.Dependency] = [.product(name: "CMigration", package: "CMigration")]

      if i == "grep" {
        deps += [.product(name: "ArchiveKit", package: "libarchive.xcframework")]
      }

      if i == "wc" {
        deps += [.product(name: "xo", package: "libxo"), .product(name: "Atomics", package: "swift-atomics")]
      }

        let t = Target.executableTarget(
          name: i,
          dependencies: deps)
        res.append(t)
    }
    return res
}
 

func generateTestTargets() -> [Target] {
  var res = [Target]()
  let skipTestsForNow : [String] = ["edTest", "lookTest", "md5Test", "sortTest"]

  let testurl = packageRoot().appendingPathComponent("Tests")
  let cd = try! FileManager.default.contentsOfDirectory(atPath: testurl.path)
  for i in cd {
    if i == ".DS_Store" { continue }
    if skipTestsForNow.contains(i) { continue }
    let r = FileManager.default.fileExists(
      atPath: testurl
        .appendingPathComponent(i)
        .appendingPathComponent("Resources").path
    )
//    let x = try! FileManager.default.contentsOfDirectory(atPath: testurl.appendingPathComponent(i).path).filter { $0.hasSuffix(".xctestplan") }
    let rr = r ? [Resource.copy("Resources")] : []
    let t = Target.testTarget(name: i,
                              dependencies: [.product(name: "ShellTesting", package: "ShellTesting"),
                                             .target(name: i.replacingOccurrences(of: "Test", with: ""))],
                              path: nil
  //                            exclude: x
                              , resources: rr
    )
    res.append(t)
  }
  return res
}
