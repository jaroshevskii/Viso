// swift-tools-version: 6.2
import PackageDescription

let composableArchitecture = Target.Dependency.product(
  name: "ComposableArchitecture", package: "swift-composable-architecture")

let package = Package(
  name: "VisoKit",
  platforms: [.iOS(.v26), .macOS(.v26)],
  products: [
    .library(name: "AppFeature", targets: ["AppFeature"])
  ],
  dependencies: [
    .package(
      url: "https://github.com/pointfreeco/swift-composable-architecture", from: "1.27.1",
      traits: ["ComposableArchitecture2Deprecations"])
  ],
  targets: [
    .target(name: "VisoCore"),
    .testTarget(name: "VisoCoreTests", dependencies: ["VisoCore"]),

    .target(name: "DesignSystem"),
    .testTarget(name: "DesignSystemTests", dependencies: ["DesignSystem"]),

    .target(name: "AppFeature", dependencies: ["DesignSystem", composableArchitecture]),
  ],
  swiftLanguageModes: [.v6]
)
