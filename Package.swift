// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "XDragonsAppPromo",
    platforms: [
        .iOS(.v15),
        .macOS(.v13),
    ],
    products: [
        .library(
            name: "XDragonsAppPromo",
            targets: ["XDragonsAppPromo"]
        ),
    ],
    targets: [
        .target(
            name: "XDragonsAppPromo",
            path: "Sources/XDragonsAppPromo"
        ),
        .testTarget(
            name: "XDragonsAppPromoTests",
            dependencies: ["XDragonsAppPromo"],
            path: "Tests/XDragonsAppPromoTests"
        ),
    ]
)
