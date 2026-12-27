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
///
/// - Parameter size: A wide window, such as on iPad. The default is the simulator's screen.
func assertScreen(
  _ view: some View, look: Look, size: CGSize? = nil, fileID: StaticString = #fileID,
  file: StaticString = #filePath,
  testName: String = #function, line: UInt = #line, column: UInt = #column
) async throws {
  let window = UIWindow(windowScene: try await activeScene())
  if let size {
    window.frame = CGRect(origin: .zero, size: size)
  }
  window.overrideUserInterfaceStyle = look == .dark ? .dark : .light
  // The simulator's own settings must not change the image.
  window.traitOverrides.preferredContentSizeCategory =
    look == .largeText ? .accessibilityLarge : .large
  window.traitOverrides.accessibilityContrast = .normal
  window.rootViewController = UIHostingController(rootView: view)
  window.makeKeyAndVisible()
  defer { window.isHidden = true }
  let image = try await settledImage(of: window)
  assertSnapshot(
    of: image, as: .image(perceptualPrecision: 0.98), named: look.rawValue, fileID: fileID,
    file: file, testName: testName, line: line, column: column)
}

/// Glass, symbols and outlines finish drawing some frames after the first layout, and a slow machine
/// needs longer. The screen is ready when three pictures in a row are the same.
private func settledImage(of window: UIWindow) async throws -> UIImage {
  // One pixel per point. At three, the photos made each reference image up to 10 MB.
  let format = UIGraphicsImageRendererFormat()
  format.scale = 1
  // Tinted glass is drawn in wide color or not from run to run. Nobody could see it in a review.
  format.preferredRange = .standard
  var last: Data?
  var repeats = 0
  for _ in 0..<40 {
    try await Task.sleep(for: .milliseconds(120))
    let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
      #expect(window.drawHierarchy(in: window.bounds, afterScreenUpdates: true))
    }
    let data = image.pngData()
    repeats = data == last ? repeats + 1 : 0
    if repeats == 2 { return image }
    last = data
  }
  throw ScreenError.neverSettled
}

private func activeScene() async throws -> UIWindowScene {
  for _ in 0..<100 {
    for case let scene as UIWindowScene in UIApplication.shared.connectedScenes
    where scene.activationState == .foregroundActive {
      return scene
    }
    try await Task.sleep(for: .milliseconds(50))
  }
  throw ScreenError.noActiveScene
}

private enum ScreenError: Error {
  case neverSettled, noActiveScene
}
