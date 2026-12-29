import ServiceManagement
import SwiftUI

final class LoginItem: ObservableObject {
  @Published private(set) var status = SMAppService.mainApp.status
  @Published private(set) var problem = ""
  var requested: Bool { status == .enabled || status == .requiresApproval }

  func refresh() {
    let next = SMAppService.mainApp.status
    if status != next { status = next; problem = "" }
  }

  func set(_ enabled: Bool) {
    refresh()
    guard enabled != requested else { return }
    problem = ""
    do {
      if enabled { try SMAppService.mainApp.register() }
      else { try SMAppService.mainApp.unregister() }
    } catch {
      problem = error.localizedDescription
    }
    status = SMAppService.mainApp.status
  }
}

struct StartupSettings: View {
  @StateObject private var login = LoginItem()
  @ObservedObject var m: Model
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Toggle("Launch at Login", isOn: Binding(get: { login.requested }, set: login.set))
        Spacer()
        Button("Login Items…") { SMAppService.openSystemSettingsLoginItems() }
          .foregroundStyle(.mint)
      }
      if login.status == .requiresApproval {
        Text("Allow GopsMacIsland in Login Items to finish setup.").font(.caption).foregroundStyle(.orange)
      } else if !login.problem.isEmpty {
        Text(login.problem).font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
      }
      Toggle("Smart notifications", isOn: $m.smartAlerts)
      if m.smartAlerts {
        Toggle("USB connections this session", isOn: $m.watchUSB)
        Text(m.usbUnavailable ? "USB events are unavailable on this Mac." :
          "Power alerts are automatic. For headphone alerts, enable paired Bluetooth audio in Devices.")
          .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      }
    }.toggleStyle(.switch)
      .onAppear { login.refresh() }
      .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didActivateApplicationNotification)) { _ in
        login.refresh()
      }
  }
}
