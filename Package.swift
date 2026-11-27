// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "GlanceTranslate",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "GlanceTranslate",
            path: "Sources/GlanceTranslate"
        )
    ]
)
