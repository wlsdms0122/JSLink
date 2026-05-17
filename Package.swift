// swift-tools-version: 6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "JSLink",
    platforms: [
        .iOS(.v17),
        .macOS(.v15)
    ],
    products: [
        .library(
            name: "JSLink",
            targets: ["JSLink"]
        )
    ],
    targets: [
        .target(
            name: "JSLink"
        ),
        .testTarget(
            name: "JSLinkTests",
            dependencies: ["JSLink"]
        )
    ]
)
