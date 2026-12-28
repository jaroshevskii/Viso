import Dependencies
import DesignSystem
import SwiftUI

/// Shows a page or a print, and says so if it can't be read.
///
/// The image fills the space it gets. The caller sets the shape.
package struct PhotoView: View {
  private enum Phase {
    case loading, failed
    case loaded(CGImage)
  }

  private let photo: Photo
  @State private var phase = Phase.loading
  @Dependency(\.photoLoader) private var loader

  package init(_ photo: Photo) {
    self.photo = photo
  }

  package var body: some View {
    ZStack {
      switch phase {
      case .loading:
        Rectangle().fill(Palette.separator)
      case .loaded(let image):
        Image(decorative: image, scale: 1).resizable().scaledToFill()
      case .failed:
        Rectangle().fill(Palette.separator)
        Image(systemName: "photo.badge.exclamationmark")
          .foregroundStyle(Palette.text)
          .accessibilityLabel("This photo can't be opened")
      }
    }
    .task(id: photo) {
      // The last photo must not stay under the next one's title.
      phase = .loading
      do {
        let image = try await loader.image(photo)
        // Loading doesn't stop when the view moves on to another photo.
        try Task.checkCancellation()
        phase = .loaded(image)
      } catch {
        if !Task.isCancelled { phase = .failed }
      }
    }
  }
}
