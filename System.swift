import AVFoundation
import CoreAudio
import CoreMediaIO
import EventKit
import SwiftUI

struct Output: Identifiable, Equatable {
  let id: AudioDeviceID
  let name: String
  var icon: String {
    let lower = name.lowercased()
    if lower.contains("airpods") { return "airpodspro" }
    if lower.contains("head") { return "headphones" }
    return "hifispeaker.fill"
  }
}
enum SoundSystem {
  static let system = AudioObjectID(kAudioObjectSystemObject)
  static func property(_ key: UInt32, output: Bool = false) -> AudioObjectPropertyAddress {
    .init(
      mSelector: key,
      mScope: output ? kAudioObjectPropertyScopeOutput : kAudioObjectPropertyScopeGlobal,
      mElement: 0)
  }
  static func read<T>(_ device: AudioObjectID, _ address: AudioObjectPropertyAddress, _ initial: T)
    -> T?
  {
    var value = initial
    var key = address
    var bytes = UInt32(MemoryLayout<T>.size)
    let result = withUnsafeMutableBytes(of: &value) {
      AudioObjectGetPropertyData(device, &key, 0, nil, &bytes, $0.baseAddress!)
    }
    return result == noErr ? value : nil
  }
  static var current: UInt32 {
    read(system, property(kAudioHardwarePropertyDefaultOutputDevice), UInt32(0)) ?? 0
  }
  static func select(_ id: UInt32) -> Bool {
    var key = property(kAudioHardwarePropertyDefaultOutputDevice)
    var value = id
    return AudioObjectSetPropertyData(system, &key, 0, nil, 4, &value) == noErr
  }
  static func list() -> [Output] {
    var key = property(kAudioHardwarePropertyDevices)
    var size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(system, &key, 0, nil, &size) == noErr, size > 0 else {
      return []
    }
    var ids = [UInt32](repeating: 0, count: Int(size) / 4)
    guard AudioObjectGetPropertyData(system, &key, 0, nil, &size, &ids) == noErr else { return [] }
    return ids.compactMap { device in
      var streams = property(kAudioDevicePropertyStreams, output: true)
      var bytes: UInt32 = 0
      guard AudioObjectGetPropertyDataSize(device, &streams, 0, nil, &bytes) == noErr, bytes > 0,
        let name = read(
          device, property(kAudioObjectPropertyName), Optional<Unmanaged<CFString>>.none) ?? nil
      else { return nil }
      return Output(id: device, name: name.takeRetainedValue() as String)
    }
  }
}

