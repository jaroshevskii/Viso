import SwiftUI

/// Shown in place of content that couldn't be read, so nobody takes a failure for an empty album.
package struct ReadErrorView: View {
  private let error: any Error

  package init(_ error: any Error) { self.error = error }

  package var body: some View {
    ContentUnavailableView(
      "This can't be read", systemImage: "exclamationmark.triangle",
      description: Text(error.localizedDescription).foregroundStyle(Palette.secondaryText)
    )
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}
