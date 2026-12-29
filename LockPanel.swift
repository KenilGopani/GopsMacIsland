import AppKit
import SwiftUI

final class LockPanel: NSPanel {


  init(m: Model) {

    super.init(
      contentRect: NSRect(x: 0, y: 0, width: 390, height: 150),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    isOpaque = false
    backgroundColor = .clear
    hasShadow = true
    ignoresMouseEvents = !m.interactiveLock
    hidesOnDeactivate = false
    canBecomeVisibleWithoutLogin = true
    level = .screenSaver
    collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
    let host = NSHostingView(rootView: LockCard(m: m))
    host.sizingOptions = []
    contentView = host
    refreshFrame()
  }

  func refreshFrame() {
    guard let screen = NSScreen.main else { return }
    let size = NSSize(width: 390, height: 150)
    setFrame(
      NSRect(
        x: screen.frame.midX - size.width / 2,
        y: screen.frame.minY + screen.frame.height * 0.23,
        width: size.width,
        height: size.height), display: true)
  }
}

private struct LockCard: View {
  @ObservedObject var m: Model
  let mint = Color(red: 0.36, green: 0.86, blue: 0.62)

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 12) {
        artwork.frame(width: 52, height: 52)
        VStack(alignment: .leading, spacing: 3) {
          Text(title).font(.headline).lineLimit(1)
          Text(subtitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
        }
        Spacer()
        if m.ringing {
          Image(systemName: "alarm.fill").foregroundStyle(.orange)
        } else if let player = m.player {
          Image(systemName: player.isPlaying ? "waveform" : "pause.fill")
            .foregroundStyle(mint).font(.title3)
        }
      }
      if !m.ringing, let player = m.player, player.duration > 0 {
        ProgressView(value: player.currentTime, total: player.duration).tint(mint)
      } else if !m.ringing, let track = m.remote, track.duration > 0 {
        ProgressView(value: track.elapsed, total: track.duration).tint(mint)
      } else if !m.ringing && m.remote == nil && m.end != nil {
        ProgressView(value: m.total - m.remaining, total: m.total).tint(mint)
      }
      if m.interactiveLock && !m.ringing && !m.hidden && (m.player != nil || m.remote != nil) {
        HStack(spacing: 32) {
          Button { control(.previous) } label: { Image(systemName: "backward.fill") }
          Button { control(.toggle) } label: { Image(systemName: "playpause.fill") }
          Button { control(.next) } label: { Image(systemName: "forward.fill") }
        }.buttonStyle(.plain).frame(maxWidth: .infinity)
      }
    }
    .padding(18)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(.white.opacity(0.2)))
    .foregroundStyle(.white)
    .preferredColorScheme(.dark)
  }

  func control(_ command: Transport) {
    guard m.lockCard, m.interactiveLock, !m.hidden, !m.ringing else { return }
    if let p = m.player {
      if command == .toggle {
        if p.isPlaying { p.pause() } else { p.play() }
        m.objectWillChange.send()
        m.syncPlayer()
      } else { m.play(m.index + (command == .next ? 1 : -1)) }
    } else if m.remote != nil { m.transport(command) }
  }

  var title: String {
    if m.ringing { return "Alarm" }
    if m.player != nil || m.remote != nil { return "Now Playing" }
    if m.end != nil { return "Focus session" }
    return "Alarm"
  }

  var subtitle: String {
    if m.ringing { return "Wake up" }
    if let remote = m.remote { return remote.playing ? "Playing" : "Paused" }
    if m.player == nil {
      if m.end != nil { return clockText(m.remaining) + " remaining" }
      return m.alarm?.formatted(date: .omitted, time: .shortened) ?? ""
    }
    return m.player?.isPlaying == true ? "Playing locally" : "Paused"
  }

  var artwork: some View {
    ZStack {
      Color.white.opacity(0.1)
      Image(systemName: m.ringing ? "alarm.fill" : (m.player != nil || m.remote != nil) ? "music.note" : m.end != nil ? "timer" : "alarm.fill")
    }.clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
  }
}
