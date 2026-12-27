import SnapshotTesting
import SwiftUI
import Testing
import UIKit

/// The appearances every key screen is checked in.
nonisolated enum Look: String, CustomTestStringConvertible {
  case light, dark, largeText

  var testDescription: String { rawValue }
}

/// Compares a full screen with its recorded image.
///
/// The view is shown in a window of the running app, because glass renders nowhere else.
func assertScreen(
  _ view: some View, look: Look, fileID: StaticString = #fileID, file: StaticString = #filePath,
  testName: String = #function, line: UInt = #line, column: UInt = #column
) async throws {
  let window = UIWindow(windowScene: try await activeScene())
  window.overrideUserInterfaceStyle = look == .dark ? .dark : .light
  // The simulator's own settings must not change the image.
  window.traitOverrides.preferredContentSizeCategory =
    look == .largeText ? .accessibilityLarge : .large
  window.traitOverrides.accessibilityContrast = .normal
  window.rootViewController = UIHostingController(rootView: view)
  window.makeKeyAndVisible()
  defer { window.isHidden = true }
  // Glass and symbols finish drawing a few frames after the first layout.
  try await Task.sleep(for: .milliseconds(500))

  let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
    #expect(window.drawHierarchy(in: window.bounds, afterScreenUpdates: true))
  }
  assertSnapshot(
    of: image, as: .image(perceptualPrecision: 0.98), named: look.rawValue, fileID: fileID,
    file: file, testName: testName, line: line, column: column)
}

private func activeScene() async throws -> UIWindowScene {
  for _ in 0..<100 {
    for case let scene as UIWindowScene in UIApplication.shared.connectedScenes
    where scene.activationState == .foregroundActive {
      return scene
    }
    try await Task.sleep(for: .milliseconds(50))
  }
  throw SceneError.notActive
}

private enum SceneError: Error {
  case notActive
}
