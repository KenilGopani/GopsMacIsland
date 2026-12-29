import SwiftUI

struct LiveItem {
  let id: String
  let progress: Double?
  let ending: Bool
  let alert: Bool
  let title: String
  let detail: String
  let until: Date
  init?(url: URL, now: Date = Date()) {
    guard url.absoluteString.utf8.count <= 1600, url.scheme == "gopsmacisland",
      ["activity", "notify"].contains(url.host ?? ""),
      let fields = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
    else { return nil }
    func field(_ name: String, _ limit: Int) -> String {
      let value = fields.first { $0.name == name }?.value ?? ""
      return String(
        value.filter {
          !$0.isNewline
            && !$0.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) }
        }.prefix(limit)
      ).trimmingCharacters(in: .whitespaces)
    }
    alert = url.host == "notify"
    id = field("id", 64)
    ending = !alert && !id.isEmpty && field("end", 5) == "1"
    title = field("title", 64)
    guard ending || !title.isEmpty else { return nil }
    detail = field(alert ? "body" : "detail", 120)
    if let fraction = Double(field("progress", 24)), (0...1).contains(fraction) {
      progress = fraction
    } else { progress = nil }
    let minutes = min(1440, max(1, Int(field("minutes", 5)) ?? 30))
    until = now.addingTimeInterval(Double(minutes) * 60)
  }
}

extension Controller {
  func application(_ application: NSApplication, open urls: [URL]) {
    guard m.allowActivities, !m.hidden, let first = urls.first, let item = LiveItem(url: first)
    else { return }
    if item.ending {
      m.activities.removeAll { $0.id == item.id }
      return
    }
    if item.alert {
      m.latestAlert = item
      m.peek("Shortcut · " + item.title, "bell.fill")
      return
    }
    m.stack(item)
    m.peek("Activity · " + item.title, "bolt.circle.fill")
  }
  func progressIcon() -> NSImage {
    let value = 1 - m.remaining / m.total
    let icon = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { bounds in
      NSColor.black.withAlphaComponent(0.25).setStroke()
      let ring = NSBezierPath(ovalIn: bounds.insetBy(dx: 2, dy: 2))
      ring.lineWidth = 2.4
      ring.stroke()
      NSColor.black.setStroke()
      let arc = NSBezierPath()
      arc.appendArc(
        withCenter: NSPoint(x: 9, y: 9), radius: 7, startAngle: 90, endAngle: 90 - 360 * value,
        clockwise: true)
      arc.lineWidth = 2.4
      arc.lineCapStyle = .round
      arc.stroke()
      return true
    }
    icon.isTemplate = true
    return icon
  }
}

extension Model {
  var preferred: Page {
    if ringing { return .today }
    if !hidden
      && (activity != nil
        || events.contains(where: {
          !$0.isAllDay && (0...300).contains($0.startDate.timeIntervalSinceNow)
        }))
    {
      return .today
    }
    if end != nil { return .focus }
    if player?.isPlaying == true || remote?.playing == true || !external.isEmpty { return .music }
    return page
  }
}

extension Model {
  func stack(_ item: LiveItem) {
    guard !item.alert, !item.ending else { return }
    var list = activities
    if !item.id.isEmpty, let index = list.firstIndex(where: { $0.id == item.id }) {
      list[index] = item
    } else {
      list.insert(item, at: 0)
    }
    activities = Array(list.prefix(8))
  }
  func rotateActivity(backward: Bool) {
    guard activities.count > 1 else { return }
    var list = activities
    if backward { let last = list.removeLast(); list.insert(last, at: 0) }
    else { list.append(list.removeFirst()) }
    activities = list
    feedback()
  }
}
