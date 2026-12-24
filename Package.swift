// swift-tools-version: 5.9
//
// AppKitPlus, AppKitPlusSwiftUI and UIKitPlus are in testing. No API or ABI stability is promised — any
// release may remove classes, change layouts, or change protocol requirements. Read the
// release notes before upgrading.
//
// Written by the source repository's Scripts/publish-release.sh on every release.

import PackageDescription

let version = "0.32.0"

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
            checksum: "44f3278cde6673bdcc3b473d27b4e10f789e2ba176cd8681f692a29b2d2987d5"
        ),
        .binaryTarget(
            name: "AppKitPlusStatic",
            url: "https://github.com/AppKitSupportProgram/AppKitPlus-Release/releases/download/\(version)/AppKitPlusStatic.xcframework.zip",
            checksum: "f62bd2337e0e0ab8813bc21daf29519a135194fc0e5cf9722778ddc2ad94d9f2"
        ),
        .binaryTarget(
            name: "AppKitPlusSwiftUI",
            url: "https://github.com/AppKitSupportProgram/AppKitPlus-Release/releases/download/\(version)/AppKitPlusSwiftUI.xcframework.zip",
            checksum: "2da50a9b04f78c18426e37b3a20bfa40bf1454a8551a5740abb0d86db677e4c2"
        ),
        .binaryTarget(
            name: "AppKitPlusSwiftUIStatic",
            url: "https://github.com/AppKitSupportProgram/AppKitPlus-Release/releases/download/\(version)/AppKitPlusSwiftUIStatic.xcframework.zip",
            checksum: "689243fae96a91bae80278c6ce24c55f9d3fd20a6ce5e302447caecb14432d60"
        ),
        .binaryTarget(
            name: "UIKitPlus",
            url: "https://github.com/AppKitSupportProgram/AppKitPlus-Release/releases/download/\(version)/UIKitPlus.xcframework.zip",
            checksum: "4465dcc799c0cf91e61377e80b854911e857ce0a86c14ffad1dc716644fab44a"
        ),
    ]
)
