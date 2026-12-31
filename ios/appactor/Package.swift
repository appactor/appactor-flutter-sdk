// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "appactor",
    platforms: [
        .iOS("16.0")
    ],
    products: [
        .library(name: "appactor", targets: ["AppActorFlutter", "AppActorFlutterHeaders"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework"),
        .package(url: "https://github.com/appactor/appactor-ios-sdk.git", exact: "0.1.18")
    ],
    targets: [
        .target(
            name: "AppActorFlutter",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework"),
                .product(name: "AppActorPlugin", package: "appactor-ios-sdk")
            ],
            resources: [
                .process("PrivacyInfo.xcprivacy")
            ]
        ),
        .target(
            name: "AppActorFlutterHeaders",
            dependencies: ["AppActorFlutter"]
        )
    ]
)
