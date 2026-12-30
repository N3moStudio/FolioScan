// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "FolioScanKit",
    platforms: [.iOS(.v17)],
    products: [.library(name: "FolioScanKit", targets: ["FolioScanKit"])],
    targets: [
        .target(name: "FolioScanKit", path: "Sources", exclude: ["Assets.xcassets"])
    ]
)
