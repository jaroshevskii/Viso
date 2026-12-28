import SwiftUI

/// The app's colors. Everything around a photo is a neutral gray, so it doesn't change how the
/// photo's own tones look.
package enum Palette {
  /// Behind album pages and photos.
  package static let surround = AdaptiveColor(light: 0xDDDDDD, dark: 0x151515)
  /// Panes and bars.
  package static let pane = AdaptiveColor(light: 0xF7F7F7, dark: 0x202020)
  /// Photos on the timeline.
  package static let clip = AdaptiveColor(light: 0xE4E4E4, dark: 0x3C3C3C)
  /// Lines between panes and years.
  package static let separator = AdaptiveColor(light: 0xC6C6C6, dark: 0x3A3A3A)
  package static let text = AdaptiveColor(light: 0x141414, dark: 0xF2F2F2)
  package static let secondaryText = AdaptiveColor(light: 0x565656, dark: 0xA8A8A8)
  /// The selected photo and the main action.
  package static let selection = AdaptiveColor(light: 0xBA3A14, dark: 0xFF6B45)
  /// Text and symbols on top of `selection`.
  package static let onSelection = AdaptiveColor(light: 0xFFFFFF, dark: 0x151515)

  /// Tells apart the people who described the same photo. Never the only sign: a name or a label
  /// always goes with it.
  package static let accounts = [
    AdaptiveColor(light: 0x1C629F, dark: 0x78B8F2),
    AdaptiveColor(light: 0x7E5800, dark: 0xEDC261),
    AdaptiveColor(light: 0x7A3F8C, dark: 0xD3A0E2),
    AdaptiveColor(light: 0x1B6B4A, dark: 0x7CCBA6),
  ]

  /// The color of the account at a place in the list. A fifth person gets the first color again.
  package static func account(_ index: Int) -> AdaptiveColor { accounts[index % accounts.count] }
}

/// A color with one value for light and one for dark appearance.
package struct AdaptiveColor: ShapeStyle, Hashable {
  let light: UInt32
  let dark: UInt32

  package func resolve(in environment: EnvironmentValues) -> Color.Resolved {
    color(for: environment.colorScheme).resolve(in: environment)
  }

  /// The colors for a style sheet.
  package var lightHex: String { String(format: "#%06X", light) }
  package var darkHex: String { String(format: "#%06X", dark) }

  /// The plain color, for the few APIs that don't take a shape style.
  package func color(for scheme: ColorScheme) -> Color {
    let rgb = scheme == .dark ? dark : light
    func channel(_ shift: UInt32) -> Double { Double(rgb >> shift & 0xFF) / 255 }
    return Color(.sRGB, red: channel(16), green: channel(8), blue: channel(0))
  }
}
