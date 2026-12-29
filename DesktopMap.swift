// Adapted from Veylit Spaces.swift and SpaceMap.swift. See Veylit-LICENSE.txt.
import SwiftUI
// The desktops behind the Spaces tab, worked out from what macOS reports.
// Nothing here touches the system, so all of it can be tested.

import Foundation

struct Desktop: Identifiable, Equatable {
    /// macOS's own number for this space. It stays the same when desktops are reordered.
    let id: Int
    /// 1 for "Desktop 1" in Mission Control, counting across displays.
    let number: Int
    let current: Bool
}

enum SpaceMap {
    /// Two rows of four is as many as stay readable in the island.
    static let limit = 8

    /// The desktops on one display. Full-screen apps have spaces too, but they aren't desktops.
    /// `display` is the display's UUID. When displays share one set of spaces macOS calls it "Main",
    /// so a UUID it doesn't list means the first set.
    static func desktops(_ displays: [[String: Any]], display: String?) -> [Desktop] {
        var number = 0
        var sets: [(name: String?, desktops: [Desktop])] = []
        for d in displays {
            let current = (d["Current Space"] as? [String: Any])?["ManagedSpaceID"] as? Int
            var found: [Desktop] = []
            for space in d["Spaces"] as? [[String: Any]] ?? [] {
                guard (space["type"] as? Int ?? 0) == 0, let id = space["ManagedSpaceID"] as? Int else { continue }
                number += 1
                found.append(Desktop(id: id, number: number, current: id == current))
            }
            sets.append((d["Display Identifier"] as? String, found))
        }
        let match = sets.first { $0.name != nil && $0.name == display } ?? sets.first
        return Array((match?.desktops ?? []).prefix(limit))
    }

    /// Always two rows, so four desktops make a square: 1 2 over 3 4.
    static func columns(_ count: Int) -> Int { max(2, (min(count, limit) + 1) / 2) }

    /// Where a window sits on its display, as fractions of it, cut off at the edges. nil when hardly any of it shows.
    static func outline(_ window: CGRect, on display: CGRect) -> CGRect? {
        guard display.width > 0, display.height > 0 else { return nil }
        let seen = window.intersection(display)
        guard !seen.isNull, seen.width >= 40, seen.height >= 40 else { return nil }
        return CGRect(x: (seen.minX - display.minX) / display.width, y: (seen.minY - display.minY) / display.height,
                      width: seen.width / display.width, height: seen.height / display.height)
    }


}


private struct SpaceWindow: Equatable, Sendable { let id: Int, pid: pid_t, frame: CGRect, onScreen: Bool }

private struct SkyLight: @unchecked Sendable {
    typealias Connection = @convention(c) () -> Int32
    typealias Displays = @convention(c) (Int32) -> Unmanaged<CFArray>?
    typealias Where = @convention(c) (Int32, Int32, CFArray) -> Unmanaged<CFArray>?
    typealias DisplayUUID = @convention(c) (UInt32) -> Unmanaged<CFUUID>?

    static let shared = SkyLight()
    private let connection: Int32
    private let displays: Displays
    private let spacesOf: Where

    private init?() {
        guard let h = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight", RTLD_NOW | RTLD_LOCAL),
              let c = dlsym(h, "SLSMainConnectionID"), let d = dlsym(h, "SLSCopyManagedDisplaySpaces"),
              let w = dlsym(h, "SLSCopySpacesForWindows") else { return nil }
        connection = unsafeBitCast(c, to: Connection.self)()
        displays = unsafeBitCast(d, to: Displays.self)
        spacesOf = unsafeBitCast(w, to: Where.self)
    }

    func desktops(on display: String?) -> [Desktop] {
        guard let raw = displays(connection)?.takeRetainedValue(), let all = (raw as NSArray) as? [[String: Any]] else { return [] }
        return SpaceMap.desktops(all, display: display)
    }

