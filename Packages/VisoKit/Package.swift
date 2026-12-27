// swift-tools-version: 6.2
import PackageDescription

let composableArchitecture = Target.Dependency.product(
  name: "ComposableArchitecture", package: "swift-composable-architecture")

let dependencies: [Target.Dependency] = [
  .product(name: "Dependencies", package: "swift-dependencies"),
  .product(name: "DependenciesMacros", package: "swift-dependencies"),
]

let package = Package(
  name: "VisoKit",
  platforms: [.iOS(.v26), .macOS(.v26)],
  products: [
    .library(name: "AppFeature", targets: ["AppFeature"])
  ],
  dependencies: [
    .package(
      url: "https://github.com/pointfreeco/swift-composable-architecture", from: "1.27.1",
      traits: ["ComposableArchitecture2Deprecations"]),
    .package(url: "https://github.com/pointfreeco/sqlite-data", from: "1.13.0"),
    .package(url: "https://github.com/pointfreeco/swift-dependencies", from: "1.17.2"),
  ],
  targets: [
    .target(name: "VisoCore"),
    .testTarget(name: "VisoCoreTests", dependencies: ["VisoCore"]),

    .target(name: "PageScanner", dependencies: ["VisoCore"] + dependencies),
    .testTarget(
      name: "PageScannerTests", dependencies: ["PageScanner", "SampleAlbum"],
      resources: [.process("Resources")]),

    .target(
      name: "Persistence",
      dependencies: ["VisoCore", .product(name: "SQLiteData", package: "sqlite-data")]
        + dependencies),
    .testTarget(name: "PersistenceTests", dependencies: ["Persistence"]),

    .target(name: "SampleAlbum", dependencies: ["VisoCore"], resources: [.process("Resources")]),

    .target(
      name: "AlbumImporter",
      dependencies: ["PageScanner", "Persistence", "SampleAlbum", "VisoCore"] + dependencies),
    .testTarget(
      name: "AlbumImporterTests",
      dependencies: [
        "AlbumImporter", .product(name: "DependenciesTestSupport", package: "swift-dependencies"),
      ]),

    .target(name: "DesignSystem"),
    .testTarget(name: "DesignSystemTests", dependencies: ["DesignSystem"]),

    .target(
      name: "PhotoViews",
      dependencies: ["DesignSystem", "PageScanner", "Persistence", "VisoCore"] + dependencies),

    .target(
      name: "Timeline", dependencies: ["DesignSystem", "Persistence", "PhotoViews", "VisoCore"]),
    .testTarget(name: "PhotoViewsTests", dependencies: ["PhotoViews"]),
    .testTarget(name: "TimelineTests", dependencies: ["Timeline"]),

    .target(name: "AppFeature", dependencies: ["DesignSystem", composableArchitecture]),
  ],
  swiftLanguageModes: [.v6]
)
