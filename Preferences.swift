import SwiftUI

enum PreferencePane: String, CaseIterable {
  case appearance = "Appearance", behavior = "Behaviour", alerts = "Login & Alerts"
  case media = "Playback", privacy = "Privacy", help = "Shortcuts"
  var icon: String {
    switch self {
    case .appearance: return "paintpalette"
    case .behavior: return "hand.draw"
    case .alerts: return "bell"
    case .media: return "music.note"
    case .privacy: return "lock.shield"
    case .help: return "keyboard"
    }
  }
}

extension Controller {
  func preferences() {
    dismiss()
    if let settingsWindow {
      NSApp.activate()
      settingsWindow.makeKeyAndOrderFront(nil)
      return
    }
    let win = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 800, height: 610),
      styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
    win.title = "GopsMacIsland Settings"
    win.isReleasedWhenClosed = false
    win.minSize = NSSize(width: 740, height: 530)
    win.contentView = NSHostingView(rootView: Preferences(m: m))
    win.setFrameAutosaveName("GopsMacIslandSettings")
    if win.frame.origin == .zero { win.center() }
    settingsWindow = win
    if !testing { NSApp.activate() }
    win.makeKeyAndOrderFront(nil)
  }
}

struct Preferences: View {
  @ObservedObject var m: Model
  var body: some View {
    HStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 5) {
        ForEach(PreferencePane.allCases, id: \.self) { pane in
          Button { m.preferencePane = pane } label: {
            HStack(spacing: 9) {
              Image(systemName: pane.icon).frame(width: 20)
              Text(pane.rawValue)
              Spacer()
            }.padding(.horizontal, 10).frame(height: 32)
             .background(m.preferencePane == pane ? Color.accentColor.opacity(0.24) : Color.clear,
                         in: RoundedRectangle(cornerRadius: 8))
             .contentShape(Rectangle())
          }.buttonStyle(.plain)
        }
        Spacer()
        Button("Quit GopsMacIsland") { NSApp.terminate(nil) }.buttonStyle(.link).padding(10)
      }.padding(12).frame(width: 190).background(.regularMaterial)
      Divider()
      VStack(alignment: .leading, spacing: 14) {
        Text(m.preferencePane.rawValue).font(.title2.bold())
        if m.preferencePane == .appearance || m.preferencePane == .behavior {
          IslandSample(m: m)
        }
        ScrollView {
          VStack(alignment: .leading, spacing: 16) {
            details
          }.padding(5).frame(maxWidth: .infinity, alignment: .leading)
        }
      }.padding(24)
    }.toggleStyle(.switch).frame(minWidth: 720, minHeight: 490)
      .background(Color(nsColor: .windowBackgroundColor))
  }

  @ViewBuilder var details: some View {
    switch m.preferencePane {
    case .appearance:
      Picker("Shape", selection: $m.style) {
        Text("Notch").tag(0)
        Text("Liquid Glass").tag(1)
        Text("Floating").tag(2)
      }.pickerStyle(.segmented)
      Text("Choose Notch with Midnight Black for solid black. Liquid Glass opens in glass. Floating stays glass.")
        .font(.caption).foregroundStyle(.secondary)
      HStack(spacing: 6) {
        ForEach(Theme.allCases, id: \.self) { theme in
          let swatch = Appearance(theme: theme, rgb: m.appearance.rgb)
          Button {
            m.appearance.theme = theme
          } label: {
            VStack(spacing: 5) {
              RoundedRectangle(cornerRadius: 7)
                .fill(LinearGradient(colors: [theme == .midnight ? .black : swatch.tint, .black],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(height: 32)
                .overlay {
                  if m.appearance.theme == theme {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.white)
                  }
                }
              Text(theme.rawValue).font(.caption).lineLimit(1).minimumScaleFactor(0.8)
            }.frame(maxWidth: .infinity).padding(4)
              .background(.primary.opacity(m.appearance.theme == theme ? 0.1 : 0), in: RoundedRectangle(cornerRadius: 9))
          }.buttonStyle(.plain)
        }
      }
      HStack {
        Toggle("Living Light", isOn: $m.appearance.light)
        Spacer()
        ColorPicker("Custom accent", selection: Binding(get: { m.appearance.tint },
          set: { m.appearance.setColor($0) }), supportsOpacity: false)
      }
      Divider()
      IslandOptionsView(m: m)
    case .behavior:
      Toggle("Hide in full screen and presentations", isOn: $m.appearance.autoHide)
      Text("Applies to full-screen windows on the main display and detected presentations. Press ⌃⌥Space to open temporarily.").foregroundStyle(.secondary)
      Toggle("Interactive compact controls", isOn: $m.appearance.compactControls)
      Text("Hover over a running timer or activity to use the side buttons. Click the centre to expand. Pull down on the island or swipe down over its header for quick controls.").foregroundStyle(.secondary)
      Toggle("Keep Mac awake during focus", isOn: $m.keepAwake)
    case .alerts:
      StartupSettings(m: m)
      Divider()
      Toggle("Accept alert and activity links from other apps", isOn: $m.allowActivities)
      Text("Any app or website that can open activity links can display text here.").foregroundStyle(.secondary)
    case .media:
      Toggle("Read system track info when available", isOn: $m.observeMusic)
      Toggle("System media keys for local audio · hide track names", isOn: $m.lockControls)
      Toggle("Show generic media and timers on lock screen", isOn: $m.lockCard)
      if m.lockCard {
        Toggle("Allow anyone to control playback while locked", isOn: $m.interactiveLock)
      }
    case .privacy:
      Toggle("Manual privacy", isOn: Binding(get: { m.manual }, set: { m.manual = $0; m.privacyChanged() }))
      Toggle("Hide content when a camera is active", isOn: $m.cameraPrivacy)
      Text("Privacy masks sensitive tabs, hides floating utilities and pauses screenshot and clipboard collection. Automatic detection can miss some screen sharing.").foregroundStyle(.secondary)
    case .help:
      ForEach(["⌃⌥Space   Toggle island", "⌃⌥N   Quick note", "⌃⌥V   Clipboard", "⌃⌥Z   Undo",
               "⌃⌥P   Privacy", "⌘,   Settings while the island has focus", "Esc   Close"], id: \.self) {
        Text($0)
      }
    }
  }
}

struct IslandSample: View {
  @ObservedObject var m: Model
  var body: some View {
    let floating = m.style == 2
    let shape = Silhouette(floating: floating, radius: m.options.radius * 0.72)
    ZStack(alignment: .top) {
      LinearGradient(colors: [Color(red: 0.14, green: 0.22, blue: 0.45), .indigo, .teal],
                     startPoint: .topLeading, endPoint: .bottomTrailing)
      HStack(spacing: 12) {
        Image(systemName: "timer").font(.title2)
        Text("Focus").bold()
        Spacer()
        Text("25:00").monospacedDigit()
        Image(systemName: "play.fill")
      }.foregroundStyle(m.appearance.tint).padding(.horizontal, 26)
        .frame(width: m.options.width * 0.68, height: 64 + m.options.padding * 0.4)
        .background(IslandFinish(look: m.appearance, glass: m.style != 0, shape: shape))
        .overlay {
          if m.appearance.light {
            LivingLight(speed: m.options.speed)
          }
        }.clipShape(shape).padding(.top, floating ? 14 : 0)
    }.frame(height: 116).clipShape(RoundedRectangle(cornerRadius: 14))
  }
}
