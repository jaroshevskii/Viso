// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "VisoKit",
  platforms: [.iOS(.v26), .macOS(.v26)],
  products: [
    .library(name: "VisoCore", targets: ["VisoCore"])
  ],
  targets: [
    .target(name: "VisoCore"),
    .testTarget(name: "VisoCoreTests", dependencies: ["VisoCore"]),
  ],
  swiftLanguageModes: [.v6]
)
