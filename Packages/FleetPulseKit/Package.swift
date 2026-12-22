// swift-tools-version: 6.2
import PackageDescription

// Platform floor: iOS 26 / macOS 26. The only simulator runtimes installed when this was built were
// iOS 26.5 and 27.0, so 26.0 is the lowest major version that has actually been run. The package has
// no UI code, which is what lets `swift test` run it on the Mac host.
let package = Package(
    name: "FleetPulseKit",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "FleetPulseKit", targets: ["FleetPulseKit"]),
    ],
    targets: [
        .target(name: "FleetPulseKit"),
        .testTarget(
            name: "FleetPulseKitTests",
            dependencies: ["FleetPulseKit"],
            // Symlink to ../../../../api/fixtures, the vendored contract fixtures.
            resources: [.copy("Fixtures")]
        ),
    ],
    swiftLanguageModes: [.v6]
)
