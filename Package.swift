// swift-tools-version: 5.9
//
// AppKitPlus, AppKitPlusSwiftUI and UIKitPlus are in testing. No API or ABI stability is promised — any
// release may remove classes, change layouts, or change protocol requirements. Read the
// release notes before upgrading.
//
// Written by the source repository's Scripts/publish-release.sh on every release.

import PackageDescription

let version = "0.30.0"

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
            checksum: "f0f891d35571404d86d57e37280e797188b29e06ad6105c75fa17a2a58612956"
        ),
        .binaryTarget(
            name: "AppKitPlusStatic",
            url: "https://github.com/AppKitSupportProgram/AppKitPlus-Release/releases/download/\(version)/AppKitPlusStatic.xcframework.zip",
            checksum: "1d1be070145c16ae604b19c25ae4ad11ab35ee95d121fb7d9138687372182046"
        ),
        .binaryTarget(
            name: "AppKitPlusSwiftUI",
            url: "https://github.com/AppKitSupportProgram/AppKitPlus-Release/releases/download/\(version)/AppKitPlusSwiftUI.xcframework.zip",
            checksum: "89bd544bba72fce822bdbe8b34c858c59bb76bcb47db43b3eec54094323e90d5"
        ),
        .binaryTarget(
            name: "AppKitPlusSwiftUIStatic",
            url: "https://github.com/AppKitSupportProgram/AppKitPlus-Release/releases/download/\(version)/AppKitPlusSwiftUIStatic.xcframework.zip",
            checksum: "9b8b600f04c4b3cd5cbbcfa5cd3d189b703a17fc5a84a3d72e553aa7e3ac1aeb"
        ),
        .binaryTarget(
            name: "UIKitPlus",
            url: "https://github.com/AppKitSupportProgram/AppKitPlus-Release/releases/download/\(version)/UIKitPlus.xcframework.zip",
            checksum: "e41a2cb48f2f5c01fce0b77dd24c31dc0a497ef2543b5e4c424918c4190da4e7"
        ),
    ]
)
