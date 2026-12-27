import AlbumExport
import ComposableArchitecture
import Foundation
import Testing

@testable import ExportFeature

private struct DiskFull: LocalizedError {
  var errorDescription: String? { "The disk is full." }
}

@MainActor
@Suite struct ExportFeatureTests {
  @Test func failedExportCanBeRepeated() async {
    let file = ExportedFile(
      url: URL(filePath: "/Album.zip"), pageCount: 1, photoCount: 2, accountCount: 3,
      byteCount: 4)
    let results = LockIsolated<[Result<ExportedFile, DiskFull>]>([
      .failure(DiskFull()), .success(file),
    ])
    let store = TestStore(initialState: ExportFeature.State(albumID: UUID(1))) {
      ExportFeature()
    } withDependencies: {
      $0.albumExporter.export = { id in
        #expect(id == UUID(1))
        return try results.withValue { $0.removeFirst() }.get()
      }
    }
    await store.send(.task)
    await store.receive(\.failed) { $0.status = .failed("The disk is full.") }
    await store.send(.retryTapped) { $0.status = .preparing }
    await store.receive(\.prepared) { $0.status = .ready(file) }
  }
}
