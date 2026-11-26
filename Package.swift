// swift-tools-version: 6.2
// HjklCore holds the platform-free logic (Hacker News API, models, HTML parsing, feed queue,
// pagination, summary prompts). `swift test` runs its tests without a simulator. The app target
// in project.yml compiles these sources directly, so app files never `import HjklCore`.
import PackageDescription

let package = Package(
    name: "HjklCore",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [.library(name: "HjklCore", targets: ["HjklCore"])],
    targets: [
        .target(name: "HjklCore"),
        .testTarget(
            name: "HjklCoreTests",
            dependencies: ["HjklCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
