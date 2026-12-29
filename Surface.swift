import AVFoundation
import SwiftUI

struct Silhouette: Shape {
  let floating: Bool
  var radius: CGFloat
  var animatableData: CGFloat {
    get { radius }
    set { radius = newValue }
  }
  func path(in rect: CGRect) -> Path {
    if floating { return RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: rect) }
    let w = rect.width
    let h = rect.height
    let r = min(radius, h - 7)
    var p = Path()
    p.move(to: .zero)
    p.addQuadCurve(to: CGPoint(x: 7, y: 7), control: CGPoint(x: 7, y: 0))
    p.addLine(to: CGPoint(x: 7, y: h - r))
    p.addCurve(
      to: CGPoint(x: 7 + r, y: h), control1: CGPoint(x: 7, y: h - r * 0.32),
      control2: CGPoint(x: 7 + r * 0.32, y: h))
    p.addLine(to: CGPoint(x: w - 7 - r, y: h))
    p.addCurve(
      to: CGPoint(x: w - 7, y: h - r), control1: CGPoint(x: w - 7 - r * 0.32, y: h),
      control2: CGPoint(x: w - 7, y: h - r * 0.32))
    p.addLine(to: CGPoint(x: w - 7, y: 7))
    p.addQuadCurve(to: CGPoint(x: w, y: 0), control: CGPoint(x: w - 7, y: 0))
    p.closeSubpath()
    return p
  }
}
struct Press: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.contentShape(Rectangle()).opacity(configuration.isPressed ? 0.65 : 1)
      .scaleEffect(configuration.isPressed ? 0.91 : 1)
      .animation(.spring(response: 0.22, dampingFraction: 0.86), value: configuration.isPressed)
  }
}
struct Meter: View {
  let player: AVAudioPlayer
  var color: Color = .orange
  var body: some View {
    TimelineView(
      .animation(
        minimumInterval: 0.07,
        paused: !player.isPlaying || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    ) { ctx in
      Canvas { context, size in
        player.updateMeters()
        let power = player.isPlaying ? pow(10, Double(player.averagePower(forChannel: 0)) / 32) : 0
        for i in 0..<5 {
          let wave = abs(sin(ctx.date.timeIntervalSinceReferenceDate * 9 + Double(i) * 1.2))
          let h = min(size.height, 3 + power * size.height * (wave + 0.3))
          let bar = CGRect(
            x: Double(i) * size.width / 5, y: (size.height - h) / 2, width: size.width / 8,
            height: h)
          context.fill(Path(roundedRect: bar, cornerRadius: 2), with: .color(color))
        }
      }
    }
  }
}
