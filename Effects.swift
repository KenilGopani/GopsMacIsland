import SwiftUI

extension Model {
  func celebrate() {
    guard !hidden, options.particles, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
    burst = Date()
  }
}

struct Sparks: View {
  let start: Date
  let color: Color
  let speed: Double
  var body: some View {
    TimelineView(.animation(minimumInterval: 1.0 / 45)) { clock in
      Canvas { ctx, size in
        let t = max(0, clock.date.timeIntervalSince(start) * speed)
        guard t < 1 else { return }
        for i in 0..<26 {
          let side = i.isMultiple(of: 2)
          let x = size.width * (side ? 0.13 : 0.87) + sin(Double(i) * 13) * t * 86
          let y = size.height * 0.88 - (48 + Double(i % 6) * 19) * t + 68 * t * t
          let r = (2 + Double(i % 3)) * (1 - t * 0.6)
          ctx.opacity = 0.85 * (1 - t)
          ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)),
            with: .color(i % 4 == 0 ? .white : color))
        }
      }
    }.allowsHitTesting(false).accessibilityHidden(true)
  }
}

struct ConnectionPeek: View {
  let device: Headset
  let speed: Double
  @Environment(\.accessibilityReduceMotion) var reduce
  @StateObject private var phase = Phase()
  private final class Phase: ObservableObject { @Published var shown = false }
  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: device.name.lowercased().contains("airpods") ? "airpodspro" : "headphones")
        .font(.system(size: 30)).scaleEffect(phase.shown || reduce ? 1 : 0.5)
      VStack(alignment: .leading, spacing: 2) {
        Text(device.name).bold().lineLimit(1)
        Text("Connected").font(.caption).foregroundStyle(.secondary)
      }
      Spacer(minLength: 0)
      ForEach(device.levels.indices, id: \.self) { i in
        let value = device.levels[i]
        VStack(spacing: 1) {
          ZStack {
            Circle().stroke(.white.opacity(0.16), lineWidth: 2)
            Circle().trim(from: 0, to: phase.shown || reduce ? Double(value ?? 0) / 100 : 0)
              .stroke((value ?? 100) <= 20 ? Color.red : .mint, style: StrokeStyle(lineWidth: 2, lineCap: .round))
              .rotationEffect(.degrees(-90))
            Text(value.map { "\($0)%" } ?? "–").font(.system(size: 9).monospacedDigit())
          }.frame(width: 31, height: 31)
          Text(device.levels.count == 1 ? "Battery" : ["Left", "Right", "Case"][i]).font(.system(size: 9))
        }
      }
    }.onAppear {
      withAnimation(reduce ? nil : .spring(response: 0.5 / speed, dampingFraction: 0.78)) {
        phase.shown = true
      }
    }
  }
}
