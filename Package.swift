// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "Fella",
    platforms: [
        .iOS(.v17),
    ],
    products: [
        // xtool expects one library product representing the iOS app.
        .library(
            name: "Fella",
            targets: ["Fella"]
        ),
    ],
    targets: [
        .target(
            name: "Fella"
        ),
    ]
)
