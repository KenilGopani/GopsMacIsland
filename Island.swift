import AVFoundation
import EventKit
import SwiftUI

struct Island: View {
  @ObservedObject var m: Model
  let top: CGFloat
  var mint: Color { m.accent }
  @Environment(\.accessibilityReduceMotion) var reduce
  @Namespace private var tabs
  var shape: Silhouette {
    let compactRadius = m.style == 2 ? controller.floatingHeight / 2 : 12
    return Silhouette(floating: m.style == 2,
      radius: m.expanded ? m.options.radius : m.peekText.isEmpty ? compactRadius : 24)
  }
  var body: some View {
    ZStack(alignment: .top) {
      if m.expanded {
        VStack(spacing: 0) {
          if controller.screen.safeAreaInsets.top > 0 && m.style != 2 {
            Color.clear.frame(height: top)
          }
          header.frame(height: 36)
          if let notice = m.notice, !m.hidden {
            Label(notice.text, systemImage: notice.icon).font(.callout.weight(.medium)).lineLimit(1)
              .padding(.horizontal, 14).frame(height: 26).background(mint.opacity(0.15), in: Capsule())
              .frame(maxWidth: m.options.width - 70).frame(height: 32)
              .transition(reduce ? .opacity : .move(edge: .top).combined(with: .opacity))
          }
          Group {
            if m.ringing && m.hidden {
              Button("Stop alarm") { m.ringing = false }
            } else if m.hidden && ![Page.focus, .settings, .help].contains(m.page) {
              Button(m.guarded ? "Presentation privacy is on" : "Privacy is on   ·   Reveal   ⌃⌥P")
              { controller.shortcut(3) }.disabled(m.guarded)
            } else if m.target {
              Label("Release to add to Shelf", systemImage: "tray.and.arrow.down.fill")
                .foregroundStyle(mint)
            } else {
              content.id(m.page).transition(reduce ? .opacity : .materialize)
            }
          }.frame(width: m.options.width - 72, height: controller.cardHeight).padding(.top, 6 + m.options.padding / 2)
          if m.drawer {
            ActionDrawer(m: m).frame(width: m.options.width - 72, height: 46)
              .transition(reduce ? .opacity : .move(edge: .bottom).combined(with: .opacity))
          }
        }.frame(width: m.options.width - 4).transition(.opacity)
      } else if !m.peekText.isEmpty && !m.hidden {
        HStack {
          if let device = m.podPeek, m.peekIcon == "airpodspro" {
            ConnectionPeek(device: device, speed: m.options.speed)
          } else {
          Image(systemName: m.peekIcon).foregroundStyle(mint).font(.title2)
          if let value = m.hudLevel {
            ProgressView(value: Double(min(max(value, 0), 100)), total: 100).tint(.white)
            Text("\(value)%").monospacedDigit()
          } else {
            Text(m.peekText).lineLimit(1).bold()
          }
          Spacer()
          }
        }.padding(.horizontal, 26).frame(height: 60).padding(.top, m.style == 2 ? 0 : top)
      } else {
        compact
      }
    }.frame(width: m.surfaceSize.width, height: m.surfaceSize.height, alignment: .top)
      .background {
        IslandFinish(look: m.appearance, glass: m.style == 2 || (m.style == 1 && m.expanded), shape: shape)
      }
      .overlay {
        if m.illuminated {
          LivingLight(speed: m.options.speed)
        }
        if let start = m.burst, !reduce, !m.hidden, m.options.particles {
          Sparks(start: start, color: mint, speed: m.options.speed)
        }
      }
      .clipShape(shape)
      .contentShape(shape)
      .foregroundStyle(.white).preferredColorScheme(.dark).tint(mint).buttonStyle(Press())
      .animation(
        reduce ? .easeOut(duration: 0.16) : .spring(response: 0.32 / m.options.speed, dampingFraction: 0.86),
        value: m.page
      )
      .animation(reduce ? .easeOut(duration: 0.16) : .spring(response: 0.3 / m.options.speed, dampingFraction: 0.9), value: m.expanded)
      .animation(m.hidden || reduce ? nil : .easeInOut(duration: 0.18), value: m.notice)
      .animation(reduce ? nil : .spring(response: 0.32 / m.options.speed, dampingFraction: 0.9), value: m.activity?.until)
      .onChange(of: m.target) {
        if m.target && !m.hidden && !m.expanded { m.present(.shelf, false) }
      }
      .onChange(of: m.page) { controller.layout() }
      .onChange(of: m.player != nil) { controller.layout() }
      .animation(reduce ? nil : .spring(response: 0.28 / m.options.speed, dampingFraction: 0.88), value: m.drawer)
      .onTapGesture { if !m.expanded && !m.interactiveCompact { m.present(m.preferred, true) } }
      .simultaneousGesture(DragGesture(minimumDistance: 12).onEnded { gesture in
        let inset = controller.screen.safeAreaInsets.top > 0 && m.style != 2 ? top : 0
        if (!m.expanded || gesture.startLocation.y < inset + 40) && !m.drawer
          && gesture.translation.height > max(32, abs(gesture.translation.width) * 1.4) {
          m.toggleDrawer()
        }
      })
      .onHover { _ in controller.trackFloatingPointer() }
      .onDrop(of: [.fileURL], isTargeted: $m.target) { providers in
        guard !m.hidden else { return false }
        m.present(.shelf, true)
        for item in providers {
          item.loadItem(forTypeIdentifier: "public.file-url", options: nil) { value, _ in
            if let data = value as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
              DispatchQueue.main.async { m.add([url]) }
            }
          }
        }
        return true
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
  }
  var compact: some View {
    HStack(spacing: 0) {
      if m.hidden {
        Image(systemName: "lock.fill")
        Spacer()
        Image(systemName: "eye.slash")
      } else if m.end != nil || m.remaining != m.total {
        if m.interactiveCompact {
          Button { m.toggleFocus() } label: {
            Image(systemName: m.end == nil ? "play.fill" : "pause.fill").frame(width: 24, height: 22)
          }.help(m.end == nil ? "Resume focus" : "Pause focus")
          Button { m.extendFocus() } label: { Text("+5").bold().frame(width: 24, height: 22) }.help("Add five minutes")
        } else {
          Circle().trim(from: 0, to: m.remaining / m.total).stroke(mint, lineWidth: 2).frame(width: 13, height: 13)
        }
        Spacer()
        Button(clockText(m.remaining)) { m.present(.focus, true) }.monospacedDigit().bold()
      } else if m.options.minimal {
        if let alarm = m.alarm {
          Image(systemName: "alarm.fill")
          Spacer()
          Text(alarm, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute())
        }
      } else if let meeting = m.nextMeeting {
        Image(systemName: "calendar")
        Spacer()
        Text(meeting.startDate, style: .timer).monospacedDigit().fixedSize()
      } else if let item = m.activity {
        if m.interactiveCompact {
          Button { m.rotateActivity(backward: false) } label: {
            Image(systemName: "square.stack.fill").frame(width: 24, height: 22)
          }.disabled(m.activities.count < 2).help("Next activity")
          Button { if !m.activities.isEmpty { m.activities.removeFirst() } } label: {
            Image(systemName: "xmark.circle").frame(width: 24, height: 22)
          }.help("End activity")
        } else { Image(systemName: "bolt.circle.fill") }
        Spacer()
        Button { m.present(.today, true) } label: {
          Text(item.until, style: .timer).monospacedDigit().fixedSize()
        }
      } else if let alarm = m.alarm {
        Image(systemName: "alarm.fill")
        Spacer()
        Text(alarm, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute())
      } else if let player = m.player {
        cover.frame(width: 17, height: 17)
        Spacer()
        Waveform(playing: player.isPlaying, color: Color(nsColor: m.artworkTint)).frame(width: 18, height: 14)
      } else if m.remote != nil || !m.external.isEmpty {
        Image(systemName: "music.note")
        Spacer()
        Waveform(playing: m.remote?.playing ?? true, color: mint).frame(width: 18, height: 14)
      } else if !m.files.isEmpty {
        Image(systemName: "tray.fill")
        Spacer()
        Text(String(m.files.count)).bold()
      }
    }.background {
      if m.interactiveCompact {
        Color.clear.contentShape(Rectangle()).onTapGesture { m.present(m.preferred, true) }
      }
    }.font(.caption).foregroundStyle(mint).padding(.horizontal, m.style == 2 ? 10 : 17).frame(
      maxWidth: .infinity, maxHeight: .infinity)
  }
  var header: some View {
    HStack(spacing: 1) {
      ForEach(Model.tabs, id: \.self) { p in
        Button {
          m.selectTab(p)
        } label: {
          HStack(spacing: 4) {
            Image(systemName: p.icon)
            if p == m.page { Text(p.rawValue).fontWeight(.semibold).fixedSize() }
          }.padding(.horizontal, p == m.page ? 8 : 3).frame(minWidth: 23, minHeight: 24)
            .background {
              if p == m.page {
                Capsule().fill(.white.opacity(0.17)).matchedGeometryEffect(id: "active", in: tabs)
              }
            }
            .modifier(MagneticTab(speed: m.options.speed))
        }.help(p.rawValue)
      }
      Spacer(minLength: 1)
      Button { m.toggleDrawer() } label: {
        Image(systemName: m.drawer ? "chevron.up" : "chevron.down").frame(width: 20, height: 24)
      }.help("Quick controls")
      Button {
        m.page = .devices
      } label: {
        HStack(spacing: 4) {
          Text(m.battery)
          Image(systemName: m.battery.isEmpty ? "hifispeaker.fill" : "battery.75")
        }.padding(.horizontal, 7).frame(height: 23).background(.white.opacity(0.09), in: Capsule())
      }.help("Audio outputs and battery")
      Button {
        controller.detach(.note)
      } label: {
        Image(systemName: "square.and.pencil").frame(width: 22, height: 24)
      }.help("Floating note")
      Button {
        controller.shortcut(3)
      } label: {
        Image(systemName: m.hidden ? "eye.slash.fill" : "eye").frame(width: 20, height: 24)
      }.help("Privacy")
      Button {
        m.pinned.toggle()
      } label: {
        Image(systemName: m.pinned ? "pin.fill" : "pin").frame(width: 20, height: 24)
      }.help("Keep open")
      Button {
        m.page = .help
      } label: {
        Image(systemName: "questionmark").frame(width: 18, height: 24)
      }.help("Help")
      Button {
        controller.preferences()
      } label: {
        Image(systemName: "gearshape.fill").frame(width: 23, height: 24)
      }.help("Settings")
    }.font(.system(size: 12, weight: .medium)).lineLimit(1).padding(.horizontal, 13)
  }
  @ViewBuilder var content: some View {
    switch m.page {
    case .music: music
    case .focus: focus
    case .today:
      VStack {
        HStack {
          if m.ringing {
            Text("Alarm").bold().foregroundStyle(.orange)
            Button("Snooze 5 min") {
              m.ringing = false
              m.alarm = Date().addingTimeInterval(300)
            }
            Button("Stop") { m.ringing = false }
          } else if let alarm = m.alarm {
            Image(systemName: "alarm.fill")
            Text(alarm, style: .time)
            Spacer()
            Button("Cancel alarm") { m.alarm = nil }
          } else {
            DatePicker("Alarm", selection: $m.alarmTime, displayedComponents: .hourAndMinute)
              .fixedSize()
            Spacer()
            Button("Set alarm") {
              let parts = Calendar.current.dateComponents([.hour, .minute], from: m.alarmTime)
              m.alarm = Calendar.current.nextDate(
                after: Date(), matching: parts, matchingPolicy: .nextTime)
            }
          }
        }.padding(7).background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
        HStack {
          Text(Date.now, format: .dateTime.weekday(.wide).month().day()).bold()
          Spacer()
          Button(m.calendarOn ? "Disable calendar" : "Enable calendar") {
            if m.calendarOn {
              m.calendarOn = false
              m.calendarStatus = "Calendar is off"
              m.refresh()
            } else {
              m.enableCalendar()
            }
          }.foregroundStyle(mint)
        }
        if let alert = m.latestAlert {
          HStack {
            Label("Shortcut", systemImage: "bell.fill").foregroundStyle(mint)
            Text(verbatim: alert.title).bold().lineLimit(1)
            Text(verbatim: alert.detail).lineLimit(1)
            Spacer()
            Button("Dismiss") { m.latestAlert = nil }
          }.font(.caption)
        }
        if let item = m.activity {
          HStack {
            Image(systemName: "bolt.circle.fill").foregroundStyle(mint)
            VStack(alignment: .leading) {
              Text(item.title).bold().lineLimit(1)
              if let value = item.progress { ProgressView(value: value).tint(mint) }
              Text(item.detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Text(item.until, style: .timer).fixedSize()
            if m.activities.count > 1 {
              Button { m.rotateActivity(backward: true) } label: { Image(systemName: "chevron.left") }.help("Previous activity")
              Label("\(m.activities.count)", systemImage: "square.stack.fill").font(.caption)
              Button { m.rotateActivity(backward: false) } label: { Image(systemName: "chevron.right") }.help("Next activity")
            }
            Button("End") { if !m.activities.isEmpty { m.activities.removeFirst() } }
          }.id(item.until).transition(reduce ? .opacity : .materialize)
        }
        if m.events.isEmpty && m.activity == nil && m.latestAlert == nil {
          Text(m.calendarStatus).foregroundStyle(.secondary).padding()
        }
        ScrollView {
          ForEach(m.events, id: \.self) { e in
            HStack {
              Text(e.startDate, style: .time).foregroundStyle(mint)
              Text(e.title ?? "Event").lineLimit(1)
              Spacer()
              if let link = m.meeting(e) {
                Button("Join") { NSWorkspace.shared.open(link) }.help(link.host ?? "")
                  .foregroundStyle(mint)
              }
              Text(e.startDate, style: .relative).font(.caption)
            }
          }
        }
      }
    case .shelf:
      VStack {
        HStack {
          Button("＋ Add files") { m.choose(audio: false) }.foregroundStyle(mint)
          Spacer()
          if m.screenshotFolder != nil {
            Button("Stop screenshots") { m.stopWatching() }.foregroundStyle(mint)
          } else {
            Button(m.screenshotError.isEmpty ? "Watch screenshots…" : m.screenshotError) {
              m.chooseScreenshotFolder()
            }.help("Choose your screenshot save folder for this session")
          }
          Spacer()
          if !m.removedFiles.isEmpty {
            Button("Undo") { m.restoreShelf() }.foregroundStyle(mint)
          }
          Button("Clear") { m.removeFromShelf(m.files) }.disabled(m.files.isEmpty)
        }
        if m.files.isEmpty {
          Label("Drop files here", systemImage: "tray.and.arrow.down").padding(26).foregroundStyle(
            .secondary)
        } else {
          ScrollView(.horizontal) {
            HStack {
              ForEach(m.files, id: \.self) { url in
                VStack {
                  if m.screenshots.contains(url) {
                    ScreenshotTile(url: url)
                  } else {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 44, height: 44)
                  }
                  Text(url.lastPathComponent).font(.caption).lineLimit(1).truncationMode(.middle)
                }.frame(width: 94, height: 90)
                .background(.white.opacity(0.065), in: RoundedRectangle(cornerRadius: 16))
                .transition(reduce ? .opacity : .materialize)
                .onTapGesture {
                  NSWorkspace.shared.activateFileViewerSelecting([url])
                }
                .onDrag { NSItemProvider(object: url as NSURL) }
                .contextMenu {
                  Button("Quick Look") { controller.preview(url) }
                  Button("Open") { NSWorkspace.shared.open(url) }
                  Button("AirDrop…") {
                    NSSharingService(named: .sendViaAirDrop)?.perform(withItems: [url])
                  }
                  Button("Remove") { m.removeFromShelf([url]) }
                }
              }
            }
          }
        }
      }
      .animation(reduce ? nil : .spring(response: 0.32, dampingFraction: 0.86), value: m.files)
    case .clips, .note: Utility(m: m, page: m.page)
    case .devices:
      VStack {
        HStack {
          Text("Sound output").bold()
          Spacer()
          Text(m.battery)
          Button("Refresh") {
            m.accessories = Accessory.connected()
            m.outputs = SoundSystem.list()
            m.refreshPods()
          }
        }
        SystemVolume(m: m)
        if m.routeError { Text("Could not switch output").foregroundStyle(.orange) }
        ScrollView {
          PodsCard(m: m)
          ForEach(m.accessories) { item in
            HStack {
              ZStack {
                Circle().stroke(.white.opacity(0.12), lineWidth: 3)
                Circle().trim(from: 0, to: Double(item.percent) / 100).stroke(mint, lineWidth: 3)
                  .rotationEffect(.degrees(-90))
                Image(systemName: "bolt.fill").font(.caption)
              }.frame(width: 26, height: 26)
              Text(item.id)
              Spacer()
              Text("\(item.percent)%")
            }.padding(6)
          }
          ForEach(m.outputs) { device in
            Button {
              m.routeError = !SoundSystem.select(device.id)
              m.pollSound()
            } label: {
              HStack {
                Label(device.name, systemImage: device.icon)
                Spacer()
                if m.output == device.id {
                  Image(systemName: "checkmark.circle.fill").foregroundStyle(mint)
                }
              }.padding(9).background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
            }
          }
        }
      }.onAppear {
        m.accessories = Accessory.connected()
        m.outputs = SoundSystem.list()
        m.pollSound()
      }
    case .undo:
      VStack {
        HStack {
          Toggle("Remember closed apps", isOn: $m.trackApps).toggleStyle(.switch)
          Spacer()
          Button("Clear") { m.closed = [] }
        }
        if m.closed.isEmpty {
          Text("Reopen recently closed apps here").foregroundStyle(.secondary).padding()
        }
        ScrollView {
          ForEach(m.closed, id: \.self) { file in
            Button {
              NSWorkspace.shared.openApplication(at: file, configuration: .init()) { app, _ in
                if app != nil { DispatchQueue.main.async { m.closed.removeAll { $0 == file } } }
              }
            } label: {
              HStack {
                Image(nsImage: NSWorkspace.shared.icon(forFile: file.path)).resizable().frame(
                  width: 26, height: 26)
                Text(file.deletingPathExtension().lastPathComponent)
                Spacer()
                Text("Reopen").foregroundStyle(mint)
              }.padding(5)
            }
          }
        }
      }
    case .desktops:
      desktops
    case .help:
      VStack(alignment: .leading, spacing: 8) {
        Text("GopsMacIsland " + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")).font(.headline)
        Text("Hover to open  ·  Click to pin  ·  Esc to collapse")
        Text("⌃⌥Space  Island       ⌃⌥N  Note       ⌃⌥V  Clipboard")
        Text("⌃⌥Z  Undo               ⌃⌥P  Privacy    ⌘P  Pin first clip")
        Text("Swipe the header for tabs · Pinch in to close · Swipe music to skip").foregroundStyle(
          .secondary)
      }
    case .settings:
      Button("Open Settings…") { controller.preferences() }
    }
  }
  var focus: some View {
    HStack(spacing: 25) {
      ZStack {
        Circle().stroke(.white.opacity(0.14), lineWidth: 5)
        Circle().trim(from: 0, to: m.remaining / m.total).stroke(
          mint, style: StrokeStyle(lineWidth: 5, lineCap: .round)
        ).rotationEffect(.degrees(-90))
        Text(m.remaining == 0 ? "Done" : clockText(m.remaining)).font(
          .title2.bold().monospacedDigit())
      }.frame(width: 96, height: 96)
      VStack(spacing: 18) {
        HStack {
          ForEach([15, 25, 50], id: \.self) { n in
            Button {
              m.minutes = n
              reset()
            } label: {
              Text("\(n)").fontWeight(.medium).frame(width: 38, height: 26)
                .background(
                  m.minutes == n ? mint.opacity(0.24) : .white.opacity(0.09), in: Capsule()
                )
                .foregroundStyle(m.minutes == n ? mint : .white)
            }.help("\(n) minutes")
          }
          Stepper("\(m.minutes) min", value: $m.minutes, in: 1...180).fixedSize().onChange(
            of: m.minutes
          ) { reset() }
        }.disabled(m.end != nil)
        HStack(spacing: 25) {
          Button(
            m.end == nil
              ? (m.remaining > 0 && m.remaining < m.total ? "▶  Resume" : "▶  Start") : "Ⅱ  Pause"
          ) {
            m.toggleFocus()
          }.fontWeight(.bold).foregroundStyle(mint)
          Button("+5 min") { m.extendFocus() }
          Button("Reset") { reset() }
        }
      }
    }
  }

  var desktops: some View {
    let apps = NSWorkspace.shared.runningApplications
      .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != Bundle.main.bundleIdentifier }
      .sorted { ($0.localizedName ?? "") < ($1.localizedName ?? "") }
    return VStack(alignment: .leading, spacing: 10) {
      HStack {
        Toggle("Desktop map", isOn: $m.mapOn).toggleStyle(.switch)
        if m.mapOn { Button("Refresh") { m.scanDesktops() } }
        Spacer()
        Button("Mission Control") {
          NSWorkspace.shared.openApplication(
            at: URL(fileURLWithPath: "/System/Applications/Mission Control.app"),
            configuration: .init())
        }.foregroundStyle(mint)
      }
      if m.mapOn { DesktopGrid(m: m) } else {
      Text("Open Mission Control to move windows or create a desktop.")
        .font(.caption).foregroundStyle(.secondary)
      if apps.isEmpty {
        Text("No open apps").foregroundStyle(.secondary).padding(.vertical, 8)
      } else {
        ScrollView {
          LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 8)], spacing: 8) {
            ForEach(apps, id: \.processIdentifier) { app in
              Button {
                app.activate(options: [.activateAllWindows])
              } label: {
                HStack(spacing: 7) {
                  if let icon = app.icon { Image(nsImage: icon).resizable().frame(width: 24, height: 24) }
                  Text(app.localizedName ?? "App").lineLimit(1)
                  Spacer(minLength: 0)
                }.padding(8).background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
              }.buttonStyle(.plain)
            }
          }
        }
      }
      }
    }.onAppear { m.scanDesktops() }.onDisappear { m.tiles = [] }
  }
  func reset() {
    m.end = nil
    m.total = Double(m.minutes * 60)
    m.remaining = m.total
  }

  var cover: some View {
    ZStack {
      LinearGradient(colors: [.orange, .pink], startPoint: .topLeading, endPoint: .bottomTrailing)
      if let art = m.artwork ?? m.remoteCover {
        Image(nsImage: art).resizable().scaledToFill()
      } else {
        Image(systemName: "music.note").foregroundStyle(.white)
      }
    }.clipShape(RoundedRectangle(cornerRadius: 7))
  }
  var music: some View {
    VStack(spacing: 7) {
      HStack(spacing: 13) {
        cover.frame(width: 52, height: 52).font(.title2)
          .overlay(alignment: .bottomTrailing) {
            if m.player == nil, !m.external.isEmpty,
              let icon = NSRunningApplication.runningApplications(withBundleIdentifier: m.source).first?.icon {
              Image(nsImage: icon).resizable().frame(width: 20, height: 20).offset(x: 4, y: 4)
            }
          }
        VStack(alignment: .leading, spacing: 3) {
          Text(
            m.player != nil
              ? m.queue[m.index].deletingPathExtension().lastPathComponent
              : m.remote?.title ?? (m.external.isEmpty ? "System playback" : m.external)
          ).font(.system(size: 16, weight: .semibold)).lineLimit(1)
          Text(
            !m.error.isEmpty
              ? m.error : m.player != nil ? "Local audio" : m.remote?.artist ?? (m.external.isEmpty ? "Controls the active macOS player" : m.artist)
          ).foregroundStyle(.secondary).lineLimit(1)
        }
        Spacer()
        if let p = m.player {
          Meter(player: p, color: Color(nsColor: m.artworkTint)).frame(width: 26, height: 24)
        } else if m.remote != nil {
          Waveform(playing: m.remote?.playing == true, color: mint).frame(width: 25, height: 20)
        } else if !m.external.isEmpty {
          Button("Show app") {
            NSRunningApplication.runningApplications(withBundleIdentifier: m.source).first?
              .activate()
          }.foregroundStyle(mint)
        }
        Button {
          m.choose(audio: true)
        } label: {
          Image(systemName: "folder").padding(7)
        }.help("Open local audio")
      }
      if let p = m.player {
        HStack {
          Text(clockText(p.currentTime))
          CapsuleSlider(value: p.currentTime / max(1, p.duration), label: "Position",
            onChange: { _ in }, onCommit: {
              p.currentTime = $0 * p.duration
              m.objectWillChange.send()
              m.syncPlayer()
            })
          Text("−" + clockText(p.duration - p.currentTime))
        }.font(.caption.monospacedDigit()).foregroundStyle(.secondary).tint(.white)
        HStack {
          Image(systemName: "speaker.wave.2.fill").font(.caption)
          CapsuleSlider(value: Double(m.volume), label: "Track volume", onChange: {
            m.volume = Float($0)
            p.volume = m.volume
          }).frame(width: 72)
          Spacer()
          Button {
            m.play(m.index - 1)
          } label: {
            Image(systemName: "backward.fill")
          }
          Button {
            if p.isPlaying { p.pause() } else { p.play() }
            m.objectWillChange.send()
            m.syncPlayer()
          } label: {
            Image(systemName: p.isPlaying ? "pause.fill" : "play.fill").frame(width: 62)
          }
          Button {
            m.play(m.index + 1)
          } label: {
            Image(systemName: "forward.fill")
          }
          Spacer()
          HStack {
            Button {
              p.stop()
              m.player = nil
              m.artwork = nil
              m.queue = []
              m.syncPlayer()
            } label: {
              Image(systemName: "stop.fill").font(.caption)
            }.help("Close queue")
            Spacer()
            Button {
              m.page = .devices
            } label: {
              Image(systemName: "airplayaudio")
            }.help("Sound output")
          }.frame(width: 96)
        }.font(.title2)
      } else { RemoteControls(m: m) }
    }
  }
}

struct SystemVolume: View {
  @ObservedObject var m: Model
  var body: some View {
    HStack {
      Button {
        guard m.output == SoundSystem.current else { m.pollSound(); return }
        m.routeError = !Audio.setMuted(!m.sound.muted, on: m.output)
        m.pollSound()
      } label: {
        Image(systemName: m.sound.muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
      }.disabled(!m.sound.muteSupported).help("Toggle system mute")
      if m.sound.supported {
        CapsuleSlider(value: Double(m.sound.volume), label: "System volume", onChange: { value in
          guard m.output == SoundSystem.current else { m.pollSound(); return }
          m.routeError = !Audio.setVolume(Float(value), on: m.output)
          m.pollSound()
        })
        Text("\(Int((m.sound.volume * 100).rounded()))%").monospacedDigit()
      } else { Text("Volume controlled by device").foregroundStyle(.secondary) }
    }
  }
}
