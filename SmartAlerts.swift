import IOKit
import IOKit.ps
import SwiftUI

struct PowerSample: Equatable {
  let plugged: Bool
  let charging: Bool
  let percent: Int

  func message(after old: Self) -> String? {
    if plugged != old.plugged {
      return plugged ? (charging ? "Charging" : "Power connected") : "On battery"
    }
    if plugged && percent == 100 && old.percent < 100 { return "Fully charged" }
    if plugged && charging != old.charging { return charging ? "Charging" : "Charging paused" }
    if !plugged && [10, 20].contains(where: { percent <= $0 && old.percent > $0 }) {
      return "Low battery"
    }
    return nil
  }
}

enum USBDevices {
  // Compare transient registry IDs only. Never query product names or serial numbers.
  static func connected() -> Set<UInt64>? {
    var iterator: io_iterator_t = 0
    guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOUSBHostDevice"),
      &iterator) == KERN_SUCCESS else { return nil }
    defer { IOObjectRelease(iterator) }
    var result = Set<UInt64>()
    while true {
      let entry = IOIteratorNext(iterator)
      guard entry != 0 else { break }
      defer { IOObjectRelease(entry) }
      var id: UInt64 = 0
      if IORegistryEntryGetRegistryEntryID(entry, &id) == KERN_SUCCESS { result.insert(id) }
    }
    return result
  }
  static func change(from old: Set<UInt64>, to new: Set<UInt64>) -> String? {
    if old == new { return nil }
    if old.isSubset(of: new) { return "USB connected" }
    if new.isSubset(of: old) { return "USB disconnected" }
    return "USB devices changed"
  }
}

struct IslandNotice: Equatable {
  let text: String
  let icon: String
  let until: Date
}

extension Model {
  func notify(_ text: String, _ icon: String, headset: Headset? = nil) {
    guard smartAlerts, !hidden, !options.minimal else { return }
    if expanded {
      notice = IslandNotice(text: text, icon: icon, until: Date().addingTimeInterval(3))
      controller.layout()
    } else {
      peek(text, icon)
      podPeek = headset
      if headset != nil { peekEnd = Date().addingTimeInterval(3.5) }
    }
  }

  func clearNotice() {
    notice = nil
    if ["powerplug.fill", "battery.100", "airpodspro", "cable.connector", "headphones"].contains(peekIcon) {
      peekText = ""
      podPeek = nil
    }
    controller.layout()
  }

  func pollUSB() {
    guard watchUSB, smartAlerts, !hidden else { return }
    let current = USBDevices.connected()
    if usbUnavailable != (current == nil) { usbUnavailable = current == nil }
    if let old = usbIDs, let current, let text = USBDevices.change(from: old, to: current) {
      notify(text, "cable.connector")
    }
    usbIDs = current
  }

  func refreshPower() {
    guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
      let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return }
    for source in sources {
      guard let data = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
        data["Type"] as? String == "InternalBattery", let raw = data["Current Capacity"] as? Int else { continue }
      let capacity = max(1, data["Max Capacity"] as? Int ?? 100)
      let percent = min(100, max(0, raw * 100 / capacity))
      let charging = data["Is Charging"] as? Bool == true
      let plugged = charging || data["Power Source State"] as? String == "AC Power"
      let sample = PowerSample(plugged: plugged, charging: charging, percent: percent)
      guard sample != power else { return }
      battery = "\(percent)%" + (charging ? " ϟ" : "")
      if let power, let message = sample.message(after: power) {
        if smartAlerts && plugged && !power.plugged && !options.minimal { celebrate() }
        notify("\(message)  ·  \(percent)%", "battery.100")
      }
      power = sample
      return
    }
  }
}
