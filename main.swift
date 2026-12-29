import Carbon
import SwiftUI

final class Panel: NSPanel {
  override var canBecomeKey: Bool { true }
  override func cancelOperation(_ sender: Any?) { controller.dismiss() }
  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
      let k = event.charactersIgnoringModifiers,
      let action = ["a": "selectAll:", "v": "paste:", "c": "copy:", "x": "cut:", "z": "undo:"][k]
    {
      return NSApp.sendAction(NSSelectorFromString(action), to: nil, from: self)
    }
    return super.performKeyEquivalent(with: event)
  }
}

final class Controller: NSObject, NSApplicationDelegate {
  let m = Model()
  let panel = Panel(
    contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
    defer: false)
  let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  var hoverTask: DispatchWorkItem?
  var hotkeys = [EventHotKeyRef]()
  var settingsWindow: NSWindow?
  var suppressed = false
  var checkingWindows = false
  var overrideVisibility = false
  var pull: CGFloat = 0
  var pulled = false
  var aux: Panel?
  var auxPage: Page?
  var lockPanel: LockPanel?
  var testing = CommandLine.arguments.contains("--self-test")
  var settle: DispatchWorkItem?
  var resizeCount = 0
  var goal = CGRect.zero
  var swipe: CGFloat = 0
  var vertical: CGFloat = 0
  var swipeHeader = false
  var pinch: CGFloat = 0
  var screen: NSScreen { NSScreen.screens.first! }
  var top: CGFloat { max(25, screen.safeAreaInsets.top) }
  var floatingHeight: CGFloat { max(26, top - 6) }
  var floatingInside: Bool?
  var width: CGFloat {
    if let l = screen.auxiliaryTopLeftArea, let r = screen.auxiliaryTopRightArea {
      return max(120, r.minX - l.maxX)
    }
    return 180
  }
  func applicationDidFinishLaunching(_ notification: Notification) {
    panel.level = .statusBar
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.hidesOnDeactivate = false
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
    panel.isReleasedWhenClosed = false
    m.present = { [self] page, pin in
      guard !suppressed || overrideVisibility else { return }
      hoverTask?.cancel()
      m.peekText = ""
      m.page = page
      m.pinned = pin
      m.expanded = true
      layout()
      if pin { panel.makeKey() }
    }
    m.close = { self.dismiss() }
    lockPanel = LockPanel(m: m)
    DistributedNotificationCenter.default().addObserver(
      forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main
    ) { [weak self] _ in self?.updateLockCard() }
    DistributedNotificationCenter.default().addObserver(
      forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main
    ) { [weak self] _ in self?.updateLockCard() }
    status.button?.image = NSImage(
      systemSymbolName: "rectangle.topthird.inset.filled", accessibilityDescription: "GopsMacIsland")
    status.button?.target = self
    status.button?.action = #selector(toggle)
    rebuild()
    if testing {
      DispatchQueue.main.async { self.test() }
      return
    }
    m.monitor()
    checkVisibility()
    NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification,
      object: nil, queue: .main) { [weak self] _ in self?.checkVisibility() }
    Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in self.checkVisibility() }
    // Observe the gap without covering menu-bar items with a transparent window.
    NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
      self?.trackFloatingPointer()
    }
    NSEvent.addLocalMonitorForEvents(matching: .mouseMoved) { [weak self] event in
      self?.trackFloatingPointer()
      return event
    }
    NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { _ in
      if self.auxPage == .clips { self.aux?.orderOut(nil) }
      if !self.panel.frame.contains(NSEvent.mouseLocation) { self.dismiss() }
    }
    NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .scrollWheel, .magnify]) { e in
      if e.type == .keyDown && e.modifierFlags.contains(.command) && e.charactersIgnoringModifiers == "," {
        self.preferences()
        return nil
      }
      if e.window === self.settingsWindow, self.settingsWindow != nil {
        if e.keyCodeIfKeyboard == 53 { self.settingsWindow?.close(); return nil }
        return e
      }
      if e.window === self.panel && !self.m.choosing && e.type == .scrollWheel && e.momentumPhase.isEmpty {
        if e.phase == .began || e.phase == .mayBegin {
          self.pull = 0
          self.pulled = false
          let inset = self.screen.safeAreaInsets.top > 0 && self.m.style != 2 ? self.top : 0
          self.swipeHeader = !self.m.expanded || self.panel.frame.height - e.locationInWindow.y <= inset + 40
        }
        if self.swipeHeader && !e.phase.isEmpty {
          self.pull += e.scrollingDeltaY * (e.isDirectionInvertedFromDevice ? 1 : -1)
          if self.pull > 40 && !self.pulled && !self.m.drawer {
            self.pulled = true
            self.m.toggleDrawer()
          }
          if self.pulled { return nil }
        }
      }
      if e.window === self.panel && self.m.expanded && !self.m.choosing {
        if e.type == .magnify {
          if e.phase == .began { self.pinch = 0 }
          self.pinch += e.magnification
          if self.pinch < -0.16 { self.m.feedback(); self.dismiss() }
          return nil
        }
        if e.type == .scrollWheel && e.momentumPhase.isEmpty && !e.phase.isEmpty {
          if e.phase == .began || e.phase == .mayBegin {
            self.swipe = 0
            self.vertical = 0
            let inset = self.screen.safeAreaInsets.top > 0 && self.m.style != 2 ? self.top : 0
            self.swipeHeader = self.panel.frame.height - e.locationInWindow.y <= inset + 40
          }
          self.swipe += e.scrollingDeltaX
          self.vertical += abs(e.scrollingDeltaY)
          if e.phase == .ended && abs(self.swipe) > max(45, self.vertical * 1.4) {
            let step = self.swipe < 0 ? 1 : -1
            if self.swipeHeader || ![Page.music, .shelf, .clips, .note, .settings].contains(self.m.page) {
              self.m.stepTab(step)
            } else if self.m.page == .music && !self.m.hidden {
              self.m.feedback()
              if self.m.player != nil { self.m.play(self.m.index + step) }
              else { self.m.transport(step > 0 ? .next : .previous) }
            }
            self.swipe = 0
          }
        }
      }
      if e.window === self.aux, e.keyCodeIfKeyboard == 53 {
        self.aux?.orderOut(nil)
        return nil
      }
      if e.keyCodeIfKeyboard == 53 && !self.m.choosing {
        self.dismiss()
        return nil
      }
      if e.type == .leftMouseDown && e.window === self.panel && self.m.expanded {
        self.m.pinned = true
      }
      return e
    }
    Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in
      self.trackFloatingPointer()
      self.m.tick()
      self.m.pollBrightness()
      self.updateLockCard()
      self.m.pollSound()
      self.layout()
      let label = self.m.end == nil ? "" : " " + clockText(self.m.remaining)
      if self.status.button?.title != label {
        self.status.button?.title = label
        self.status.button?.image =
          label.isEmpty
          ? NSImage(
            systemSymbolName: "rectangle.topthird.inset.filled",
            accessibilityDescription: "GopsMacIsland") : self.progressIcon()
      }
    }
    Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { _ in
      self.m.refreshPower()
      self.m.pollUSB()
    }
    Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { _ in self.m.refresh() }
    Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in self.m.checkPrivacy() }
    Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in self.m.readRemote() }
    Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { _ in self.m.refreshPods() }
    m.refresh()
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, _ in
        var key = EventHotKeyID()
        GetEventParameter(
          event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
          MemoryLayout<EventHotKeyID>.size, nil, &key)
        controller.shortcut(key.id)
        return noErr
      }, 1,
      [
        EventTypeSpec(
          eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
      ], nil, nil)
    for (i, key) in [kVK_Space, kVK_ANSI_N, kVK_ANSI_V, kVK_ANSI_P, kVK_ANSI_Z].enumerated() {
      var ref: EventHotKeyRef?
      RegisterEventHotKey(
        UInt32(key), UInt32(controlKey | optionKey),
        EventHotKeyID(signature: 0x4953_4C44, id: UInt32(i)), GetApplicationEventTarget(), 0, &ref)
      if let ref { hotkeys.append(ref) }
    }
  }
  func test() {
    precondition(!m.capture && !m.calendarOn && !m.expanded)
    precondition(
      LiveItem(url: URL(string: "gopsmacisland://activity?title=Test&minutes=5")!)?.title == "Test")
    precondition(LiveItem(url: URL(string: "gopsmacisland://activity?title=")!) == nil)
    precondition(!Audio.setVolume(.nan, on: 0))
    precondition(!Audio.snapshot(nil).supported)
    let sample = URL(fileURLWithPath: "/tmp/synthetic-shelf-item")
    m.add([sample, sample])
    precondition(m.files == [sample])
    m.removeFromShelf([sample])
    precondition(m.files.isEmpty)
    m.restoreShelf()
    precondition(m.files == [sample] && m.removedFiles.isEmpty)
    m.files = []
    let progress = LiveItem(url: URL(string: "gopsmacisland://activity?id=t&title=Test&progress=0.5")!)
    precondition(progress?.progress == 0.5 && progress?.id == "t")
    precondition(LiveItem(url: URL(string: "gopsmacisland://activity?id=t&end=1")!)?.ending == true)
    precondition(LiveItem(url: URL(string: "gopsmacisland://notify?title=Demo&body=Body")!)?.detail == "Body")
    precondition(!m.observeMusic && !m.bluetoothOn && !m.mapOn)
    var received = [Transport]()
    for command in [Transport.previous, .toggle, .next] {
      m.transport(command) { received.append($0); return true }
    }
    precondition(received.map(\.rawValue) == [5, 2, 4])
    m.transport(.next) { _ in false }
    precondition(m.remoteError)
    m.resetRemote()
    let simulated = ["batteryPercentLeft": 82, "batteryPercentRight": 56, "batteryPercentCase": 101]
    precondition(Headset.levels { simulated[$0] } == [82, 56, nil])
    precondition(Headset.levels { $0 == "batteryPercentCombined" ? 50 : nil } == [50])
    precondition(Headset.levels { _ in nil } == [nil])
    precondition(SpaceMap.outline(.zero, on: .zero) == nil)
    let sampleSpaces = SpaceMap.desktops([["Spaces": [["ManagedSpaceID": 12], ["ManagedSpaceID": 13, "type": 4]],
      "Current Space": ["ManagedSpaceID": 12]]], display: nil)
    precondition(sampleSpaces.count == 1 && sampleSpaces[0].current)
    m.stack(progress!)
    m.stack(LiveItem(url: URL(string: "gopsmacisland://activity?id=b&title=Other")!)!)
    m.stack(progress!)
    precondition(m.activities.count == 2 && m.activity?.id == "b")
    m.rotateActivity(backward: false)
    precondition(m.activity?.id == "t")
    m.rotateActivity(backward: true)
    precondition(m.activity?.id == "b")
    m.activities = []
    m.options.minimal = true
    m.peek("Suppressed", "airpodspro")
    precondition(m.peekText.isEmpty)
    m.options = IslandOptions()
    m.stepTab(-1)
    precondition(m.page == .clips)
    m.stepTab(1)
    precondition(m.page == .music)
    let ac = PowerSample(plugged: true, charging: true, percent: 60)
    let paused = PowerSample(plugged: true, charging: false, percent: 80)
    let low = PowerSample(plugged: false, charging: false, percent: 19)
    precondition(paused.message(after: ac) == "Charging paused")
    precondition(ac.message(after: low) == "Charging")
    precondition(low.message(after: paused) == "On battery")
    precondition(low.message(after: PowerSample(plugged: false, charging: false, percent: 21)) == "Low battery")
    precondition(low.message(after: low) == nil)
    precondition(USBDevices.change(from: [1], to: [1, 2]) == "USB connected")
    precondition(USBDevices.change(from: [1, 2], to: [1]) == "USB disconnected")
    precondition(USBDevices.change(from: [1], to: [1]) == nil)
    precondition(!m.watchUSB)
    m.present(.focus, true)
    let beforeAlert = panel.frame
    m.notify("USB connected", "cable.connector")
    precondition(m.notice != nil && panel.frame.height == beforeAlert.height + 32)
    m.notice = IslandNotice(text: "Test", icon: "headphones", until: .distantPast)
    m.checkTimers()
    precondition(m.notice == nil && panel.frame == beforeAlert)
    m.smartAlerts = false
    m.notify("Muted", "headphones")
    precondition(m.notice == nil)
    m.smartAlerts = true
    dismiss()
    let originalAppearance = m.appearance
    m.appearance = Appearance()
    for theme in Theme.allCases {
      m.appearance.theme = theme
      let encoded = try! JSONEncoder().encode(m.appearance)
      precondition((try? JSONDecoder().decode(Appearance.self, from: encoded)) == m.appearance)
    }
    m.appearance.setColor(.white)
    precondition(m.appearance.theme == .custom && m.appearance.rgb == 0xffffff)
    m.appearance = Appearance()
    let display = CGRect(x: 0, y: 0, width: 1440, height: 900)
    precondition(FullScreenCheck.covers(display, display: display, notch: 32))
    let mac = CGRect(x: 0, y: 0, width: 1470, height: 956)
    let maximized = CGRect(x: 0, y: 33, width: 1470, height: 923)
    precondition(!FullScreenCheck.covers(maximized, display: mac, notch: 32))
    precondition(FullScreenCheck.covers(maximized, display: mac, notch: 32, nativeFullScreen: true))
    precondition(!FullScreenCheck.covers(display.insetBy(dx: 20, dy: 30), display: display, notch: 32))
    setSuppressed(true)
    precondition(!panel.isVisible)
    toggle()
    precondition(panel.isVisible && m.expanded)
    dismiss()
    precondition(!panel.isVisible)
    setSuppressed(false)
    precondition(panel.isVisible)
    m.toggleFocus()
    precondition(m.interactiveCompact && m.end != nil)
    m.toggleFocus()
    precondition(m.interactiveCompact && m.end == nil)
    m.remaining = 900
    m.extendFocus()
    precondition(m.remaining == 1200)
    m.remaining = 1500
    m.total = 1500
    m.present(.focus, true)
    let normalHeight = panel.frame.height
    m.toggleDrawer()
    precondition(m.drawer && panel.frame.height == normalHeight + 46)
    dismiss()
    precondition(!m.drawer)
    preferences()
    precondition(settingsWindow?.isVisible == true)
    for pane in PreferencePane.allCases {
      m.preferencePane = pane
      settingsWindow?.contentView?.layoutSubtreeIfNeeded()
      settingsWindow?.displayIfNeeded()
    }
    m.preferencePane = .appearance
    settingsWindow?.orderOut(nil)
    m.appearance = originalAppearance
    let savedStyle = m.style
    m.style = 2
    let pill = panel.frame
    let topEdge = screen.frame.maxY
    precondition(pill.maxY == topEdge - top - 6 && pill.height == floatingHeight)
    let gap = CGPoint(x: pill.midX, y: pill.maxY + 3)
    precondition(floatingHit(gap) && floatingHit(CGPoint(x: pill.midX, y: topEdge)))
    precondition(!floatingHit(CGPoint(x: pill.midX, y: topEdge + 1)))
    precondition(!floatingHit(CGPoint(x: pill.maxX + 10, y: pill.midY)))
    m.peek("Test", "music.note")
    precondition(panel.frame.maxY == pill.maxY && panel.frame.height == 60)
    m.present(.settings, false)
    precondition(panel.frame.maxY == pill.maxY && floatingHit(gap))
    precondition(!floatingHit(CGPoint(x: pill.midX, y: panel.frame.minY - 10)))
    dismiss()
    precondition(panel.frame == pill)
    m.style = 0
    precondition(panel.frame.maxY == topEdge)
    m.style = savedStyle
    let initial = panel.frame
    for page in Page.allCases {
      m.present(page, true)
      panel.contentView?.layoutSubtreeIfNeeded()
      panel.displayIfNeeded()
      precondition(panel.frame == goal && panel.frame.width >= 500)
    }
    m.end = Date().addingTimeInterval(62)
    m.tick()
    precondition((61...62).contains(m.remaining) && clockText(62) == "1:02")
    precondition(clipColor("#abcdef") != nil && clipColor("#12zz34") == nil)
    precondition(blockedClipboardSource("com.apple.Passwords") && !blockedClipboardSource("com.apple.TextEdit"))
    m.remote = TrackInfo(["kMRMediaRemoteNowPlayingInfoTitle": "Test",
      "kMRMediaRemoteNowPlayingInfoDuration": 120.0, "kMRMediaRemoteNowPlayingInfoElapsedTime": 135.0])
    precondition(m.remote?.elapsed == 120)
    m.headsets = [Headset(id: "1", name: "Test", connected: true, levels: [10,nil,60])]
    m.previewClip = "synthetic"
    shortcut(3)
    precondition(m.previewClip == nil && m.headsets.isEmpty && m.remote == nil)
    m.transport(.toggle) { _ in preconditionFailure("Private transport") }
    m.notify("Private", "headphones")
    precondition(m.hidden && m.events.isEmpty && m.notice == nil && m.peekText.isEmpty)
    m.record("sample")
    m.pin("sample")
    m.search = "amp"
    precondition(m.ordered == ["sample"])
    for i in 1...55 { m.record("example-\(i)") }
    precondition(m.history.count == 50 && m.history.contains("sample") && m.dates.count == 50)
    m.capture = false
    precondition(m.history.isEmpty)
    precondition(m.pins.isEmpty && m.search.isEmpty)
    m.manual = false
    m.end = nil
    m.remaining = m.total
    dismiss()
    precondition(panel.frame == initial)
    m.peek("Test", "music.note")
    precondition(panel.frame.height > initial.height)
    m.peekEnd = .distantPast
    m.checkTimers()
    precondition(panel.frame == initial)
    m.capture = true
    m.record("old")
    m.dates["old"] = .distantPast
    m.checkTimers()
    precondition(m.history.isEmpty)
    m.capture = false
    detach(.clips)
    precondition(aux?.isVisible == true)
    shortcut(3)
    precondition(aux?.isVisible == false)
    shortcut(3)
    m.pollSound()
    m.pollBrightness()
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    let shot = folder.appendingPathComponent("Screenshot 2026-12-24 at 11.23.28 PM.png")
    let other = folder.appendingPathComponent("unrelated.png")
    m.screenshotFolder = folder
    m.watcher.start(folder, model: m)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
      try! Data([1]).write(to: other)
      try! Data([1]).write(to: shot)
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
      self.m.stopWatching()
      let passed = self.m.files == [shot] && self.m.screenshots == [shot]
      self.m.files = []
      self.m.screenshots = []
      try? FileManager.default.removeItem(at: shot)
      try? FileManager.default.removeItem(at: other)
      try? FileManager.default.removeItem(at: folder)
      precondition(passed, "Screenshot watcher")
      self.testMotion()
    }
  }
  func testMotion() {
    resizeCount = 0
    testing = false
    m.present(.music, true)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) { self.dismiss() }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { self.m.present(.focus, true) }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25 + 0.7 / m.options.speed) {
      precondition(self.panel.frame == self.goal && self.m.surfaceSize == self.goal.size)
      precondition(self.resizeCount <= 6, "Unexpected per-frame window resizing")
      if CommandLine.arguments.contains("--inspect-glass") {
        self.m.style = 1
        self.m.present(.music, true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
          print("Window", self.panel.windowNumber)
          fflush(stdout)
          DispatchQueue.main.asyncAfter(deadline: .now() + 15) { NSApp.terminate(nil) }
        }
        return
      }
      if CommandLine.arguments.contains("--preview") {
        self.testing = true
        if CommandLine.arguments.contains("--black") { self.m.style = 0; self.m.appearance = Appearance() }
        if CommandLine.arguments.contains("--alert") {
          self.m.notify("Charging  ·  60%", "battery.100")
        } else if CommandLine.arguments.contains("--settings") {
          self.preferences()
        } else if CommandLine.arguments.contains("--drawer") {
          self.m.toggleDrawer()
        } else if CommandLine.arguments.contains("--connection") {
          self.dismiss()
          self.m.peek("AirPods Pro", "airpodspro")
          self.m.podPeek = Headset(id: "demo", name: "AirPods Pro", connected: true, levels: [82, 76, 42])
        } else if CommandLine.arguments.contains("--pods") {
          self.m.headsets = [Headset(id: "demo", name: "AirPods Pro", connected: true, levels: [82, 76, 42])]
          self.m.present(.devices, true)
        } else {
          self.m.present(.music, true)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) { self.finishTest() }
        return
      }
      self.finishTest()
    }
  }
  func finishTest() {
    if CommandLine.arguments.contains("--preview"), let v = (CommandLine.arguments.contains("--settings") ? settingsWindow?.contentView : panel.contentView),
      let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds)
    {
      v.cacheDisplay(in: v.bounds, to: rep)
      if let png = rep.representation(using: .png, properties: [:]) {
        FileHandle.standardOutput.write(png)
      }
    } else {
      print("Window resizes during interrupted open/close/open:", resizeCount)
      print("MediaRemote symbols: transport=\(SystemPlayer.send != nil), track=\(SystemPlayer.info != nil), seek=\(SystemPlayer.seek != nil)")
      print(
        "PASS: six settings panes, themes, visibility override, compact timer, pull-down drawer, power transitions, USB changes, notice expiry and suppression, floating gap, hover bounds, style switching, screenshot watcher, activity stack, minimal mode, tab wrap, simulated transport, headphone levels, desktop parsing, \(Page.allCases.count) pages, shelf undo, audio guards, color preview, clipboard exclusions, timer, privacy, clipboard cap, pinning, expiry, detached window, interrupted springs"
      )
    }
    NSApp.terminate(nil)
  }
  func shortcut(_ id: UInt32) {
    if id == 4 { reveal() }
    switch id {
    case 1: detach(.note)
    case 2: detach(.clips)
    case 3:
      m.manual.toggle()
      m.privacyChanged()
    case 4: m.present(.undo, true)
    default: toggle()
    }
  }
  @objc func toggle() {
    if m.expanded && m.pinned { dismiss() } else { reveal(); m.present(m.preferred, true) }
  }
  func dismiss() {
    guard !m.choosing else { return }
    hoverTask?.cancel()
    overrideVisibility = false
    if suppressed { panel.orderOut(nil) }
    m.drawer = false
    m.pinned = false
    m.notice = nil
    m.expanded = false
    panel.resignKey()
    layout()
  }
  func floatingHit(_ point: CGPoint) -> Bool {
    let frame = goal == .zero ? panel.frame : goal
    return point.y <= screen.frame.maxY && point.y >= frame.minY - 4
      && point.x >= frame.minX - 4 && point.x <= frame.maxX + 4
  }
  func hoverHit(_ point: CGPoint) -> Bool {
    guard floatingHit(point) else { return false }
    // Keep the two compact control wings clickable, even with a running timer.
    if m.interactiveCompact || (suppressed && !overrideVisibility) {
      return abs(point.x - screen.frame.midX) <= width / 2
    }
    return true
  }
  func trackFloatingPointer() {
    guard !CommandLine.arguments.contains("--self-test") else { return }
    let inside = hoverHit(NSEvent.mouseLocation)
    guard floatingInside != inside else { return }
    floatingInside = inside
    hover(inside)
  }
  func hover(_ inside: Bool) {
    guard !CommandLine.arguments.contains("--self-test") else { return }
    hoverTask?.cancel()
    guard !m.pinned, !m.choosing, !(suppressed && m.guarded) else { return }
    let task = DispatchWorkItem { [self] in
      guard !m.pinned, !m.choosing, !(suppressed && m.guarded) else { return }
      if hoverHit(NSEvent.mouseLocation) != inside {
        trackFloatingPointer()
        return
      }
      if inside && !m.expanded {
        reveal()
        m.present(m.preferred, false)
      } else if inside {
        return
      } else {
        dismiss()
      }
    }
    hoverTask = task
    let delay = inside ? (suppressed ? 0.45 : 0.095) : 0.24
    DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: task)
  }
  func detach(_ page: Page) {
    guard !m.hidden else {
      m.present(page, true)
      return
    }
    dismiss()
    if auxPage == page, aux?.isVisible == true {
      aux?.orderOut(nil)
      return
    }
    aux?.orderOut(nil)
    let win = Panel(
      contentRect: NSRect(x: 0, y: 0, width: 460, height: 330),
      styleMask: [.titled, .closable, .resizable, .nonactivatingPanel], backing: .buffered,
      defer: false)
    win.isReleasedWhenClosed = false
    win.title = page.rawValue
    win.level = .floating
    win.hidesOnDeactivate = false
    win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    win.minSize = NSSize(width: 380, height: 230)
    win.contentView = NSHostingView(
      rootView: Utility(m: m, page: page).padding().preferredColorScheme(.dark))
    win.center()
    aux = win
    auxPage = page
    win.makeKeyAndOrderFront(nil)
  }
  var cardHeight: CGFloat {
    switch m.page {
    case .focus: return 112
    case .music: return m.player == nil ? 150 : 138
    case .settings: return 324
    case .devices: return 270
    case .today, .clips, .note, .undo, .desktops: return 190
    default: return 128
    }
  }
  func layout() {
    let floating = m.style == 2
    let peek = !m.peekText.isEmpty && !m.expanded
    let w = (m.expanded ? m.options.width : peek ? 372 : width + 2 * m.wing) + (floating ? 0 : 14)
    let h =
      m.expanded
      ? cardHeight + m.options.padding + (m.notice == nil ? 64 : 96) + (m.drawer ? 46 : 0) + (screen.safeAreaInsets.top > 0 && !floating ? top : 0)
      : peek ? 60 + (floating ? 0 : top) : floating ? floatingHeight : top
    let edge = screen.frame.maxY - (floating ? top + 6 : 0)
    let target = CGRect(x: screen.frame.midX - w / 2, y: edge - h, width: w, height: h).integral
    guard target != goal else { return }
    let previous = goal
    settle?.cancel()
    settle = nil
    goal = target
    let instant = testing || previous == .zero || suppressed
      || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    if instant {
      if m.surfaceSize != target.size { m.surfaceSize = target.size }
      resizeCount += 1
      panel.setFrame(target, display: true)
      if !suppressed || overrideVisibility { panel.orderFrontRegardless() }
      return
    }

    // Use a stable host during the spring. The final trim restores the precise hit area.
    let speed = m.options.speed
    let growing = target.height > previous.height
    let response = (growing ? 0.29 : 0.24) / speed
    let width = max(panel.frame.width, target.width)
    let height = max(panel.frame.height, target.height)
    let canvas = CGRect(x: target.midX - width / 2, y: target.maxY - height,
                        width: width, height: height)
    if panel.frame != canvas { resizeCount += 1; panel.setFrame(canvas, display: false) }
    withAnimation(.spring(response: response, dampingFraction: growing ? 0.94 : 1)) {
      m.surfaceSize = target.size
    }
    let work = DispatchWorkItem { [weak self] in
      guard let self, self.goal == target else { return }
      if self.panel.frame != target { self.resizeCount += 1; self.panel.setFrame(target, display: false) }
      self.settle = nil
    }
    settle = work
    DispatchQueue.main.asyncAfter(deadline: .now() + response * 1.45, execute: work)
  }
  func rebuild() {
    goal = .zero
    let host = NSHostingView(rootView: Island(m: m, top: top))
    host.sizingOptions = []
    panel.contentView = host
    layout()
  }
  func applicationDidChangeScreenParameters(_ notification: Notification) {
    m.checkPrivacy()
    rebuild()
  }
  func updateLockCard() {
    guard let lockPanel, !CommandLine.arguments.contains("--self-test") else { return }
    guard m.lockCard && !m.hidden else {
      if lockPanel.isVisible { lockPanel.orderOut(nil) }
      return
    }
    let locked = (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false
    let hasContent = m.remote != nil || m.player != nil || m.end != nil || m.alarm != nil || m.ringing
    guard locked && m.lockCard && !m.hidden && hasContent else {
      if lockPanel.isVisible { lockPanel.orderOut(nil) }
      return
    }
    guard !lockPanel.isVisible else { return }
    lockPanel.refreshFrame()
    lockPanel.orderFrontRegardless()
  }
}
extension NSEvent {
  var keyCodeIfKeyboard: UInt16? { type == .keyDown ? keyCode : nil }
}
let app = NSApplication.shared
let controller = Controller()
app.delegate = controller
app.setActivationPolicy(.accessory)
app.run()
