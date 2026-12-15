// swift-tools-version: 5.10
// OpenSkydive macOS app: menu bar, permission onboarding, control HUD, settings and the
// supervisor of the local JS service. Built into OpenSkydive.app by build.sh.
import PackageDescription

let package = Package(
    name: "OpenSkydive",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "OpenSkydive",
            path: "Sources/OpenSkydive",
            linkerSettings: [
                .linkedFramework("Carbon"),
                .linkedFramework("Speech"),
                .linkedFramework("AVFoundation"),
            ]
        ),
    ]
)
