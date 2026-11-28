// swift-tools-version: 5.9
//
// AppKitPlus and UIKitPlus are in testing. No API or ABI stability is promised — any
// release may remove classes, change layouts, or change protocol requirements. Read the
// release notes before upgrading.
//
// Written by the source repository's Scripts/publish-release.sh on every release.

import PackageDescription

let version = "0.24.1"

let package = Package(
    name: "AppKitPlus",
    platforms: [
        .macOS(.v14),
        .iOS(.v17),
        .visionOS(.v1),
    ],
    products: [
        .library(name: "AppKitPlus", targets: ["AppKitPlus"]),
        .library(name: "UIKitPlus", targets: ["UIKitPlus"]),
    ],
    targets: [
        .binaryTarget(
            name: "AppKitPlus",
            url: "https://github.com/AppKitSupportProgram/AppKitPlus-Release/releases/download/\(version)/AppKitPlus.xcframework.zip",
            checksum: "b8f01b239ad5e820de481bfc447ea0956cb0874b3cdc1835341780621996a871"
        ),
        .binaryTarget(
            name: "UIKitPlus",
            url: "https://github.com/AppKitSupportProgram/AppKitPlus-Release/releases/download/\(version)/UIKitPlus.xcframework.zip",
            checksum: "ee74b4c873bffa58f04c01722ee7ec6f0eb85d1b3b5ac56b5cc0e4f5f33644b7"
        ),
    ]
)
