import AlbumExport
import AlbumImporter
import ComposableArchitecture
import ExportFeature
import Foundation
import OutlineFeature
import PageScanner
import Persistence
import PhotoViews
import PrintFeature
import SQLiteData
import SampleAlbum
import SnapshotTesting
import SwiftUI
import Testing
import VisoCore

@testable import AppFeature

/// The images are recorded on the simulator that CI uses: iPhone 17, iOS 27.2. Record new ones with
/// `make record-snapshots`, and look at each one before committing it.
@Suite(.serialized) struct AppSnapshotTests {
  @Test(arguments: [Look.light, .dark, .largeText])
  func emptyLibrary(look: Look) async throws {
    let database = try DatabaseQueue.inMemory()
    try await withDependencies {
      $0.defaultDatabase = database
      $0.photoLoader = .testValue
    } operation: {
      try await assertScreen(appView(), look: look)
    }
  }

  /// The photos on the first page are found, and the second page is still to come.
  @Test func importNextToAnAlbum() async throws {
    try await withSampleAlbum { _ in
      @Dependency(\.defaultDatabase) var database
      let page = try #require(
        try await database.read { db in try Page.order(by: \.position).fetchOne(db) })
      var state = AppFeature.State()
      try await state.library.$albums.load()
      state.library.isImporting = true
      state.library.importProgress = ImportProgress(
        pageCount: 2,
        pages: [
          .init(imageName: page.imageName, aspectRatio: page.aspectRatio, outlines: outlines[0])
        ])
      try await assertScreen(
        AppView(store: Store(initialState: state) { AppFeature() }), look: .dark)
    }
  }

  @Test(arguments: [Look.light, .dark, .largeText])
  func album(look: Look) async throws {
    try await withSampleAlbum { album in
      try await assertScreen(appView(album: album), look: look)
    }
  }

  @Test func cornerEditor() async throws {
    try await withSampleAlbum { _ in
      @Dependency(\.defaultDatabase) var database
      let page = try #require(
        try await database.read { db in try Page.order(by: \.position).fetchOne(db) })
      @Dependency(\.photoLoader) var photoLoader
      let store = Store(initialState: OutlineFeature.State(addingTo: page)) { OutlineFeature() }
      try await assertScreen(
        OutlineView(store: store).environment(\.photoLoader, photoLoader), look: .dark)
    }
  }

  @Test(arguments: [Look.light, .dark, .largeText])
  func photoWithTwoDates(look: Look) async throws {
    try await withSampleAlbum { album in
      try await assertScreen(appView(album: album, print: "Bill"), look: look)
    }
  }

  @Test(arguments: [Look.light, .dark])
  func wideAlbum(look: Look) async throws {
    try await assertWideAlbum(look: look, size: CGSize(width: 1210, height: 834))
  }

  /// An 11-inch iPad held upright: too narrow for the page column, too wide for the iPhone layout.
  @Test func uprightAlbum() async throws {
    try await assertWideAlbum(look: .dark, size: CGSize(width: 834, height: 1210))
  }

  /// Years nobody named must not show up on the timeline.
  @Test func wideAlbumWithoutDates() async throws {
    try await assertWideAlbum(look: .light, size: CGSize(width: 1210, height: 834)) {
      @Dependency(\.defaultDatabase) var database
      try await database.write { db in try Account.delete().execute(db) }
    }
  }

  @Test(arguments: [Look.light, .dark, .largeText])
  func exportOnPhone(look: Look) async throws {
    try await assertExport(look: look) { _ in }
  }

  /// The sheet on an iPad, halfway through the album.
  @Test func exportInProgress() async throws {
    try await assertExport(look: .dark, size: CGSize(width: 870, height: 910)) { state in
      let photo = state.items[4].id
      state.shownID = photo
      state.status = .exporting(ExportProgress(photo: photo, finishedPhotos: 4, photoCount: 9))
    }
  }

  private func assertExport(
    look: Look, size: CGSize? = nil, testName: String = #function,
    prepare: (inout ExportFeature.State) -> Void
  ) async throws {
    try await withSampleAlbum { id in
      let album = AlbumFeature.State(albumID: id)
      try await album.$contents.load()
      var state = ExportFeature.State(
        albumID: id, items: album.contents.timeline, pageCount: album.contents.pages.count)
      prepare(&state)
      @Dependency(\.photoLoader) var photoLoader
      let view = ExportView(store: Store(initialState: state) { ExportFeature() })
        .environment(\.photoLoader, photoLoader)
      try await assertScreen(view, look: look, size: size, testName: testName)
    }
  }

  private func assertWideAlbum(
    look: Look, size: CGSize, testName: String = #function,
    prepare: () async throws -> Void = {}
  ) async throws {
    try await withSampleAlbum { album in
      try await prepare()
      var state = AlbumFeature.State(albumID: album)
      state.print = PrintFeature.State(printID: try printID("Bill"))
      let store = Store(initialState: state) { AlbumFeature() }
      @Dependency(\.photoLoader) var photoLoader
      // An iPhone in portrait calls every window narrow, so the wide layout is asked for by name.
      let view = NavigationStack {
        AlbumView(store: store).environment(\.horizontalSizeClass, .regular)
      }
      .environment(\.photoLoader, photoLoader)
      try await assertScreen(view, look: look, size: size, testName: testName)
    }
  }

  private func appView(album: Album.ID? = nil, print title: String? = nil) throws -> some View {
    var state = AppFeature.State()
    state.album = album.map { AlbumFeature.State(albumID: $0) }
    if let title { state.album?.print = PrintFeature.State(printID: try printID(title)) }
    return AppView(store: Store(initialState: state) { AppFeature() })
  }

  private func printID(_ title: String) throws -> Print.ID {
    @Dependency(\.defaultDatabase) var database
    let print = try database.read { db in try Print.where { $0.title.eq(title) }.fetchOne(db) }
    return try #require(print).id
  }

  /// Runs a test with the real sample album. Only the detector is replaced, because its result may
  /// change with the system.
  private func withSampleAlbum(_ test: (Album.ID) async throws -> Void) async throws {
    let files = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: files) }
    let database = try DatabaseQueue.inMemory()
    try await withDependencies {
      $0.date.now = Date(timeIntervalSince1970: 0)
      $0.defaultDatabase = database
      $0.uuid = .incrementing
      $0.photoStore = .files(in: files)
      $0.pageScanner = .liveValue
      let pages = LockIsolated(outlines)
      $0.pageScanner.findPrints = { _ in pages.withValue { $0.removeFirst() } }
    } operation: {
      let album = try await AlbumImporter.liveValue.importSample { _ in }
      let loader = PhotoLoader.liveValue
      // Every image is in memory before the screen appears, so a slow machine can't miss one.
      let pages = try await database.read { db in try Page.fetchAll(db) }
      let prints = try await database.read { db in try Print.fetchAll(db) }
      for page in pages {
        _ = try await loader.image(Photo(imageName: page.imageName, size: .screen))
        for print in prints where print.pageID == page.id {
          for size in [Photo.Size.thumbnail, .screen] {
            _ = try await loader.image(
              Photo(imageName: page.imageName, outline: print.outline, size: size))
          }
        }
      }
      try await withDependencies {
        $0.photoLoader = loader
      } operation: {
        try await test(album)
      }
    }
  }
}

/// Corners on the two sample pages, in pixels of a page 1,500 wide.
nonisolated private let outlines: [[Quad]] = [
  page(
    height: 1041,
    [125, 78, 389, 79, 391, 550, 126, 552], [498, 218, 960, 222, 959, 463, 495, 457],
    [1098, 121, 1375, 124, 1371, 465, 1093, 461], [315, 621, 622, 617, 625, 875, 318, 878],
    [795, 584, 1329, 586, 1327, 881, 795, 874]),
  page(
    height: 1041,
    [87, 76, 862, 71, 870, 524, 88, 534], [1058, 75, 1280, 76, 1267, 513, 1059, 509],
    [193, 648, 654, 639, 661, 992, 200, 971], [894, 581, 1360, 580, 1362, 980, 898, 982]),
]

nonisolated private func page(height: Double, _ outlines: [Double]...) -> [Quad] {
  outlines.map { numbers in
    func point(_ index: Int) -> Quad.Point {
      .init(x: numbers[index * 2] / 1500, y: numbers[index * 2 + 1] / height)
    }
    return Quad(
      topLeft: point(0), topRight: point(1), bottomRight: point(2), bottomLeft: point(3))
  }
}
