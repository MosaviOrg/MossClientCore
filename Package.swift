// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "MossClientCore",
    platforms: [
        .iOS(.v15)
    ],
    products: [
        .library(
            name: "MossClientCore",
            targets: ["MossClientCore"]
        ),
        .library(
            name: "MossClientNet",
            targets: ["MossClientNet"]
        ),
        .library(
            name: "MossClientDB",
            targets: ["MossClientDB"]
        ),
        .library(
            name: "MossClientRelay",
            targets: ["MossClientRelay"]
        )
    ],
    dependencies: [
        .package(
            url: "https://github.com/MosaviOrg/MossKit.git",
            exact: "2.0.2"
        ),
        .package(
            url: "https://github.com/Tencent/wcdb.git",
            .upToNextMinor(from: "2.1.16")
        ),
        .package(
            url: "https://github.com/MosaviOrg/MossNostrKit.git",
            from: "0.3.2"
        ),
        .package(
            url: "https://github.com/ashleymills/Reachability.swift.git",
            .upToNextMinor(from: "5.2.4")
        ),
        .package(
            url: "https://github.com/SDWebImage/SDWebImage.git",
            from: "5.21.7"
        ),
        .package(
            url: "https://github.com/MosaviOrg/KTVHTTPCache.git",
            exact: "3.2.0"
        ),
        .package(
            url: "https://github.com/Alamofire/Alamofire.git",
            from: "5.11.0"
        ),
        .package(
            url: "https://github.com/Moya/Moya.git",
            .upToNextMinor(from: "15.0.0")
        ),
        .package(
            url: "https://github.com/planetary-social/logger-ios",
            exact: "1.1.0"
        )
    ],
    targets: [
        .target(
            name: "MossClientCore",
            dependencies: [
                .product(
                    name: "MossKitExtension",
                    package: "MossKit"
                ),
                .product(
                    name: "Logger",
                    package: "logger-ios"
                ),
                .product(
                    name: "Reachability",
                    package: "Reachability.swift"
                )
            ]
        ),
        .target(
            name: "MossClientNet",
            dependencies: [
                "MossClientCore",
                .product(
                    name: "MossKit",
                    package: "MossKit"
                ),
                .product(
                    name: "MossNostrKit",
                    package: "MossNostrKit"
                ),
                .product(
                    name: "MossNostrKitRelay",
                    package: "MossNostrKit"
                ),
                .product(
                    name: "SDWebImage",
                    package: "SDWebImage"
                ),
                .product(
                    name: "KTVHTTPCache",
                    package: "KTVHTTPCache"
                ),
                .product(
                    name: "Alamofire",
                    package: "Alamofire"
                ),
                .product(
                    name: "Moya",
                    package: "Moya"
                )
            ]
        ),
        .target(
            name: "MossClientDB",
            dependencies: [
                "MossClientCore",
                .product(
                    name: "MossKit",
                    package: "MossKit"
                ),
                .product(
                    name: "WCDBSwiftDynamic",
                    package: "wcdb"
                ),
                .product(
                    name: "MossNostrKit",
                    package: "MossNostrKit"
                )
            ]
        ),
        .target(
            name: "MossClientRelay",
            dependencies: [
                "MossClientCore",
                "MossClientNet",
                "MossClientDB",
                .product(
                    name: "MossKit",
                    package: "MossKit"
                ),
                .product(
                    name: "MossNostrKit",
                    package: "MossNostrKit"
                ),
                .product(
                    name: "MossNostrKitRelay",
                    package: "MossNostrKit"
                ),
                .product(
                    name: "Moya",
                    package: "Moya"
                )
            ]
        ),
        .testTarget(
            name: "MossClientCoreTests",
            dependencies: ["MossClientCore"]
        ),
        .testTarget(
            name: "MossClientNetTests",
            dependencies: [
                "MossClientCore",
                "MossClientNet",
                .product(
                    name: "MossNostrKit",
                    package: "MossNostrKit"
                ),
                .product(
                    name: "Moya",
                    package: "Moya"
                )
            ]
        ),
        .testTarget(
            name: "MossClientDBTests",
            dependencies: [
                "MossClientDB",
                .product(
                    name: "WCDBSwiftDynamic",
                    package: "wcdb"
                )
            ]
        ),
        .testTarget(
            name: "MossClientRelayTests",
            dependencies: [
                "MossClientNet",
                "MossClientRelay",
                "MossClientDB",
                .product(
                    name: "MossKit",
                    package: "MossKit"
                ),
                .product(
                    name: "MossNostrKit",
                    package: "MossNostrKit"
                ),
                .product(
                    name: "MossNostrKitRelay",
                    package: "MossNostrKit"
                ),
                .product(
                    name: "Moya",
                    package: "Moya"
                )
            ],
            resources: [
                .process("Resources")
            ]
        )
    ]
)
