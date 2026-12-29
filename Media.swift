import AVFoundation
import AppKit
import IOKit
import MediaPlayer
import QuickLookUI

extension NSImage {
  /// A tiny local sample used only to tint the waveform and glass surface.
  /// It never writes or exports artwork data.
  var averageColor: NSColor {
    guard let source = cgImage(forProposedRect: nil, context: nil, hints: nil) else {
      return .systemOrange
    }
    let rep = NSBitmapImageRep(cgImage: source)
    let x = max(0, rep.pixelsWide / 2)
    let y = max(0, rep.pixelsHigh / 2)
    guard let color = rep.colorAt(x: x, y: y) else { return .systemOrange }
    return color
  }
}

extension Model {
  func syncPlayer() {
    let info = MPNowPlayingInfoCenter.default()
    guard lockControls, let player else {
      if ownsSession {
        for (command, token) in commands { command.removeTarget(token) }
        commands.removeAll()
        info.nowPlayingInfo = nil
        info.playbackState = .stopped
        ownsSession = false
      }
      return
    }
    if !ownsSession {
      let controls = MPRemoteCommandCenter.shared()
      func handle(_ command: MPRemoteCommand, _ action: @escaping (Model) -> Void) {
        let token = command.addTarget { [weak self] _ in
          DispatchQueue.main.async {
            if let self, self.lockControls, self.player != nil {
              action(self)
              self.objectWillChange.send()
              self.syncPlayer()
            }
          }
          return .success
        }
        commands.append((command, token))
      }
      handle(controls.nextTrackCommand) { $0.play($0.index + 1) }
      handle(controls.previousTrackCommand) { $0.play($0.index - 1) }
      handle(controls.playCommand) { _ = $0.player?.play() }
      handle(controls.pauseCommand) { $0.player?.pause() }
      handle(controls.togglePlayPauseCommand) { model in
        if model.player?.isPlaying == true { model.player?.pause() } else { model.player?.play() }
      }
      ownsSession = true
    }
    info.nowPlayingInfo = [
      MPMediaItemPropertyTitle: "GopsMacIsland",
      MPMediaItemPropertyPlaybackDuration: player.duration,
      MPNowPlayingInfoPropertyElapsedPlaybackTime: player.currentTime,
      MPNowPlayingInfoPropertyPlaybackRate: player.isPlaying ? 1.0 : 0.0,
    ]
    info.playbackState = player.isPlaying ? .playing : .paused
  }
}

extension Controller {
  func preview(_ url: URL) {
    guard !m.hidden, url.isFileURL,
      let view = QLPreviewView(frame: NSRect(x: 0, y: 0, width: 530, height: 400), style: .normal)
    else { return }
    aux?.orderOut(nil)
    let win = Panel(
      contentRect: view.frame, styleMask: [.titled, .closable, .resizable], backing: .buffered,
      defer: false)
    win.isReleasedWhenClosed = false
    win.title = url.lastPathComponent
    win.level = .floating
    win.contentView = view
    view.previewItem = url as NSURL
    win.center()
    auxPage = nil
    aux = win
    win.makeKeyAndOrderFront(nil)
  }
}

struct Accessory: Identifiable, Equatable {
  let id: String
  let percent: Int
  static func connected() -> [Accessory] {
    var iterator: io_iterator_t = 0
    guard
      IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOHIDDevice"), &iterator)
        == KERN_SUCCESS
    else { return [] }
    defer { IOObjectRelease(iterator) }
    var found = [String: Int]()
    while true {
      let item = IOIteratorNext(iterator)
      if item == 0 { break }
      defer { IOObjectRelease(item) }
      func prop(_ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(item, key as CFString, kCFAllocatorDefault, 0)?
          .takeRetainedValue()
      }
      guard let level = prop("BatteryPercent") as? Int, (0...100).contains(level),
        let name = prop("Product") as? String
      else { continue }
      found[name] = level
    }
    return found.map { Accessory(id: $0.key, percent: $0.value) }.sorted { $0.id < $1.id }
  }
}
