import SwiftUI

// MediaRemote is optional. Keep transport independent of metadata authorization.
enum Transport: Int32 { case toggle = 2, next = 4, previous = 5 }
enum SystemPlayer {
  typealias Send = @convention(c) (Int32, CFDictionary?) -> Bool
  typealias Info = @convention(c) (DispatchQueue, @escaping @convention(block) (CFDictionary?) -> Void) -> Void
  typealias Seek = @convention(c) (Double) -> Bool
  static let handle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY)
  static func symbol<T>(_ name: String, _ type: T.Type) -> T? {
    guard let handle, let address = dlsym(handle, name) else { return nil }
    return unsafeBitCast(address, to: type)
  }
  static let send = symbol("MRMediaRemoteSendCommand", Send.self)
  static let info = symbol("MRMediaRemoteGetNowPlayingInfo", Info.self)
  static let seek = symbol("MRMediaRemoteSetElapsedTime", Seek.self)
}

struct TrackInfo: Equatable {
  let title: String
  let artist: String
  let duration: Double
  let elapsed: Double
  let playing: Bool
  let art: Data?
  init?(_ fields: [String: Any]) {
    func value(_ name: String) -> Any? { fields["kMRMediaRemoteNowPlayingInfo" + name] }
    guard let name = value("Title") as? String, !name.isEmpty else { return nil }
    title = String(name.prefix(160))
    artist = String((value("Artist") as? String ?? "").prefix(160))
    let length = value("Duration") as? Double ?? 0
    duration = (0...604800).contains(length) ? length : 0
    let rate = value("PlaybackRate") as? Double ?? 0
    playing = rate > 0
    let age = -(value("Timestamp") as? Date ?? Date()).timeIntervalSinceNow
    let time = (value("ElapsedTime") as? Double ?? 0) + max(0, age) * rate
    elapsed = time.isFinite ? min(duration, max(0, time)) : 0
    let data = value("ArtworkData") as? Data
    art = (data?.count ?? 0) <= 4_000_000 ? data : nil
  }
}

extension Model {
  func resetRemote() {
    remoteToken = nil
    remote = nil
    remoteCover = nil
    remoteError = false
    external = ""
    source = ""
    artist = ""
    if peekIcon == "music.note" { peekText = "" }
  }

  func readRemote() {
    guard observeMusic, !hidden, player == nil, let read = SystemPlayer.info,
      remoteToken == nil else { return }
    let token = UUID()
    remoteToken = token
    read(.main) { [weak self] raw in
      guard let self, self.remoteToken == token else { return }
      self.remoteToken = nil
      guard self.observeMusic, !self.hidden, self.player == nil else { return }
      let track = TrackInfo(raw as? [String: Any] ?? [:])
      guard track != self.remote else { return }
      if track?.art != self.remote?.art {
        self.remoteCover = track?.art.flatMap { NSImage(data: $0) }
      }
      if let track, track.playing, track.title != self.remote?.title {
        self.peek(track.title, "music.note")
      }
      self.remote = track
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
      if self?.remoteToken == token { self?.remoteToken = nil }
    }
  }

  func transport(_ action: Transport, send: (Transport) -> Bool = {
    SystemPlayer.send?($0.rawValue, nil) ?? false
  }) {
    guard !hidden, player == nil else { return }
    remoteError = !send(action)
    readRemote()
  }
}

struct RemoteControls: View {
  @ObservedObject var m: Model
  var body: some View {
    VStack(spacing: 8) {
      if let track = m.remote, track.duration > 0, let seek = SystemPlayer.seek {
        HStack {
          Text(clockText(track.elapsed))
          CapsuleSlider(value: track.elapsed / track.duration, label: "System playback position",
            onChange: { _ in }, onCommit: { fraction in
              guard !m.hidden, m.observeMusic, m.player == nil, m.remote?.title == track.title else { return }
              m.remoteError = !seek(fraction * track.duration)
            })
          Text(clockText(track.duration))
        }.font(.caption.monospacedDigit())
      }
      HStack(spacing: 22) {
        SystemVolume(m: m).frame(width: 160)
        Spacer()
        Button { m.transport(.previous) } label: { Image(systemName: "backward.fill") }.help("Previous")
        Button { m.transport(.toggle) } label: {
          Image(systemName: m.remote.map { $0.playing ? "pause.fill" : "play.fill" } ?? "playpause.fill")
        }.help("Play or pause the active system player")
        Button { m.transport(.next) } label: { Image(systemName: "forward.fill") }.help("Next")
        Spacer()
        Button { m.page = .devices } label: { Image(systemName: "airplayaudio") }.help("Output")
      }.font(.title3)
      if m.remoteError || SystemPlayer.send == nil {
        Text("System playback unavailable. Open the player or Control Center.").font(.caption).foregroundStyle(.orange)
      }
    }
  }
}
