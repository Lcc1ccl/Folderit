// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Folderit",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "FolderitDomain", targets: ["FolderitDomain"]),
        .library(name: "FolderitServices", targets: ["FolderitServices"]),
        .executable(name: "FolderitApp", targets: ["FolderitApp"]),
    ],
    targets: [
        .target(
            name: "FolderitDomain",
            path: "Sources/FolderitDomain",
            resources: [.process("Resources")]
        ),
        .target(
            name: "FolderitServices",
            dependencies: ["FolderitDomain"],
            path: "Sources/FolderitServices",
            exclude: [
                "PathTransfer/ChromeDialogPathTransferAdapter.swift",
                "PathTransfer/AXPathApplyVerifier.swift",
            ]
        ),
        .executableTarget(
            name: "FolderitApp",
            dependencies: [
                "FolderitDomain",
                "FolderitServices",
            ],
            path: "Sources/FolderitApp"
        ),
        .testTarget(
            name: "FolderitDomainContractFreezeTests",
            dependencies: [
                "FolderitDomain",
                "FolderitServices",
            ],
            path: "Tests/FolderitDomainContractFreezeTests"
        ),
        .testTarget(
            name: "FolderitAppTests",
            dependencies: [
                "FolderitApp",
                "FolderitDomain",
                "FolderitServices",
            ],
            path: "Tests/FolderitAppTests"
        ),
    ]
)
