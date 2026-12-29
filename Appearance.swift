import SwiftUI

enum Theme: String, Codable, CaseIterable {
  case midnight = "Midnight Black"
  case frosted = "Frosted Glass"
  case ocean = "Ocean Blue"
  case emerald = "Emerald"
  case custom = "Custom"
}

struct Appearance: Codable, Equatable {
  var theme = Theme.midnight
  var rgb = 0xB593FF
  var light = true
  var autoHide = true
  var compactControls = true

  static func load() -> Self {
    guard let data = UserDefaults.standard.data(forKey: "appearanceV17"),
          let result = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
    return result
  }
  var tint: Color {
    switch theme {
    case .midnight: return Color(red: 0.36, green: 0.86, blue: 0.62)
    case .frosted: return Color(red: 0.77, green: 0.87, blue: 1)
    case .ocean: return Color(red: 0.29, green: 0.73, blue: 1)
    case .emerald: return Color(red: 0.17, green: 0.92, blue: 0.62)
    case .custom: return Color(red: Double((rgb >> 16) & 255) / 255,
                              green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
    }
  }
  mutating func setColor(_ color: Color) {
    guard let c = NSColor(color).usingColorSpace(.sRGB) else { return }
    func byte(_ component: CGFloat) -> Int { Int((min(1, max(0, component)) * 255).rounded()) }
    rgb = byte(c.redComponent) << 16 | byte(c.greenComponent) << 8 | byte(c.blueComponent)
    theme = .custom
  }
}

struct IslandFinish: View {
  let look: Appearance
  let glass: Bool
  let shape: Silhouette
  @Environment(\.accessibilityReduceTransparency) var opaque

  var body: some View {
    ZStack {
      if glass && !opaque && !CommandLine.arguments.contains("--preview") {
        if #available(macOS 26.0, *) {
          Color.clear.glassEffect(.regular, in: shape)
        } else {
          shape.fill(.regularMaterial)
        }
        shape.fill(.black.opacity(look.theme == .frosted ? 0.18 : 0.38))
      } else {
        shape.fill(Color.black)
      }
      if look.theme == .frosted && !opaque {
        shape.fill(.white.opacity(0.07))
      } else if look.theme != .midnight && look.theme != .frosted {
        shape.fill(LinearGradient(colors: [look.tint.opacity(0.18), look.tint.opacity(0.045)],
          startPoint: .topLeading, endPoint: .bottomTrailing))
      }
    }
  }
}

// A small light under the active controls leaves the silhouette and camera area neutral.
struct LivingLight: View {
  let speed: Double
  @Environment(\.accessibilityReduceMotion) var reduce
  @StateObject private var phase = Phase()
  private final class Phase: ObservableObject { @Published var bright = false }
  var body: some View {
    Capsule().fill(LinearGradient(colors: [.clear, .white, .clear],
      startPoint: .leading, endPoint: .trailing))
      .frame(width: 52, height: 2)
      .opacity(reduce ? 0.3 : phase.bright ? 0.48 : 0.16)
      .animation(reduce ? nil : .easeInOut(duration: 2.1 / speed).repeatForever(autoreverses: true), value: phase.bright)
      .onAppear { phase.bright = true }
      .padding(.bottom, 5).frame(maxHeight: .infinity, alignment: .bottom)
      .allowsHitTesting(false).accessibilityHidden(true)
  }
}

extension Model {
  var illuminated: Bool {
    appearance.light && !hidden && (!options.minimal || expanded) &&
      (expanded || !peekText.isEmpty || wing > 0)
  }
  func toggleFocus() {
    if let deadline = end {
      remaining = max(0, min(total - 0.01, deadline.timeIntervalSinceNow))
      end = nil
    } else {
      if remaining <= 0 { total = Double(minutes * 60); remaining = total }
      end = Date().addingTimeInterval(remaining)
    }
    feedback()
  }
  func extendFocus() {
    total += 300
    remaining += 300
    end = end?.addingTimeInterval(300)
    feedback()
  }
  func toggleDrawer() {
    guard !choosing else { return }
    if !expanded { present(preferred, true) }
    pinned = true
    drawer.toggle()
    controller.layout()
    feedback()
  }
}

struct ActionDrawer: View {
  @ObservedObject var m: Model
  var body: some View {
    HStack(spacing: 16) {
      Button { m.toggleFocus() } label: {
        Label(m.end == nil ? "Focus" : "Pause", systemImage: m.end == nil ? "timer" : "pause.fill")
      }
      Button { controller.shortcut(3) } label: {
        Label("Privacy", systemImage: m.hidden ? "eye.slash.fill" : "eye")
      }
      Button { m.selectTab(.devices) } label: { Label("Output", systemImage: "airplayaudio") }
      Button { controller.detach(.note) } label: { Label("Note", systemImage: "square.and.pencil") }
      Spacer()
      Button { m.toggleDrawer() } label: { Image(systemName: "chevron.up") }.help("Close controls")
    }.font(.system(size: 12, weight: .medium)).padding(.horizontal, 16).frame(height: 36)
      .background(m.accent.opacity(0.14), in: Capsule())
  }
}
