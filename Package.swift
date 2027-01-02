// swift-tools-version: 5.9
//
// AppKitPlus, AppKitPlusSwiftUI and UIKitPlus are in testing. No API or ABI stability is promised — any
// release may remove classes, change layouts, or change protocol requirements. Read the
// release notes before upgrading.
//
// Written by the source repository's Scripts/publish-release.sh on every release.

import PackageDescription

let version = "0.37.1"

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
            checksum: "5fc1e86c70136e0daf839420b0ef4ea9610085ac00907872e6d18f0eaf31a18a"
        ),
        .binaryTarget(
            name: "AppKitPlusStatic",
            url: "https://github.com/AppKitSupportProgram/AppKitPlus-Release/releases/download/\(version)/AppKitPlusStatic.xcframework.zip",
            checksum: "de0946c0f3656c21d5e4062148615898a83202fa579a9e026f7bec4d7b7e669e"
        ),
        .binaryTarget(
            name: "AppKitPlusSwiftUI",
            url: "https://github.com/AppKitSupportProgram/AppKitPlus-Release/releases/download/\(version)/AppKitPlusSwiftUI.xcframework.zip",
            checksum: "2c66b95fc9a4e5ce87cf4ee3f76ffe493ac2d8a2c80121e13d3c571804591e4e"
        ),
        .binaryTarget(
            name: "AppKitPlusSwiftUIStatic",
            url: "https://github.com/AppKitSupportProgram/AppKitPlus-Release/releases/download/\(version)/AppKitPlusSwiftUIStatic.xcframework.zip",
            checksum: "30af2382af38144f334c050a468f7f44285ba4e729ea424fb8c60d510d535710"
        ),
        .binaryTarget(
            name: "UIKitPlus",
            url: "https://github.com/AppKitSupportProgram/AppKitPlus-Release/releases/download/\(version)/UIKitPlus.xcframework.zip",
            checksum: "32cd3650b1e96159b273bcb3deb8cd6670d641156eaf6e6834676bbd10171e1c"
        ),
    ]
)
