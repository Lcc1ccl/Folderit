// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FolderSwing",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "FolderSwingDomain", targets: ["FolderSwingDomain"]),
        .library(name: "FolderSwingServices", targets: ["FolderSwingServices"]),
        .executable(name: "FolderSwingApp", targets: ["FolderSwingApp"]),
    ],
    targets: [
        .target(
            name: "FolderSwingDomain",
            path: "Sources/FolderSwingDomain"
        ),
        .target(
            name: "FolderSwingServices",
            dependencies: ["FolderSwingDomain"],
            path: "Sources/FolderSwingServices"
        ),
        .executableTarget(
            name: "FolderSwingApp",
            dependencies: [
                "FolderSwingDomain",
                "FolderSwingServices",
            ],
            path: "Sources/FolderSwingApp"
        ),
        .testTarget(
            name: "FolderSwingDomainContractFreezeTests",
            dependencies: [
                "FolderSwingDomain",
                "FolderSwingServices",
            ],
            path: "Tests/FolderSwingDomainContractFreezeTests"
        ),
    ]
)
