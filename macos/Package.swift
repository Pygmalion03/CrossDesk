// swift-tools-version: 5.9
import Foundation
import PackageDescription

// On macOS hosts using standalone Command Line Tools (without full Xcode.app),
// Apple ships Swift Testing inside CommandLineTools/Library/Developer/Frameworks
// but SwiftPM 6.x only passes -I instead of -F for that directory.
let cltFrameworksDir = "/Library/Developer/CommandLineTools/Library/Developer/Frameworks"
let cltUsrLibDir = "/Library/Developer/CommandLineTools/Library/Developer/usr/lib"
let hasCLTTestingFramework = FileManager.default.fileExists(atPath: cltFrameworksDir + "/Testing.framework")
let hasXcodeDeveloperDir: Bool = {
    if let devDir = ProcessInfo.processInfo.environment["DEVELOPER_DIR"], devDir.contains(".app/") {
        return true
    }
    return FileManager.default.fileExists(atPath: "/Applications/Xcode.app/Contents/Developer")
}()
let needsCLTTestingFlags = hasCLTTestingFramework && !hasXcodeDeveloperDir

let testSwiftSettings: [SwiftSetting] = needsCLTTestingFlags
    ? [.unsafeFlags(["-F", cltFrameworksDir])]
    : []

let testLinkerSettings: [LinkerSetting] = needsCLTTestingFlags
    ? [.unsafeFlags([
        "-F", cltFrameworksDir,
        "-Xlinker", "-rpath", "-Xlinker", cltFrameworksDir,
        "-Xlinker", "-rpath", "-Xlinker", cltUsrLibDir
    ])]
    : []

let package = Package(
    name: "CrossDesk",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "CrossDeskCore",
            targets: ["CrossDeskCore"]
        ),
        .executable(
            name: "CrossDesk",
            targets: ["CrossDeskApp"]
        )
    ],
    targets: [
        .target(
            name: "CrossDeskCore",
            path: "Sources/CrossDeskCore"
        ),
        .executableTarget(
            name: "CrossDeskApp",
            dependencies: ["CrossDeskCore"],
            path: "Sources/CrossDeskApp",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("Network"),
                .linkedFramework("Security"),
                .linkedFramework("Carbon"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .testTarget(
            name: "CrossDeskCoreTests",
            dependencies: ["CrossDeskCore"],
            path: "Tests/CrossDeskCoreTests",
            swiftSettings: testSwiftSettings,
            linkerSettings: testLinkerSettings
        )
    ]
)
