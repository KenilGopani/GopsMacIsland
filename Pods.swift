import SwiftUI
import IOBluetooth
import CoreBluetooth

// Battery selectors follow Veylit Devices.swift (see Veylit-LICENSE.txt).
struct Headset: Identifiable, Equatable {
  let id: String
  let name: String
  let connected: Bool
  let levels: [Int?]
  static func levels(_ read: (String) -> Int?) -> [Int?] {
    func valid(_ key: String) -> Int? {
      guard let value = read("batteryPercent" + key), (1...100).contains(value) else { return nil }
      return value
    }
    let parts = ["Left", "Right", "Case"].map(valid)
    return parts.contains(where: { $0 != nil }) ? parts : [valid("Single") ?? valid("Combined")]
  }
  static func list() -> [Headset] {
    let devices = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []
    return devices.compactMap { device -> Headset? in
      guard let id = device.addressString, let name = device.name,
        device.deviceClassMajor == 4 || name.localizedCaseInsensitiveContains("airpods") else { return nil }
      let active = device.isConnected()
      let readings = levels { key in
        guard active, device.responds(to: NSSelectorFromString(key)) else { return nil }
        return (device.value(forKey: key) as? NSNumber)?.intValue
      }
      return Headset(id: id, name: name, connected: active, levels: readings)
    }.sorted { $0.connected != $1.connected ? $0.connected : $0.name < $1.name }
  }
}

extension Model {
  func clearPods() {
    podGeneration = UUID()
    podPeek = nil
    headsets = []
    podStatus = ""
    podBusy = false
    if peekIcon == "airpodspro" || peekIcon == "headphones" { peekText = "" }
    if notice?.icon == "airpodspro" || notice?.icon == "headphones" { notice = nil }
  }
  func refreshPods() {
    guard bluetoothOn, !hidden, !podBusy else { return }
    guard CBManager.authorization != .denied && CBManager.authorization != .restricted else {
      clearPods()
      podStatus = "Bluetooth access unavailable. Check Privacy & Security."
      return
    }
    let generation = podGeneration
    podBusy = true
    DispatchQueue.global(qos: .utility).async {
      let devices = Headset.list()
      DispatchQueue.main.async {
        guard self.podGeneration == generation, !self.hidden, self.bluetoothOn else { return }
        self.podBusy = false
        if let new = devices.first(where: { device in
          device.connected && !self.headsets.contains { $0.id == device.id && $0.connected }
        }) {
          self.notify(new.name, "airpodspro", headset: new)
        } else if let old = self.headsets.first(where: { previous in
          previous.connected && !devices.contains { $0.id == previous.id && $0.connected }
        }) {
          self.notify(old.name + " disconnected", "headphones")
        }
        if self.headsets != devices { self.headsets = devices }
      }
    }
  }
  func connect(_ item: Headset) {
    guard bluetoothOn, !hidden, !podBusy, headsets.contains(item), !item.connected else { return }
    let generation = podGeneration
    podStatus = "Connecting…"
    podBusy = true
    DispatchQueue.global(qos: .userInitiated).async {
      let device = IOBluetoothDevice(addressString: item.id)
      let ok = device?.isPaired() == true && device?.openConnection() == kIOReturnSuccess
      DispatchQueue.main.async {
        guard self.podGeneration == generation, !self.hidden, self.bluetoothOn else { return }
        self.podBusy = false
        self.podStatus = ok ? "Connected. Select the output below." : "Couldn’t connect. Check Bluetooth Settings."
        self.refreshPods()
        self.outputs = SoundSystem.list()
      }
    }
  }
}

struct PodsCard: View {
  @ObservedObject var m: Model
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Toggle("Paired Bluetooth audio", isOn: $m.bluetoothOn).toggleStyle(.switch)
      if m.bluetoothOn || (controller.testing && !m.headsets.isEmpty) {
        if !m.podStatus.isEmpty { Text(m.podStatus).font(.caption) }
        else if m.headsets.isEmpty {
          Text(m.podBusy ? "Checking paired devices…" : "No paired audio devices available.").font(.caption)
        }
        ForEach(m.headsets) { device in
          HStack {
            Label(device.name, systemImage: device.name.lowercased().contains("airpods") ? "airpodspro" : "headphones")
              .lineLimit(1)
            Spacer()
            if device.connected {
              ForEach(device.levels.indices, id: \.self) { index in
                let level = device.levels[index]
                VStack(spacing: 3) {
                  ZStack {
                    Circle().stroke(.white.opacity(0.14), lineWidth: 3)
                    Circle().trim(from: 0, to: Double(level ?? 0) / 100)
                      .stroke((level ?? 100) < 20 ? Color.red : Color.mint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                      .rotationEffect(.degrees(-90))
                    Text(level.map { "\($0)%" } ?? "—").font(.caption2.monospacedDigit())
                  }.frame(width: 38, height: 38)
                  Text(device.levels.count == 1 ? "Battery" : ["Left", "Right", "Case"][index]).font(.caption2)
                }
              }
            } else {
              Button("Connect") { m.connect(device) }.disabled(m.podBusy).foregroundStyle(.mint)
            }
          }.padding(8).background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
        }
      }
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
}
