import SwiftUI

private final class HoverLight: ObservableObject {
  @Published var position: CGPoint?
  func move(_ phase: HoverPhase) {
    switch phase {
    case .active(let point):
      if let last = position, hypot(last.x - point.x, last.y - point.y) < 3 { return }
      position = point
    case .ended: position = nil
    }
  }
}

struct MagneticTab: ViewModifier {
  @StateObject private var light = HoverLight()
  @Environment(\.accessibilityReduceMotion) private var reduce
  let speed: Double
  func body(content: Content) -> some View {
    let point = light.position
    let x = min(2, max(-2, ((point?.x ?? 12) - 12) * 0.14))
    let y = min(1.5, max(-1.5, ((point?.y ?? 12) - 12) * 0.12))
    content
      .background(Capsule().fill(.white.opacity(point == nil ? 0 : 0.10)))
      .scaleEffect(reduce || point == nil ? 1 : 1.055)
      .offset(x: reduce ? 0 : x, y: reduce ? 0 : y)
      .animation(reduce ? nil : .spring(response: 0.22 / speed, dampingFraction: 0.82), value: point)
      .contentShape(Rectangle())
      .onContinuousHover(perform: light.move)
  }
}
