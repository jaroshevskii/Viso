import DesignSystem
import SwiftUI

/// Shows a page or a print, and says so if it can't be read.
///
/// The image fills the space it gets. The caller sets the shape.
package struct PhotoView: View {
  /// What came back, and for which photo. The last photo must not stay under the next one's title.
  private struct Result {
    let photo: Photo
    /// `nil` if the photo can't be read.
    let image: CGImage?
  }

  private let photo: Photo
  @State private var result: Result?
  @Environment(\.photoLoader) private var loader

  package init(_ photo: Photo) {
    self.photo = photo
  }

  package var body: some View {
    let loaded = result?.photo == photo ? result : nil
    // A sharp photo that can't be read must say so, even if its small version is at hand.
    let image = if let loaded { loaded.image } else { inMemory }
    // An overlay, so an image that is a little wider than its outline can't push its frame apart.
    Color.clear
      .overlay {
        if let image {
          Image(decorative: image, scale: 1).resizable().scaledToFill().transition(.opacity)
        } else if loaded != nil {
          Rectangle().fill(Palette.separator)
          Image(systemName: "photo.badge.exclamationmark")
            .foregroundStyle(Palette.text)
            .accessibilityLabel("This photo can't be opened")
        } else {
          LoadingPlaceholder()
        }
      }
      .clipped()
      .task(id: photo) {
        if let image = loader.cached(photo) {
          // Kept here as well, because the memory cache may drop it while it is on screen.
          result = Result(photo: photo, image: image)
          return
        }
        let loaded: Result
        do {
          loaded = Result(photo: photo, image: try await loader.image(photo))
        } catch {
          loaded = Result(photo: photo, image: nil)
        }
        // The view may have moved on to another photo.
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.25)) { result = loaded }
      }
  }

  /// The photo itself, or its small version until the sharp one is ready.
  private var inMemory: CGImage? {
    loader.cached(photo) ?? loader.cached(photo.resized(to: .thumbnail))
  }
}

/// A gray field with a slow light across it.
private struct LoadingPlaceholder: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    Rectangle().fill(Palette.separator)
      .overlay {
        if !reduceMotion {
          LinearGradient(
            colors: [.clear, .white.opacity(0.12), .clear], startPoint: .leading,
            endPoint: .trailing
          )
          .phaseAnimator([-1.0, 1.0]) { light, side in
            light.visualEffect { light, field in light.offset(x: side * field.size.width) }
          } animation: { side in
            side > 0 ? .easeInOut(duration: 1.1).delay(0.2) : nil
          }
        }
      }
      .clipped()
  }
}
