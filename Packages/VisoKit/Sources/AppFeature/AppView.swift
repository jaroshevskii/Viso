import ComposableArchitecture
import DesignSystem
import SwiftUI

public struct AppView: View {
  private let store: StoreOf<AppFeature>

  public init(store: StoreOf<AppFeature>) {
    self.store = store
  }

  public var body: some View {
    NavigationStack {
      ContentUnavailableView(
        "No albums yet",
        systemImage: "photo.stack",
        description: Text("Album pages you import will appear here.")
          .foregroundStyle(Palette.secondaryText)
      )
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(Palette.surround)
      .navigationTitle("Albums")
    }
  }
}

#Preview {
  AppView(store: Store(initialState: AppFeature.State()) { AppFeature() })
}
