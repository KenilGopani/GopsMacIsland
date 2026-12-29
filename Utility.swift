import SwiftUI

struct Utility: View {
  @ObservedObject var m: Model
  let page: Page
  @AppStorage("localNote") var text = ""
  @FocusState var focused: Bool
  var body: some View {
    if m.hidden {
      Label("Privacy is on", systemImage: "lock.fill")
    } else if page == .note {
      VStack {
        HStack {
          Text("Quick note").bold()
          Spacer()
          Text("Text saved locally").foregroundStyle(.secondary)
          Button(m.noteImage == nil ? "Paste image" : "Remove image") {
            if m.noteImage == nil { m.pasteNoteImage() } else { m.noteImage = nil }
          }
          Button("Clear") { text = ""; m.noteImage = nil }
        }
        if let image = m.noteImage {
          Image(nsImage: image).resizable().scaledToFit().frame(maxHeight: 90)
            .help("Image stays in memory until removed or quit")
        }
        if m.imageError { Text("Copy a PNG or TIFF image up to 4 MB and 6 MP.").font(.caption) }
        TextEditor(text: $text).scrollContentBackground(.hidden).padding(8).background(
          .white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12)
        ).focused($focused)
      }.onAppear { focused = true }
    } else {
      VStack {
        HStack {
          Toggle("Record", isOn: $m.capture).toggleStyle(.switch)
          TextField("Search", text: $m.search).focused($focused).onSubmit {
            if let s = m.ordered.first { m.copyClip(s) }
          }
          Button("Clear") { m.clearHistory() }
        }
        if m.capture {
          HStack {
            Toggle("Images and files", isOn: $m.richCopies)
            Spacer()
            Toggle("Keep 7 days", isOn: $m.week)
          }.font(.caption)
        }
        if m.history.isEmpty {
          Text(
            m.capture
              ? "New copies stay here for a day or until quit."
              : "Off by default. Copied text can include secrets."
          ).foregroundStyle(.secondary).padding()
          Spacer()
        } else {
          ScrollView {
            LazyVStack(spacing: 5) {
              ForEach(m.ordered, id: \.self) { s in
                HStack {
                  Button {
                    m.copyClip(s)
                  } label: {
                    HStack {
                      if let image = m.images[s] {
                        Image(nsImage: image).resizable().scaledToFit().frame(width: 62, height: 42)
                      }
                      Text(m.clipFiles[s]?.lastPathComponent ?? (m.images[s] != nil ? "Image" : s))
                        .lineLimit(2)
                    }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                  }.help(
                    m.clipFiles[s]?.lastPathComponent
                      ?? (m.images[s] == nil ? String(s.prefix(1024)) : "Copy image"))
                  Button {
                    m.previewClip = s
                  } label: { Image(systemName: "eye") }
                  .help("Preview locally")
                  .popover(isPresented: Binding(get: { !m.hidden && m.previewClip == s },
                    set: { if !$0 { m.previewClip = nil } })) {
                    if !m.hidden && m.history.contains(s) {
                      ScrollView {
                        if let image = m.images[s] {
                          Image(nsImage: image).resizable().scaledToFit()
                        } else if let url = m.clipFiles[s] {
                          Text(url.lastPathComponent)
                          Button("Quick Look") { m.previewClip = nil; controller.preview(url) }
                        } else {
                          if let color = clipColor(s) {
                            RoundedRectangle(cornerRadius: 12).fill(color).frame(height: 90)
                          }
                          Text(verbatim: s).textSelection(.enabled)
                        }
                      }.padding().frame(width: 320, height: 200)
                    }
                  }
                  Button {
                    m.pin(s)
                  } label: {
                    Image(systemName: m.pins.contains(s) ? "pin.fill" : "pin")
                  }
                  Button {
                    m.removeClip(s)
                  } label: {
                    Image(systemName: "xmark")
                  }
                }.padding(8).background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 9))
                  .buttonStyle(.plain)
              }
            }
          }
          Button("Pin first result") { if let s = m.ordered.first { m.pin(s) } }.keyboardShortcut(
            "p"
          ).font(.caption)
        }
      }.onAppear { focused = true }
    }
  }
}

func clipColor(_ text: String) -> Color? {
  guard text.count == 7, text.first == "#", text.dropFirst().allSatisfy({ $0.isHexDigit }),
    let rgb = Int(text.dropFirst(), radix: 16) else { return nil }
  return Color(red: Double(rgb >> 16) / 255, green: Double((rgb >> 8) & 255) / 255,
               blue: Double(rgb & 255) / 255)
}

extension Model {
  func pasteNoteImage() {
    guard !hidden else { return }
    let board = NSPasteboard.general
    guard let type = board.availableType(from: [.png, .tiff]),
      let data = board.data(forType: type), data.count <= 4_000_000,
      let image = NSImage(data: data), image.representations.allSatisfy({
        $0.pixelsHigh > 0 && $0.pixelsWide <= 6_000_000 / $0.pixelsHigh
      }) else { imageError = true; return }
    noteImage = image
    imageError = false
  }
}
