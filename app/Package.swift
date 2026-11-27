// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "XXTouchReplica",
    platforms: [.iOS(.v15)],
    products: [
        .library(name: "XXTouchReplicaCore", targets: ["XXTouchReplicaCore"])
    ],
    targets: [
        .target(
            name: "XXTouchReplicaCore",
            path: "Sources",
            resources: [.process("Resources")]
        )
    ]
)
