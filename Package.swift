// swift-tools-version: 5.9
import PackageDescription

#if os(Linux)
let kit = Target.target(name: "FolioScanKit", path: "Sources", exclude: ["iOS"])
#else
let kit = Target.target(name: "FolioScanKit", path: "Sources")
#endif

let package = Package(
    name: "FolioScanKit",
    platforms: [.iOS(.v17)],
    products: [.library(name: "FolioScanKit", targets: ["FolioScanKit"])],
    targets: [
        kit,
        .testTarget(name: "CoreTests", dependencies: ["FolioScanKit"], path: "Tests/Core")
    ]
)
