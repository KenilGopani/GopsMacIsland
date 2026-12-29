import AppKit

enum FullScreenCheck {
  static func covers(_ frame: CGRect, display: CGRect, notch: CGFloat, nativeFullScreen: Bool = false) -> Bool {
    abs(frame.minX - display.minX) <= 2 && abs(frame.maxX - display.maxX) <= 2
      && abs(frame.maxY - display.maxY) <= 2
      && (abs(frame.minY - display.minY) <= 2 ||
          (nativeFullScreen && notch > 0 && abs(frame.minY - display.minY - notch) <= 2))
  }

  static func active(pid: pid_t, display: CGRect, notch: CGFloat, nativeFullScreen: Bool) -> Bool {
    guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
        kCGNullWindowID) as? [[String: Any]] else { return false }
    return windows.contains { info in
      guard info[kCGWindowOwnerPID as String] as? pid_t == pid,
        info[kCGWindowLayer as String] as? Int == 0,
        let bounds = info[kCGWindowBounds as String] as? [String: Any],
        let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { return false }
      return covers(frame, display: display, notch: notch, nativeFullScreen: nativeFullScreen)
    }
  }
}

extension Controller {
  func checkVisibility() {
    guard !CommandLine.arguments.contains("--self-test") else { return }
    guard m.appearance.autoHide, !m.guarded,
      let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier, pid != getpid()
    else {
      setSuppressed(m.appearance.autoHide && m.guarded)
      return
    }
    guard !checkingWindows else { return }
    checkingWindows = true
    let display = CGDisplayBounds(CGMainDisplayID())
    let notch = screen.safeAreaInsets.top
    // A maximized window can fill the entire area below the menu bar.
    let native = NSApp.currentSystemPresentationOptions.contains(.fullScreen)
    DispatchQueue.global(qos: .utility).async { [weak self] in
      let full = FullScreenCheck.active(pid: pid, display: display, notch: notch, nativeFullScreen: native)
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        self.checkingWindows = false
        guard self.m.appearance.autoHide, !self.m.guarded,
          NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
          CGDisplayBounds(CGMainDisplayID()) == display else { return }
        self.setSuppressed(full)
      }
    }
  }
  func setSuppressed(_ value: Bool) {
    guard suppressed != value, !m.choosing else { return }
    suppressed = value
    hoverTask?.cancel()
    floatingInside = nil
    if value {
      m.peekText = ""
      dismiss()
      panel.orderOut(nil)
    } else {
      overrideVisibility = false
      goal = .zero
      layout()
      trackFloatingPointer()
    }
  }
  func reveal() {
    if suppressed {
      overrideVisibility = true
      panel.orderFrontRegardless()
    }
  }
}
