import AlbumImporter
import DesignSystem
import PhotoViews
import SwiftUI

/// The pages of a new album while Viso looks for photos on them.
struct ScanCard: View {
  /// `nil` while the pictures are still coming from the photo library.
  let progress: ImportProgress?

  var body: some View {
    let pages = progress?.pages ?? []
    VStack(alignment: .leading, spacing: 8) {
      Color.clear
        .aspectRatio(1.4, contentMode: .fit)
        .overlay {
          ZStack {
            if pages.isEmpty {
              RoundedRectangle(cornerRadius: 6).fill(Palette.separator)
            }
            // The finished pages stay behind the one that is being scanned.
            ForEach(Array(pages.enumerated().suffix(3)), id: \.offset) { position, page in
              let depth = Double(pages.count - 1 - position)
              ScannedPageView(page: page)
                .scaleEffect(1 - depth * 0.06, anchor: .top)
                .offset(y: depth * -12)
                .opacity(1 - depth * 0.35)
                .transition(.asymmetric(insertion: .push(from: .trailing), removal: .opacity))
            }
          }
          .padding(.top, 24)
        }
      Text(title).font(.headline).foregroundStyle(Palette.text)
      Text(detail).font(.subheadline).foregroundStyle(Palette.text.opacity(0.75))
        .contentTransition(.numericText())
    }
    .animation(.snappy(duration: 0.35), value: progress)
    .accessibilityElement()
    .accessibilityLabel(title)
    .accessibilityValue(detail)
    .accessibilityAddTraits(.updatesFrequently)
  }

  private var title: String {
    guard let progress else { return "Getting the pages from Photos" }
    guard !progress.pages.isEmpty else { return "Reading the first page" }
    return "Page \(progress.pages.count) of \(progress.pageCount)"
  }

  private var detail: String {
    guard let progress, let page = progress.pages.last else { return "One moment" }
    let photos = "\(progress.photoCount) \(progress.photoCount == 1 ? "photo" : "photos")"
    if page.outlines != nil { return "\(photos) found" }
    return progress.photoCount == 0 ? "Looking for photos" : "\(photos) so far"
  }
}

private struct ScannedPageView: View {
  let page: ImportProgress.ScannedPage

  var body: some View {
    PhotoView(Photo(imageName: page.imageName, size: .screen))
      .overlay {
        GeometryReader { place in
          let geometry = PageGeometry(pageAspectRatio: page.aspectRatio, in: place.size)
          ZStack(alignment: .topLeading) {
            if let outlines = page.outlines {
              ForEach(Array(outlines.enumerated()), id: \.offset) { order, outline in
                let bounds = geometry.bounds(of: outline)
                DrawnOutline(
                  outline, in: geometry, color: Palette.selection, lineWidth: 2, order: order
                )
                .offset(x: bounds.minX, y: bounds.minY)
              }
            } else {
              ScanLight(height: place.size.height)
            }
          }
        }
      }
      .aspectRatio(page.aspectRatio, contentMode: .fit)
      .clipShape(.rect(cornerRadius: 6))
      .shadow(color: .black.opacity(0.3), radius: 6, y: 3)
  }
}

/// A line of light going up and down the page, like in a flatbed scanner.
private struct ScanLight: View {
  let height: Double
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    if !reduceMotion {
      LinearGradient(
        colors: [.clear, Palette.selection.color(for: .dark).opacity(0.45), .clear],
        startPoint: .top, endPoint: .bottom
      )
      .overlay { Rectangle().fill(Palette.selection).frame(height: 1.5) }
      .frame(height: 70)
      .phaseAnimator([0.0, 1.0]) { light, side in
        light.offset(y: side * height - 35)
      } animation: { _ in
        .easeInOut(duration: 1.1)
      }
    }
  }
}

#Preview {
  ScanCard(progress: ImportProgress(pageCount: 2)).padding(40)
}