    /// The app windows on each desktop, front-most first.
    func windows(on ids: Set<Int>) -> [Int: [SpaceWindow]] {
        guard let list = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return [:] }
        let me = getpid()
        var found: [Int: [SpaceWindow]] = [:]
        for w in list {
            guard (w[kCGWindowLayer as String] as? Int) == 0, (w[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let pid = w[kCGWindowOwnerPID as String] as? pid_t, pid != me,
                  let window = w[kCGWindowNumber as String] as? Int,
                  let box = w[kCGWindowBounds as String] as? [String: Any],
                  let frame = CGRect(dictionaryRepresentation: box as CFDictionary),
                  // Apps keep tiny helper windows around that nobody sees.
                  frame.width > 80, frame.height > 60,
                  let raw = spacesOf(connection, 7, [window] as CFArray)?.takeRetainedValue(),
                  let spaces = (raw as NSArray) as? [Int] else { continue }
            let one = SpaceWindow(id: window, pid: pid, frame: frame, onScreen: (w[kCGWindowIsOnscreen as String] as? Bool) ?? false)
            for s in spaces where ids.contains(s) { found[s, default: []].append(one) }
        }
        return found
    }

    static func uuid(of display: UInt32) -> String? {
        guard let sym = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGDisplayCreateUUIDFromDisplayID"),   // -2 is RTLD_DEFAULT
              let id = unsafeBitCast(sym, to: DisplayUUID.self)(display)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, id) as String?
    }
}


struct DesktopTile: Identifiable {
  let desktop: Desktop
  var id: Int { desktop.id }
  let windows: [Outline]
  struct Outline: Identifiable {
    let id: Int
    let frame: CGRect
    let pid: pid_t
  }
}

extension Model {
  func scanDesktops() {
    guard mapOn, !hidden, expanded, page == .desktops, let sky = SkyLight.shared else {
      tiles = []
      return
    }
    let display = CGMainDisplayID()
    let bounds = CGDisplayBounds(display)
    let spaces = sky.desktops(on: SkyLight.uuid(of: display))
    let windows = sky.windows(on: Set(spaces.map(\.id)))
    tiles = spaces.map { space in
      DesktopTile(desktop: space, windows: (windows[space.id] ?? []).compactMap { w in
        guard let frame = SpaceMap.outline(w.frame, on: bounds) else { return nil }
        return DesktopTile.Outline(id: w.id, frame: frame, pid: w.pid)
      })
    }
  }
}

struct DesktopGrid: View {
  @ObservedObject var m: Model
  var body: some View {
    if m.tiles.isEmpty {
      Text("Desktop layout unavailable. Use Mission Control.").foregroundStyle(.secondary)
    } else {
      LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: SpaceMap.columns(m.tiles.count))) {
        ForEach(m.tiles) { tile in
          VStack(spacing: 4) {
            GeometryReader { geo in
              ZStack(alignment: .topLeading) {
                Color.white.opacity(0.08)
                ForEach(tile.windows.reversed()) { window in
                  let rect = window.frame
                  Button {
                    guard !m.hidden, let app = NSRunningApplication(processIdentifier: window.pid) else { return }
                    if app.activate() { m.close() }
                  } label: {
                    RoundedRectangle(cornerRadius: 4).fill(.gray.opacity(0.75))
                      .overlay {
                        if let icon = NSRunningApplication(processIdentifier: window.pid)?.icon {
                          Image(nsImage: icon).resizable().scaledToFit().frame(maxWidth: 20, maxHeight: 20)
                        }
                      }
                  }.frame(width: geo.size.width * rect.width, height: geo.size.height * rect.height)
                    .offset(x: geo.size.width * rect.minX, y: geo.size.height * rect.minY)
                    .help("Activate app")
                }
              }
            }.frame(height: 52).clipShape(RoundedRectangle(cornerRadius: 7))
              .overlay(RoundedRectangle(cornerRadius: 7).stroke(tile.desktop.current ? Color.mint : .clear))
            Text("Desktop \(tile.desktop.number)").font(.caption)
          }
        }
      }
    }
  }
}
