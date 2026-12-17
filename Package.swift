// swift-tools-version:6.2
import PackageDescription

/// FuFF Suite: eine App mit allen FuFF-Werkzeugen.
/// Jedes Werkzeug ist eine eigene Bibliothek (Sources/<Name>Tool), die App (Sources/FuFFSuite) setzt sie zusammen.
let v5: [SwiftSetting] = [.swiftLanguageMode(.v5)]

let package = Package(
    name: "FuFFSuite",
    platforms: [.macOS(.v14)],     // Sonoma (2023); Übersetzen ab 15, Zusammenfassen ab 26
    dependencies: [
        .package(url: "https://github.com/argmaxinc/argmax-oss-swift.git", from: "1.1.0")
    ],
    targets: [
        .executableTarget(
            name: "FuFFSuite",
            dependencies: ["TranscribeTool", "ConvertTool", "SchnittlisteTool", "InsertlisteTool", "DialoglisteTool", "AKMListeTool", "FuFFCore"],
            swiftSettings: v5
        ),
        .target(
            name: "TranscribeTool",
            dependencies: [
                .product(name: "WhisperKit", package: "argmax-oss-swift"),
                .product(name: "SpeakerKit", package: "argmax-oss-swift"),
            ],
            swiftSettings: v5
        ),
        .target(name: "ConvertTool", swiftSettings: v5),
        .target(name: "SchnittlisteTool", dependencies: ["FuFFCore"], swiftSettings: v5),
        .target(name: "InsertlisteTool", dependencies: ["FuFFCore"], swiftSettings: v5),
        .target(name: "DialoglisteTool", dependencies: ["FuFFCore"], swiftSettings: v5),
        .target(name: "AKMListeTool", dependencies: ["FuFFCore"], swiftSettings: v5),
        // Gemeinsam: Bildraten, Timecode, EDL (CMX3600), Produktionsdaten (.fuffprod)
        .target(name: "FuFFCore", swiftSettings: v5),
    ]
)
