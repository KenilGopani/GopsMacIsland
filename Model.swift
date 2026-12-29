import AVFoundation
import Carbon
import EventKit
import IOKit.ps
import MediaPlayer
import SwiftUI

enum Page: String, CaseIterable {
  case undo = "Undo"
  case desktops = "Desktops"
  case devices = "Devices"
  case help = "Help"
  case music = "Now Playing"
  case today = "Today"
  case focus = "Focus"
  case shelf = "Shelf"
  case clips = "Clipboard"
  case note = "Note"
  case settings = "Settings"
  var icon: String {
    switch self {
    case .undo: return "arrow.uturn.backward"
    case .desktops: return "square.grid.2x2"
    case .devices: return "battery.100"
    case .help: return "questionmark"
    case .music: return "play.fill"
    case .today: return "calendar"
    case .focus: return "timer"
    case .shelf: return "tray.fill"
    case .clips: return "doc.on.clipboard"
    case .note: return "square.and.pencil"
    case .settings: return "gearshape.fill"
    }
  }
}

func clockText(_ seconds: Double) -> String {
  let n = max(0, Int(seconds))
  return String(format: "%d:%02d", n / 60, n % 60)
}

final class Model: NSObject, ObservableObject, AVAudioPlayerDelegate {
  @Published var previewClip: String?
  @Published var noteImage: NSImage?
  @Published var imageError = false
  @Published var surfaceSize = CGSize.zero
  @Published var preferencePane = PreferencePane.appearance
  @Published var drawer = false
  @Published var appearance = Appearance.load() {
    didSet {
      if !CommandLine.arguments.contains("--self-test"), let data = try? JSONEncoder().encode(appearance) {
        UserDefaults.standard.set(data, forKey: "appearanceV17")
      }
      if oldValue.autoHide != appearance.autoHide { controller.checkVisibility() }
    }
  }
  var interactiveCompact: Bool {
    guard appearance.compactControls, !hidden, !expanded, peekText.isEmpty else { return false }
    return end != nil || remaining != total || (!options.minimal && nextMeeting == nil && activity != nil)
  }
  @Published var options = CommandLine.arguments.contains("--self-test") ? IslandOptions() : IslandOptions.load() {
    didSet {
      if !CommandLine.arguments.contains("--self-test"), let data = try? JSONEncoder().encode(options) {
        UserDefaults.standard.set(data, forKey: "islandOptions")
      }
      if options.minimal { peekText = ""; notice = nil; podPeek = nil }
      controller.layout()
    }
  }
  let watcher = ScreenshotWatch()
  @Published var screenshotFolder: URL?
  @Published var screenshots = [URL]()
  @Published var screenshotError = ""
  @Published var burst: Date?
  @Published var podPeek: Headset?
  @Published var search = ""
  @Published var minutes = 25
  @Published var target = false
  @Published var page = Page.music
  @Published var expanded = false
  @Published var pinned = false
  @Published var manual = false
  @Published var cameraPrivacy = false { didSet { checkPrivacy() } }
  @Published var guarded = false
  var hidden: Bool { manual || guarded }
  @Published var style = UserDefaults.standard.integer(forKey: "islandStyle") {
    didSet {
      if !CommandLine.arguments.contains("--self-test") {
        UserDefaults.standard.set(style, forKey: "islandStyle")
      }
      controller.floatingInside = nil
      controller.layout()
    }
  }
  @Published var peekText = ""
  var peekIcon = ""
  var peekEnd = Date()
  @Published var accessories = [Accessory]()
  @Published var lockControls = false { didSet { syncPlayer() } }
  var commands = [(MPRemoteCommand, Any)]()
  var ownsSession = false
  @Published var output: UInt32 = 0
  @Published var outputs = [Output]()
  @Published var sound = AudioSnapshot()
  var lastBrightness: Int?
  var lastVolume: Int?
  @Published var routeError = false
  @Published var trackApps = false { didSet { if !trackApps { closed = [] } } }
  @Published var closed = [URL]()
  @Published var mapOn = false { didSet { scanDesktops() } }
  @Published var tiles = [DesktopTile]()
  @Published var bluetoothOn = false {
    didSet { if bluetoothOn { refreshPods() } else { clearPods() } }
  }
  @Published var headsets = [Headset]()
  @Published var podBusy = false
  @Published var podStatus = ""
  var podGeneration = UUID()
  @Published var remote: TrackInfo?
  @Published var remoteCover: NSImage?
  @Published var remoteError = false
  var remoteToken: UUID?
  @Published var observeMusic = false {
    didSet { if observeMusic { readRemote() } else { resetRemote() } }
  }
  @Published var external = ""
  var source = ""
  var artist = ""
  @Published var artwork: NSImage?
  @Published var artworkTint = NSColor.systemOrange
  @Published var keepAwake = false { didSet { configureSleep() } }
  @Published var interactiveLock = false {
    didSet { controller.lockPanel?.ignoresMouseEvents = !interactiveLock }
  }
  @Published var lockCard = UserDefaults.standard.bool(forKey: "lockCard") {
    didSet { UserDefaults.standard.set(lockCard, forKey: "lockCard"); controller.updateLockCard() }
  }
  var awakeToken: NSObjectProtocol?
  @Published var alarm: Date?
  @Published var alarmTime = Date().addingTimeInterval(3600)
  @Published var ringing = false
  var beepAt = Date()
  @Published var pins = Set<String>()
  var dates = [String: Date]()
  var lastMeeting: Date?
  var power: PowerSample?
  @Published var notice: IslandNotice?
  var usbIDs: Set<UInt64>?
  @Published var usbUnavailable = false
  @Published var watchUSB = false {
    didSet {
      usbIDs = nil
      usbUnavailable = false
      if watchUSB { pollUSB() }
      else if notice?.icon == "cable.connector" || peekIcon == "cable.connector" { clearNotice() }
    }
  }
  @Published var smartAlerts = CommandLine.arguments.contains("--self-test") || !UserDefaults.standard.bool(forKey: "muteDeviceNotices") {
    didSet {
      if !CommandLine.arguments.contains("--self-test") {
        UserDefaults.standard.set(!smartAlerts, forKey: "muteDeviceNotices")
      }
      if !smartAlerts { watchUSB = false; clearNotice() }
    }
  }
  @Published var allowActivities = false { didSet { if !allowActivities {
      activities = []
      latestAlert = nil
      if ["bell.fill", "bolt.circle.fill"].contains(peekIcon) { peekText = "" }
    } } }
  @Published var latestAlert: LiveItem?
  @Published var activities = [LiveItem]()
  var activity: LiveItem? { activities.first }
  var hudLevel: Int?
  var nextMeeting: EKEvent? {
    guard !hidden else { return nil }
    return events.first { !$0.isAllDay && (0...300).contains($0.startDate.timeIntervalSinceNow) }
  }
  var wing: CGFloat {
    if hidden { return 30 }
    if end != nil || remaining != total { return appearance.compactControls ? 84 : 58 }
    if alarm != nil && options.minimal { return 44 }
    if options.minimal { return 0 }
    if nextMeeting != nil { return 52 }
    if activity != nil { return appearance.compactControls ? 84 : 64 }
    if alarm != nil { return 44 }
    if !files.isEmpty || player != nil || remote != nil || !external.isEmpty { return 36 }
    return 0
  }
  @Published var battery = ""
  @Published var files = [URL]()
  var images = [String: NSImage]()
  var clipFiles = [String: URL]()
  @Published var richCopies = false {
    didSet { if !richCopies { clearHistory() } }
  }
  @Published var week = false
  @Published var history = [String]()
  @Published var capture = false {
    didSet {
      change = NSPasteboard.general.changeCount
      clearHistory()
    }
  }
  var change = 0
  @Published var remaining = 1500.0
  @Published var total = 1500.0
  @Published var end: Date? { didSet { configureSleep() } }
  @Published var player: AVAudioPlayer?
  @Published var queue = [URL]()
  @Published var index = 0
  @Published var volume: Float = 0.7
  @Published var error = ""
  @Published var events = [EKEvent]()
  @Published var calendarStatus = "Calendar is off"
  let calendar = EKEventStore()
  var calendarOn = false
  var present: (Page, Bool) -> Void = { _, _ in }
  var close: () -> Void = {}
  var choosing = false

