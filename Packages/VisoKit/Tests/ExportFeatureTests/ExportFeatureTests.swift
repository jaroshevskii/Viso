import AlbumExport
import ComposableArchitecture
import Foundation
import Persistence
import Testing
import Timeline
import VisoCore

@testable import ExportFeature

private struct DiskFull: LocalizedError {
  var errorDescription: String? { "The disk is full." }
}

private let file = ExportedFile(
  url: URL(filePath: "/Album.zip"), pageCount: 1, photoCount: 2, accountCount: 3, byteCount: 4)

@MainActor
@Suite struct ExportFeatureTests {
  @Test func viewerFollowsTheExport() async {
    var options = ExportOptions()
    options.includesPages = false
    let steps = [
      ExportProgress(photo: UUID(11), finishedPhotos: 1, photoCount: 2),
      ExportProgress(photo: nil, finishedPhotos: 2, photoCount: 2),
    ]
    let store = TestStore(initialState: state) {
      ExportFeature()
    } withDependencies: {
      $0.albumExporter.export = { [options] id, chosen, report in
        #expect(id == UUID(1))
        #expect(chosen == options)
        for step in steps { await report(step) }
        return file
      }
    }
    await store.send(.binding(.set(\.options, options))) { $0.options = options }
    await store.send(.exportTapped) { $0.status = .exporting(nil) }
    await store.receive(\.progressed) {
      $0.status = .exporting(steps[0])
      $0.shownID = UUID(11)
    }
    // The last photo stays in the viewer while the archive is packed.
    await store.receive(\.progressed) { $0.status = .exporting(steps[1]) }
    await store.receive(\.prepared) { $0.status = .ready(file) }

    // Other settings need another archive.
    options.photoSize = .small
    await store.send(.binding(.set(\.options, options))) {
      $0.options = options
      $0.status = .choosing
    }
  }

  @Test func failedExportCanBeRepeated() async {
    let results = LockIsolated<[Result<ExportedFile, DiskFull>]>([
      .failure(DiskFull()), .success(file),
    ])
    let store = TestStore(initialState: state) {
      ExportFeature()
    } withDependencies: {
      $0.albumExporter.export = { _, _, _ in try results.withValue { $0.removeFirst() }.get() }
    }
    await store.send(.exportTapped) { $0.status = .exporting(nil) }
    await store.receive(\.failed) { $0.status = .failed("The disk is full.") }
    await store.send(.exportTapped) { $0.status = .exporting(nil) }
    await store.receive(\.prepared) { $0.status = .ready(file) }
  }

  @Test func cancellingStopsTheExport() async {
    let started = LockIsolated(0)
    let isDismissed = LockIsolated(false)
    let store = TestStore(initialState: state) {
      ExportFeature()
    } withDependencies: {
      $0.albumExporter.export = { _, _, _ in
        started.withValue { $0 += 1 }
        try await Task.never()
        return file
      }
      $0.dismiss = DismissEffect { isDismissed.setValue(true) }
    }
    await store.send(.exportTapped) { $0.status = .exporting(nil) }
    // A second tap doesn't start another one, and the filmstrip shows the progress.
    await store.send(.exportTapped)
    await store.send(.skimmed(to: UUID(11)))
    // Closing would throw the archive away without a word.
    await store.send(.closeTapped)
    #expect(!isDismissed.value)
    await store.send(.cancelTapped) { $0.status = .choosing }
    #expect(started.value == 1)
    await store.send(.skimmed(to: UUID(11))) { $0.shownID = UUID(11) }
    await store.send(.closeTapped).finish()
    #expect(isDismissed.value)
  }

  private var state: ExportFeature.State {
    let page = Page(id: UUID(2), albumID: UUID(1), imageName: "page", aspectRatio: 1)
    let items = [UUID(10), UUID(11)].map { id in
      TimelineItem(
        print: Print(
          id: id, pageID: page.id, outline: Quad(x: 0, y: 0, width: 0.5, height: 0.5)),
        page: page, accounts: [])
    }
    return ExportFeature.State(albumID: UUID(1), items: items, pageCount: 1)
  }
}
