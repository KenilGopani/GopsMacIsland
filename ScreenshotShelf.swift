import AppKit
import ImageIO
import SwiftUI

final class ScreenshotWatch {
  private var source: DispatchSourceFileSystemObject?
  private var task: DispatchWorkItem?
  private var generation = UUID()
  private var since = Date()
  private var seen = Set<URL>()
  private let worker = DispatchQueue(label: "local.gops.screenshots", qos: .utility)

  static func matches(_ url: URL) -> Bool {
    let name = url.lastPathComponent.lowercased()
    return ["png","jpg","jpeg","heic","tif","tiff"].contains(url.pathExtension.lowercased())
      && (name.hasPrefix("screenshot ") || name.hasPrefix("screen shot "))
  }
  static func candidates(in folder: URL, since: Date) throws -> [URL] {
    let keys: Set<URLResourceKey> = [.creationDateKey, .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]
    let urls = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil,
      options: [.skipsHiddenFiles])
    return urls.compactMap { url -> (URL, Date)? in
      guard matches(url), let info = try? url.resourceValues(forKeys: keys),
        info.isRegularFile == true, info.isSymbolicLink == false, (info.fileSize ?? 0) > 0,
        let date = info.creationDate, date >= since else { return nil }
      return (url, date)
    }.sorted { $0.1 < $1.1 }.suffix(12).map { $0.0 }
  }
  func stop() {
    generation = UUID()
    task?.cancel()
    task = nil
    source?.cancel()
    source = nil
    seen.removeAll()
  }
  func start(_ folder: URL, model: Model) {
    stop()
    since = Date()
    let fd = open(folder.path, O_EVTONLY | O_CLOEXEC)
    guard fd >= 0 else { model.stopWatching(error: "Folder unavailable"); return }
    let token = generation
    let watcher = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd,
      eventMask: [.write, .rename, .delete, .revoke], queue: .main)
    watcher.setCancelHandler { close(fd) }
    watcher.setEventHandler { [weak self, weak model] in
      guard let self, let model, self.generation == token, !model.hidden else { return }
      if self.source?.data.intersection([.delete, .rename, .revoke]).isEmpty != true {
        model.stopWatching(error: "Choose folder again")
        return
      }
      self.task?.cancel()
      let cutoff = self.since
      let work = DispatchWorkItem { [weak self, weak model] in
        let result = try? Self.candidates(in: folder, since: cutoff)
        DispatchQueue.main.async { [weak self, weak model] in
          guard let self, let model, self.generation == token, !model.hidden else { return }
          guard let result else { model.stopWatching(error: "Cannot read folder"); return }
          let fresh = result.filter { !self.seen.contains($0) }
          self.seen.formUnion(result)
          model.collectScreenshots(fresh)
        }
      }
      self.task = work
      self.worker.asyncAfter(deadline: .now() + 0.65, execute: work)
    }
    source = watcher
    watcher.resume()
  }
}

extension Model {
  func chooseScreenshotFolder() {
    guard !hidden else { return }
    choosing = true
    defer { choosing = false }
    let picker = NSOpenPanel()
    picker.canChooseDirectories = true
    picker.canChooseFiles = false
    picker.prompt = "Watch Folder"
    picker.message = "Add new Screenshot and Screen Shot images to Shelf until quit. Select your screenshot save folder."
    guard picker.runModal() == .OK, let url = picker.url, !hidden else { return }
    screenshotError = ""
    screenshotFolder = url
    watcher.start(url, model: self)
  }
  func stopWatching(error: String = "") {
    watcher.stop()
    screenshotFolder = nil
    screenshotError = error
  }
  func collectScreenshots(_ urls: [URL]) {
    guard !hidden, screenshotFolder != nil else { return }
    var added = false
    for url in urls where !files.contains(url) {
      screenshots.removeAll { $0 == url }
      screenshots.insert(url, at: 0)
      files.insert(url, at: 0)
      if screenshots.count > 12 {
        let old = screenshots.removeLast()
        files.removeAll { $0 == old }
      }
      added = true
    }
    if added { peek("Screenshot added to Shelf", "camera.viewfinder") }
  }
}

struct ScreenshotTile: View {
  let url: URL
  @StateObject private var thumbnail = Thumbnail()
  private final class Thumbnail: ObservableObject { @Published var image: NSImage? }
  var body: some View {
    Group {
      if let image = thumbnail.image {
        Image(nsImage: image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 4))
      } else { Image(systemName: "camera.viewfinder").font(.largeTitle) }
    }.frame(width: 76, height: 46).task(id: url) {
      let file = url
      let preview = await Task.detached(priority: .utility) { () -> CGImage? in
        guard let src = CGImageSourceCreateWithURL(file as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(src, 0, [
          kCGImageSourceCreateThumbnailFromImageAlways: true,
          kCGImageSourceCreateThumbnailWithTransform: true,
          kCGImageSourceThumbnailMaxPixelSize: 160
        ] as CFDictionary)
      }.value
      if let preview, !Task.isCancelled { thumbnail.image = NSImage(cgImage: preview, size: .zero) }
    }
  }
}
