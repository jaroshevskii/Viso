import ComposableArchitecture
import SnapshotTesting
import SwiftUI
import Testing

@testable import AppFeature

/// The images are recorded on the simulator that CI uses: iPhone 17, iOS 27.2. Record new ones with
/// `make record-snapshots`, and look at each one before committing it.
@Suite(.serialized) struct AppSnapshotTests {
  @Test(arguments: [Look.light, .dark, .largeText])
  func emptyLibrary(look: Look) async throws {
    try await assertScreen(
      AppView(store: Store(initialState: AppFeature.State()) { AppFeature() }), look: look)
  }
}
