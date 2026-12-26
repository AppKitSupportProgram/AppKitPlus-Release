// swift-tools-version: 5.9
//
// AppKitPlus, AppKitPlusSwiftUI and UIKitPlus are in testing. No API or ABI stability is promised — any
// release may remove classes, change layouts, or change protocol requirements. Read the
// release notes before upgrading.
//
// Written by the source repository's Scripts/publish-release.sh on every release.

import PackageDescription

let version = "0.34.0"

let package = Package(
    name: "AppKitPlus",
    platforms: [
        .macOS(.v14),
        .iOS(.v17),
        .visionOS(.v1),
    ],
    products: [
        .library(name: "AppKitPlus", targets: ["AppKitPlus"]),
        .library(name: "AppKitPlusStatic", targets: ["AppKitPlusStatic"]),
        .library(name: "AppKitPlusSwiftUI", targets: ["AppKitPlusSwiftUI", "AppKitPlus"]),
        .library(name: "AppKitPlusSwiftUIStatic", targets: ["AppKitPlusSwiftUIStatic", "AppKitPlusStatic"]),
        .library(name: "UIKitPlus", targets: ["UIKitPlus"]),
    ],
    targets: [
        .binaryTarget(
            name: "AppKitPlus",
            url: "https://github.com/AppKitSupportProgram/AppKitPlus-Release/releases/download/\(version)/AppKitPlus.xcframework.zip",
            checksum: "8336b3d2dabd364b4d60c6634fe806679bc7a4d5b007ae08017ca8d3633fa606"
        ),
        .binaryTarget(
            name: "AppKitPlusStatic",
            url: "https://github.com/AppKitSupportProgram/AppKitPlus-Release/releases/download/\(version)/AppKitPlusStatic.xcframework.zip",
            checksum: "5e2cc88d996b8fe3a044af4c24a08360001f426cefa7778058e5c4c6868ec4f5"
        ),
        .binaryTarget(
            name: "AppKitPlusSwiftUI",
            url: "https://github.com/AppKitSupportProgram/AppKitPlus-Release/releases/download/\(version)/AppKitPlusSwiftUI.xcframework.zip",
            checksum: "0ee4b82722c51763e76411ae23bb455970dc4b7370108eb374e9004d61b167ea"
        ),
        .binaryTarget(
            name: "AppKitPlusSwiftUIStatic",
            url: "https://github.com/AppKitSupportProgram/AppKitPlus-Release/releases/download/\(version)/AppKitPlusSwiftUIStatic.xcframework.zip",
            checksum: "3b4b05cbf1724db43c699e9e4842a3c53034d74043c6e02fb6908fb3ed673dd6"
        ),
        .binaryTarget(
            name: "UIKitPlus",
            url: "https://github.com/AppKitSupportProgram/AppKitPlus-Release/releases/download/\(version)/UIKitPlus.xcframework.zip",
            checksum: "f62f0b533976791888b37d7e54294c761e2f97e12d9d1e91f430e7334f03a77a"
        ),
    ]
)
