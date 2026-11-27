// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "XXTExplorer",
    platforms: [.iOS(.v16)],
    products: [
        .library(name: "XXTExplorerCore", targets: ["XXTExplorerCore"])
    ],
    targets: [
        .target(
            name: "XXTExplorerCore",
            path: "Sources",
            resources: [.process("Resources")]
        )
    ]
)
