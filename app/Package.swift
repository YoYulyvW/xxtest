// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "XXTouchReplica",
    platforms: [.iOS(.v15)],
    products: [
        .library(name: "XXTouchReplicaCore", targets: ["XXTouchReplicaCore"])
    ],
    targets: [
        // Lua 5.3.6 运行时（C 源码，MIT）
        .target(
            name: "CLua",
            path: "Sources/CLua",
            publicHeadersPath: ".",
            cSettings: [
                .headerSearchPath("."),
                .define("LUA_USE_LINUX", to: "0"),
                .unsafeFlags(["-DLUA_COMPAT_5_2"]),
            ]
        ),
        .target(
            name: "XXTouchReplicaCore",
            dependencies: ["CLua"],
            path: "Sources",
            exclude: ["CLua"],
            resources: [.process("Resources")],
            swiftSettings: [.unsafeFlags(["-Xcc", "-I", "Sources/CLua"])]
        )
    ]
)
