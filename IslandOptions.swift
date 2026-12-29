import SwiftUI

struct IslandOptions: Codable, Equatable {
  var width = 528.0
  var padding = 0.0
  var radius = 32.0
  var speed = 1.0
  var minimal = false
  var haptics = true
  var adaptive = true
  var particles = true

  static func load() -> Self {
    guard let data = UserDefaults.standard.data(forKey: "islandOptions"),
      let value = try? JSONDecoder().decode(Self.self, from: data),
      (510...650).contains(value.width), (0...80).contains(value.padding),
      (8...44).contains(value.radius), (0.5...2).contains(value.speed) else { return Self() }
    return value
  }
}

extension Model {
  static let tabs: [Page] = [.music, .today, .focus, .shelf, .desktops, .undo, .clips]
  func feedback() {
    guard options.haptics, !CommandLine.arguments.contains("--self-test") else { return }
    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
  }
  func selectTab(_ destination: Page) {
    guard page != destination else { return }
    feedback()
    page = destination
  }
  func stepTab(_ delta: Int) {
    let tabs = Self.tabs
    let index = tabs.firstIndex(of: page) ?? (delta > 0 ? -1 : 0)
    selectTab(tabs[(index + delta + tabs.count) % tabs.count])
  }
  var accent: Color {
    let green = appearance.tint
    if appearance.theme == .custom { return green }
    guard options.adaptive && !hidden else { return green }
    if !expanded {
      if !peekText.isEmpty {
        switch peekIcon {
        case "battery.100": return green
        case "airpodspro": return .cyan
        case "sun.max.fill": return .yellow
        case "music.note": return .pink
        default: return .orange
        }
      }
      if end != nil || remaining != total { return green }
      if nextMeeting != nil || activity != nil || alarm != nil { return .orange }
      if player != nil || remote != nil || !external.isEmpty { return .pink }
      return wing > 0 ? .cyan : green
    }
    switch page {
    case .music: return .pink
    case .today: return .orange
    case .devices, .shelf: return .cyan
    case .clips, .note: return .purple
    case .undo: return .yellow
    case .desktops: return .blue
    default: return green
    }
  }
}

struct IslandOptionsView: View {
  @ObservedObject var m: Model
  func slider(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, _ step: Double) -> some View {
    HStack {
      Text(title).frame(width: 108, alignment: .leading)
      Slider(value: value, in: range, step: step).accessibilityLabel(title)
      Text(step < 1 ? String(format: "%.1f×", value.wrappedValue) : "\(Int(value.wrappedValue)) pt")
        .monospacedDigit().frame(width: 56, alignment: .trailing)
    }
  }
  var body: some View {
    VStack(spacing: 8) {
      HStack {
        Text("Island appearance").bold()
        Spacer()
        Button("Restore defaults") { m.options = IslandOptions(); m.appearance = Appearance() }.buttonStyle(.link)
      }
      slider("Width", $m.options.width, 510...650, 2)
      slider("Extra height", $m.options.padding, 0...80, 2)
      slider("Corner radius", $m.options.radius, 8...44, 1)
      slider("Animation", $m.options.speed, 0.5...2, 0.1)
      Grid(alignment: .leading, horizontalSpacing: 26, verticalSpacing: 8) {
        GridRow {
          Toggle("Minimal mode", isOn: $m.options.minimal)
          Toggle("Haptic feedback", isOn: $m.options.haptics)
        }
        GridRow {
          Toggle("Adaptive colours", isOn: $m.options.adaptive)
          Toggle("Particle effects", isOn: $m.options.particles)
        }
      }.toggleStyle(.switch)
      Text("Minimal mode keeps timers, alarms and privacy visible. Open the island to see other activity.")
        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }.padding(.vertical, 6)
  }
}