extension Model {
  func monitor() {
    let center = NSWorkspace.shared.notificationCenter
    center.addObserver(
      forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
    ) { [weak self] n in
      guard let self, self.trackApps, !self.hidden,
        let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
        app.activationPolicy == .regular, let url = app.bundleURL
      else { return }
      self.closed = Array(([url] + self.closed.filter { $0 != url }).prefix(10))
    }
    for name in ["com.apple.Music.playerInfo", "com.spotify.client.PlaybackStateChanged"] {
      DistributedNotificationCenter.default().addObserver(
        forName: .init(name), object: nil, queue: .main
      ) { [weak self] n in
        guard let self, self.observeMusic, !self.hidden, self.player == nil, self.remote == nil, let data = n.userInfo else { return }
        let bundle = name.hasPrefix("com.spotify") ? "com.spotify.client" : "com.apple.Music"
        guard data["Player State"] as? String == "Playing", let song = data["Name"] as? String
        else {
          if self.source == bundle { self.external = "" }
          return
        }
        self.source = bundle
        self.external = String(song.prefix(128))
        self.artist = String((data["Artist"] as? String ?? "").prefix(128))
        self.peek(self.external, "music.note")
      }
    }
    checkPrivacy()
  }
  func checkPrivacy() {
    var screens = [CGDirectDisplayID](repeating: 0, count: 32)
    var count: UInt32 = 0
    CGGetOnlineDisplayList(32, &screens, &count)
    let mirror = screens.prefix(Int(count)).contains { CGDisplayIsInMirrorSet($0) != 0 }
    let sharing = NSWorkspace.shared.runningApplications.contains {
      [
        "com.apple.screensharing.agent", "com.apple.ScreenSharingAgent",
        "com.apple.ScreenSharingSubscriber",
      ].contains($0.bundleIdentifier ?? "")
    }
    let active = mirror || sharing || (cameraPrivacy && cameraBusy())
    if active != guarded {
      guarded = active
      privacyChanged()
    }
  }
  func privacyChanged() {
    if hidden {
      watcher.stop()
      notice = nil
      usbIDs = nil
      podPeek = nil
      burst = nil
    } else if let folder = screenshotFolder { watcher.start(folder, model: self) }
    controller.updateLockCard()
    if hidden {
      previewClip = nil
      resetRemote()
      clearPods()
      tiles = []
      peekText = ""
      search = ""
      controller.aux?.orderOut(nil)
    }
    if capture { change = NSPasteboard.general.changeCount }
    refresh()
    controller.layout()
  }
  func pollSound() {
    let current = SoundSystem.current
    if current != output {
      output = current
      outputs = SoundSystem.list()
    }
    let snapshot = Audio.snapshot(current)
    if sound != snapshot { sound = snapshot }
    let value: Int? = Int((snapshot.effectiveVolume * 100).rounded())
    if let old = lastVolume, let value, value != old {
      peek("Volume  \(value)%", value == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
      hudLevel = value
    }
    lastVolume = value
  }
  func peek(_ text: String, _ icon: String) {
    guard !controller.suppressed, !hidden, !expanded, !options.minimal else { return }
    podPeek = nil
    hudLevel = nil
    peekIcon = icon
    peekText = text
    peekEnd = Date().addingTimeInterval(2.5)
    controller.layout()
  }
  func configureSleep() {
    if let token = awakeToken {
      ProcessInfo.processInfo.endActivity(token)
      awakeToken = nil
    }
    if keepAwake && end != nil {
      awakeToken = ProcessInfo.processInfo.beginActivity(
        options: .idleSystemSleepDisabled, reason: "Focus session")
    }
  }
  func checkTimers() {
    if let notice, notice.until <= Date() { self.notice = nil; controller.layout() }
    if let burst, Date().timeIntervalSince(burst) > 2 { self.burst = nil }
    if !peekText.isEmpty && Date() >= peekEnd {
      podPeek = nil
      peekText = ""
      controller.layout()
    }
    if let alarm, alarm <= Date() {
      self.alarm = nil
      ringing = true
      present(.today, true)
    }
    if ringing && Date() >= beepAt {
      NSSound.beep()
      beepAt = Date().addingTimeInterval(2)
    }
    if capture {
      let expired = dates.filter {
        !pins.contains($0.key) && Date().timeIntervalSince($0.value) > (week ? 604800 : 86400)
      }
      if !expired.isEmpty {
        for key in expired.keys { removeClip(key) }
      }
    }
  }
  func clearHistory() {
    previewClip = nil
    images.removeAll()
    clipFiles.removeAll()
    history.removeAll()
    pins.removeAll()
    dates.removeAll()
    search = ""
  }
  var ordered: [String] {
    let matches = history.filter {
      search.isEmpty
        || (clipFiles[$0]?.lastPathComponent ?? $0).localizedCaseInsensitiveContains(search)
    }
    return matches.filter { pins.contains($0) } + matches.filter { !pins.contains($0) }
  }
  func copyClip(_ s: String) {
    NSPasteboard.general.clearContents()
    if let file = clipFiles[s] {
      NSPasteboard.general.writeObjects([file as NSURL])
    } else if let image = images[s] {
      NSPasteboard.general.writeObjects([image])
    } else {
      NSPasteboard.general.setString(s, forType: .string)
    }
    change = NSPasteboard.general.changeCount
    controller.aux?.orderOut(nil)
    close()
  }
  func pin(_ s: String) {
    if pins.contains(s) { pins.remove(s) } else if pins.count < 49 { pins.insert(s) }
  }
  func meeting(_ event: EKEvent) -> URL? {
    let text = [event.url?.absoluteString, event.location, event.notes].compactMap { $0 }.joined(
      separator: " ")
    guard let finder = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
    else { return nil }
    for match in finder.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
      guard let url = match.url, url.scheme == "https", let host = url.host?.lowercased(),
        url.user == nil
      else { continue }
      if ["zoom.us", "meet.google.com", "teams.microsoft.com", "teams.live.com", "webex.com"]
        .contains(where: { host == $0 || host.hasSuffix("." + $0) })
      {
        return url
      }
    }
    return nil
  }
}

func cameraBusy() -> Bool {
  let system = CMIOObjectID(kCMIOObjectSystemObject)
  var address = CMIOObjectPropertyAddress(
    mSelector: UInt32(kCMIOHardwarePropertyDevices), mScope: UInt32(kCMIOObjectPropertyScopeGlobal),
    mElement: 0)
  var bytes: UInt32 = 0
  guard CMIOObjectGetPropertyDataSize(system, &address, 0, nil, &bytes) == noErr, bytes > 0 else {
    return false
  }
  var ids = [CMIOObjectID](repeating: 0, count: Int(bytes) / 4)
  var used: UInt32 = 0
  guard CMIOObjectGetPropertyData(system, &address, 0, nil, bytes, &used, &ids) == noErr else {
    return false
  }
  address.mSelector = UInt32(kCMIODevicePropertyDeviceIsRunningSomewhere)
  return ids.contains { id in
    var flag: UInt32 = 0
    return CMIOObjectGetPropertyData(id, &address, 0, nil, 4, &used, &flag) == noErr && flag != 0
  }
}

// Read-only brightness HUD. Unsupported displays simply return no value.
enum DisplayLevel {
  typealias Read = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
  static let read: Read? = {
    guard let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY),
      let symbol = dlsym(handle, "DisplayServicesGetBrightness") else { return nil }
    return unsafeBitCast(symbol, to: Read.self)
  }()
}

extension Model {
  func pollBrightness() {
    var level: Float = 0
    guard DisplayLevel.read?(CGMainDisplayID(), &level) == 0, (0...1).contains(level) else { return }
    let percent = Int((level * 100).rounded())
    defer { lastBrightness = percent }
    guard let lastBrightness, lastBrightness != percent, !expanded, !hidden else { return }
    peek("Brightness", "sun.max.fill")
    hudLevel = percent
  }
}
