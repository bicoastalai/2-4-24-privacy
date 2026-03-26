// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TwoFourTwentyFour",
    platforms: [
        .iOS(.v17),
        .watchOS(.v10)
    ],
    products: [
        .library(
            name: "TwoFourTwentyFour",
            targets: ["TwoFourTwentyFour"]
        )
    ],
    dependencies: [
        .package(
            url: "https://github.com/supabase/supabase-swift",
            from: "2.0.0"
        )
    ],
    targets: [
        .target(
            name: "TwoFourTwentyFour",
            dependencies: [
                .product(name: "Supabase", package: "supabase-swift")
            ],
            path: "Shared"
        )
    ]
)
