import AppFeature
import ComposableArchitecture
import SwiftUI

@main
struct VisoApp: App {
  // Unit tests run inside the app and bring their own screens and data.
  private let root = isTesting ? nil : LaunchView()

  var body: some Scene {
    WindowGroup { root }
  }
}
