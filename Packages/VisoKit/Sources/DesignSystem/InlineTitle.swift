import SwiftUI

extension View {
  /// A small title in the bar. The package's tests run on macOS, where this doesn't exist.
  package func inlineTitle() -> some View {
    #if os(iOS)
      navigationBarTitleDisplayMode(.inline)
    #else
      self
    #endif
  }
}
