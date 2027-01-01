// swift-tools-version: 5.9
//
// AppKitPlus, AppKitPlusSwiftUI and UIKitPlus are in testing. No API or ABI stability is promised — any
// release may remove classes, change layouts, or change protocol requirements. Read the
// release notes before upgrading.
//
// Written by the source repository's Scripts/publish-release.sh on every release.

import PackageDescription

let version = "0.37.0"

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
            checksum: "ed52adb337f7448aa12b9eecbc9b2e8e822cc22fb36b3d8e75d337866efc30a4"
        ),
        .binaryTarget(
            name: "AppKitPlusStatic",
            url: "https://github.com/AppKitSupportProgram/AppKitPlus-Release/releases/download/\(version)/AppKitPlusStatic.xcframework.zip",
            checksum: "fb5f42345a7617d04f405f235ac38887bbf565e6e15c15ac3e27b7514b8abc41"
        ),
        .binaryTarget(
            name: "AppKitPlusSwiftUI",
            url: "https://github.com/AppKitSupportProgram/AppKitPlus-Release/releases/download/\(version)/AppKitPlusSwiftUI.xcframework.zip",
            checksum: "8b45e50aa788f6b2b87d3c17745bd4745ac90b748a472ad190a7b4f0767b14c4"
        ),
        .binaryTarget(
            name: "AppKitPlusSwiftUIStatic",
            url: "https://github.com/AppKitSupportProgram/AppKitPlus-Release/releases/download/\(version)/AppKitPlusSwiftUIStatic.xcframework.zip",
            checksum: "5bb095e095358b2e1bca979c1fc1c05857729572dedf2261da208f9a35dd3613"
        ),
        .binaryTarget(
            name: "UIKitPlus",
            url: "https://github.com/AppKitSupportProgram/AppKitPlus-Release/releases/download/\(version)/UIKitPlus.xcframework.zip",
            checksum: "213b98095795c8f7aad06bd4595aa1b5877656a19ce2e5ec7a3fd80447a1f975"
        ),
    ]
)
