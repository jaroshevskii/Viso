import SwiftUI
import Testing

@testable import DesignSystem

/// The 4.5:1 limit is the WCAG 2.2 minimum for body text (success criterion 1.4.3).
@Suite struct PaletteTests {
  @Test(arguments: [ColorScheme.light, .dark])
  func textIsReadableOnEverySurface(scheme: ColorScheme) {
    let texts =
      [Palette.text, Palette.secondaryText, Palette.selection] + Palette.accounts
    for text in texts {
      #expect(contrast(text, Palette.pane, scheme) >= 4.5, "\(text) on a pane")
    }
    for text in [Palette.text, Palette.secondaryText] {
      #expect(contrast(text, Palette.surround, scheme) >= 4.5, "\(text) around a photo")
    }
    #expect(contrast(Palette.onSelection, Palette.selection, scheme) >= 4.5)
  }

  @Test func contrastOfBlackOnWhiteIs21() {
    let black = AdaptiveColor(light: 0x000000, dark: 0x000000)
    let white = AdaptiveColor(light: 0xFFFFFF, dark: 0xFFFFFF)
    #expect(abs(contrast(black, white, .light) - 21) < 0.01)
  }

  private func contrast(
    _ first: AdaptiveColor, _ second: AdaptiveColor, _ scheme: ColorScheme
  ) -> Double {
    let levels = [luminance(first, scheme), luminance(second, scheme)].sorted()
    return (levels[1] + 0.05) / (levels[0] + 0.05)
  }

  private func luminance(_ color: AdaptiveColor, _ scheme: ColorScheme) -> Double {
    let resolved = color.color(for: scheme).resolve(in: EnvironmentValues())
    return 0.2126 * Double(resolved.linearRed) + 0.7152 * Double(resolved.linearGreen)
      + 0.0722 * Double(resolved.linearBlue)
  }
}
