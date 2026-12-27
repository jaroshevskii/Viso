import ComposableArchitecture
import DependenciesTestSupport
import Foundation
import Persistence
import SQLiteData
import Testing
import VisoCore

@testable import OutlineFeature

private let page = Page(id: UUID(2), albumID: UUID(1), imageName: "page", aspectRatio: 1.5)
private let photo = Print(
  id: UUID(3), pageID: page.id, position: 2, title: "Bill",
  outline: Quad(x: 0.2, y: 0.2, width: 0.2, height: 0.2))

@MainActor
@Suite(
  .dependencies {
    let database = try DatabaseQueue.inMemory()
    try database.write { db in
      try Album.insert { Album(id: UUID(1), createdAt: .distantPast) }.execute(db)
      try Page.insert { page }.execute(db)
      try Print.insert { photo }.execute(db)
    }
    $0.defaultDatabase = database
    $0.uuid = .incrementing
  }
) struct OutlineFeatureTests {
  @Dependency(\.defaultDatabase) private var database

  @Test func addedPhotoComesLastOnThePage() async throws {
    let store = TestStore(initialState: OutlineFeature.State(addingTo: page)) {
      OutlineFeature()
    }
    let outline = store.state.outline
    await store.send(.saveTapped)
    await store.receive(\.delegate.saved, UUID(0))
    let prints = try await prints()
    #expect(prints.map(\.id) == [photo.id, UUID(0)])
    // Positions 0 and 1 are free because their photos were removed.
    #expect(prints.map(\.position) == [2, 3])
    #expect(prints.last?.outline == outline)
  }

  @Test func movedCornersKeepTheRestOfThePhoto() async throws {
    let store = TestStore(initialState: OutlineFeature.State(editing: photo, on: page)) {
      OutlineFeature()
    }
    let expected = try #require(photo.outline.moving(.topLeft, to: .init(x: 0.1, y: 0.15)))
    await store.send(.cornerMoved(.topLeft, to: .init(x: 0.1, y: 0.15))) {
      $0.outline = expected
    }
    await store.send(.saveTapped)
    await store.receive(\.delegate.saved, photo.id)
    var saved = photo
    saved.outline = expected
    #expect(try await prints() == [saved])
  }

  @Test func cornerStopsAtTheEdgeOfThePageAndNeverFolds() async throws {
    let store = TestStore(initialState: OutlineFeature.State(editing: photo, on: page)) {
      OutlineFeature()
    }
    await store.send(.cornerMoved(.topLeft, to: .init(x: -0.4, y: -0.1))) {
      $0.outline = photo.outline.moving(.topLeft, to: .init(x: 0, y: 0))!
    }
    // Past the opposite corner.
    await store.send(.cornerMoved(.topLeft, to: .init(x: 0.6, y: 0.6)))
  }

  private func prints() async throws -> [Print] {
    try await database.read { db in try Print.order(by: \.position).fetchAll(db) }
  }
}
