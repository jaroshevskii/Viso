import ComposableArchitecture
import DependenciesTestSupport
import Foundation
import Persistence
import SQLiteData
import Testing
import VisoCore

@testable import LibraryFeature

private struct ImportFailed: LocalizedError {
  var errorDescription: String? { "The disk is full." }
}

@MainActor
@Suite(.dependencies { $0.defaultDatabase = try .inMemory() })
struct LibraryFeatureTests {
  @Dependency(\.defaultDatabase) private var database

  @Test func openingTheSampleImportsItOnce() async {
    let id = UUID()
    let (pagesRead, finishReading) = AsyncStream.makeStream(of: Void.self)
    let store = TestStore(initialState: LibraryFeature.State()) {
      LibraryFeature()
    } withDependencies: {
      $0.albumImporter.importSample = {
        for await _ in pagesRead { break }
        return id
      }
    }
    await store.send(.sampleTapped) { $0.isImporting = true }
    // A second tap while the pages are being read does nothing.
    await store.send(.sampleTapped)
    // Deleting would take the files of the pages that aren't in the database yet.
    let album = LibraryAlbum(
      album: Album(id: UUID(), createdAt: .distantPast), cover: nil, pageCount: 0, photoCount: 0)
    await store.send(.deleteTapped(album))
    finishReading.yield()
    await store.receive(\.importFinished) { $0.isImporting = false }
    await store.receive(\.delegate.open, id)
  }

  @Test func failedImportIsExplainedAndLeavesNoFiles() async {
    let keptFiles = LockIsolated<Set<String>?>(nil)
    let store = TestStore(initialState: LibraryFeature.State()) {
      LibraryFeature()
    } withDependencies: {
      $0.albumImporter.importPages = { _ in throw ImportFailed() }
      $0.photoStore.removeAll = { keptFiles.setValue($0) }
    }
    await store.send(.pagesPicked([Data()])) { $0.isImporting = true }
    await store.receive(\.failed) {
      $0.isImporting = false
      $0.alert = AlertState {
        TextState("The pages weren't added")
      } message: {
        TextState("The disk is full.")
      }
    }
    #expect(keptFiles.value == [])
  }

  @Test func deletingAnAlbumKeepsTheFilesOfOthers() async throws {
    let (first, second) = (UUID(), UUID())
    try await database.write { db in
      for (id, image) in [(first, "first"), (second, "second")] {
        try Album.insert { Album(id: id, title: image, createdAt: .distantPast) }.execute(db)
        try Page.insert { Page(id: UUID(), albumID: id, imageName: image, aspectRatio: 1) }
          .execute(db)
      }
    }
    let keptFiles = LockIsolated<Set<String>?>(nil)
    let store = TestStore(initialState: LibraryFeature.State()) {
      LibraryFeature()
    } withDependencies: {
      $0.photoStore.removeAll = { keptFiles.setValue($0) }
    }
    store.exhaustivity = .off
    try await store.state.$albums.load()
    let album = try #require(store.state.albums.first { $0.id == first })
    #expect(album.pageCount == 1)

    await store.send(.deleteTapped(album)) { $0.alert = .confirmDelete(album) }
    #expect(
      try await database.read { db in try Album.fetchCount(db) } == 2, "not before the answer")
    await store.send(.alert(.presented(.confirmDelete(first)))) { $0.alert = nil }
    await store.finish()

    #expect(try await database.read { db in try Album.fetchAll(db) }.map(\.id) == [second])
    #expect(keptFiles.value == ["second"])
  }
}
