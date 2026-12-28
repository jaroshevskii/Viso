import SwiftUI

extension View {
  /// Animates a movement, unless the person asked the system for less motion.
  package func motion(_ animation: Animation, value: some Equatable) -> some View {
    modifier(CalmAnimation(animation: animation, value: value))
  }
}

private struct CalmAnimation<Value: Equatable>: ViewModifier {
  let animation: Animation
  let value: Value
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func body(content: Content) -> some View {
    content.animation(reduceMotion ? nil : animation, value: value)
  }
}