  func tick() {
    if let latestAlert, latestAlert.until <= Date() { self.latestAlert = nil }
    if activities.contains(where: { $0.until <= Date() }) { activities.removeAll { $0.until <= Date() } }
    checkTimers()
    if let end {
      let seconds = max(0, ceil(end.timeIntervalSinceNow))
      if seconds != remaining { remaining = seconds }
      if remaining == 0 {
        self.end = nil
        NSSound.beep()
        present(.focus, true)
        celebrate()
      }
    }
    if ((expanded && page == .music && !hidden) || controller.lockPanel?.isVisible == true)
      && player?.isPlaying == true { objectWillChange.send() }
    guard capture else { return }
    let pb = NSPasteboard.general
    if capture && change != pb.changeCount {
      change = pb.changeCount
      let types = pb.types?.map { $0.rawValue } ?? []
      guard !hidden, !blockedClipboardSource(NSWorkspace.shared.frontmostApplication?.bundleIdentifier),
        !types.contains(where: {
          $0.contains("Concealed") || $0.contains("Transient") || $0.contains("AutoGenerated")
        })
      else { return }
      if richCopies, let file = pb.string(forType: .fileURL), let url = URL(string: file),
        url.isFileURL
      {
        let key = "File · " + UUID().uuidString
        clipFiles[key] = url
        record(key)
      } else if let s = pb.string(forType: .string), !s.isEmpty, s.utf8.count <= 65536 {
        record(s)
      } else if richCopies, let type = pb.availableType(from: [.png, .tiff]),
        let data = pb.data(forType: type), data.count <= 4_000_000,
        let image = NSImage(data: data), image.size.width * image.size.height <= 6_000_000
      {
        if images.count >= 6 {
          guard let oldest = history.last(where: { images[$0] != nil && !pins.contains($0) }) else {
            return
          }
          removeClip(oldest)
        }
        let key = "Image · " + UUID().uuidString
        images[key] = image
        record(key)
      }
    }
  }
  func record(_ s: String) {
    history.removeAll { $0 == s }
    history.insert(s, at: 0)
    dates[s] = Date()
    if history.count > 50, let key = history.last(where: { !pins.contains($0) }) { removeClip(key) }
  }
  func removeClip(_ key: String) {
    if previewClip == key { previewClip = nil }
    history.removeAll { $0 == key }
    dates[key] = nil
    images[key] = nil
    clipFiles[key] = nil
    pins.remove(key)
  }
  func refresh() {
    refreshPower()
    if expanded && page == .devices && !hidden { accessories = Accessory.connected() }
    guard calendarOn, !hidden, EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
      if !events.isEmpty { events = [] }
      return
    }
    let query = calendar.predicateForEvents(
      withStart: Date(), end: Date().addingTimeInterval(86400), calendars: nil)
    events = Array(
      calendar.events(matching: query).sorted { $0.startDate < $1.startDate }.prefix(8))
    if let next = events.first(where: { !$0.isAllDay && $0.startDate > Date() }),
      next.startDate.timeIntervalSinceNow < 300, next.startDate != lastMeeting
    {
      lastMeeting = next.startDate
      peek(next.title ?? "Meeting", "calendar")
    }
    calendarStatus = "No events in the next 24 hours"
  }
  func enableCalendar() {
    calendar.requestFullAccessToEvents { ok, _ in
      DispatchQueue.main.async {
        self.calendarOn = ok
        self.calendarStatus = "Calendar access denied"
        self.refresh()
      }
    }
  }
  func choose(audio: Bool) {
    choosing = true
    present(page, true)
    let panel = NSOpenPanel()
    panel.allowsMultipleSelection = true
    panel.canChooseDirectories = !audio
    if audio { panel.allowedContentTypes = [.audio] }
    if panel.runModal() == .OK {
      if audio {
        queue = panel.urls
        play(0)
      } else {
        add(panel.urls)
      }
    }
    choosing = false
  }
  @Published var removedFiles = [URL]()
  func removeFromShelf(_ urls: [URL]) {
    removedFiles = urls
    files.removeAll { urls.contains($0) }
  }
  func restoreShelf() {
    add(removedFiles)
    removedFiles = []
  }
  func add(_ urls: [URL]) {
    for url in urls where url.isFileURL && !files.contains(url) { files.append(url) }
  }
  func play(_ i: Int) {
    guard !queue.isEmpty else { return }
    defer { syncPlayer() }
    index = (i + queue.count) % queue.count
    resetRemote()
    player?.stop()
    artwork = nil
    artworkTint = .systemOrange
    player = nil
    do {
      let p = try AVAudioPlayer(contentsOf: queue[index])
      p.isMeteringEnabled = true
      let track = queue[index]
      Task { @MainActor in
        let asset = AVURLAsset(
          url: track, options: [AVURLAssetPreferPreciseDurationAndTimingKey: false])
        guard let metadata = try? await asset.load(.commonMetadata),
          let item = metadata.first(where: { $0.commonKey == .commonKeyArtwork }),
          let data = try? await item.load(.dataValue), data.count < 8_000_000,
          self.player === p, self.queue.indices.contains(self.index), self.queue[self.index] == track
        else { return }
        if let image = NSImage(data: data) {
          self.artwork = image
          self.artworkTint = image.averageColor
        }
      }
      p.delegate = self
      p.volume = volume
      player = p
      error = p.play() ? "" : "Playback unavailable"
      peek(track.deletingPathExtension().lastPathComponent, "music.note")
    } catch { self.error = "Cannot play this file" }
  }
  func audioPlayerDidFinishPlaying(_ p: AVAudioPlayer, successfully flag: Bool) {
    guard p === player else { return }
    defer { syncPlayer() }
    if index + 1 < queue.count {
      play(index + 1)
    } else {
      p.currentTime = 0
      objectWillChange.send()
    }
  }
}

func blockedClipboardSource(_ id: String?) -> Bool {
  guard let id = id?.lowercased() else { return false }
  return ["com.apple.passwords", "com.agilebits.", "com.1password.", "com.bitwarden.",
          "org.keepassxc.", "com.dashlane."].contains { id.hasPrefix($0) }
}
