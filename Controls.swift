// Adapted from Veylit Design.swift and Audio.swift. See Veylit-LICENSE.txt.
import SwiftUI
// MARK: - Transitions

extension AnyTransition {
    static var materialize: AnyTransition {
        .asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.985, anchor: .top)),
                    removal: .opacity.animation(.easeOut(duration: 0.08)))
    }
}
// MARK: - Slider

/// A capsule slider that thickens while hovered or dragged and tracks the
/// pointer 1:1. Used for the scrubber and the volume.
struct CapsuleSlider: View {
    var value: Double
    var tint: Color = .white
    var label: String
    var onChange: (Double) -> Void
    var onCommit: ((Double) -> Void)? = nil
    private final class Interaction: ObservableObject {
        @Published var position: Double?
        @Published var hovering = false
    }
    @StateObject private var interaction = Interaction()

    var body: some View {
        GeometryReader { geo in
            let shown = max(0, min(1, interaction.position ?? value))
            let active = interaction.hovering || interaction.position != nil
            let height: CGFloat = active ? 7 : 4
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.18))
                Capsule().fill(tint).frame(width: max(height, geo.size.width * shown))
            }
            .frame(height: height)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { g in
                    let v = max(0, min(1, g.location.x / max(1, geo.size.width)))
                    interaction.position = v; onChange(v)
                }
                .onEnded { g in
                    let v = max(0, min(1, g.location.x / max(1, geo.size.width)))
                    onCommit?(v); interaction.position = nil
                })
            .onHover { interaction.hovering = $0 }
            .animation(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.86), value: active)
        }
        .frame(height: 14)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue("\(Int((interaction.position ?? value) * 100)) percent")
        .accessibilityAdjustableAction { direction in
            let step = direction == .increment ? 0.05 : -0.05
            let v = max(0, min(1, value + step)); onChange(v); onCommit?(v)
        }
    }
}

// MARK: - Live waveform

/// Soft bars that move while audio plays, tinted with the artwork colour.
///
/// Built on Core Animation rather than a SwiftUI timeline: the looping motion
/// is handed to the system render server once, so the app itself does no
/// per-frame work while music plays (this took idle playback from ~9% CPU to ~0).
struct Waveform: NSViewRepresentable {
    var playing: Bool
    var color: Color
    var bars = 4

    func makeNSView(context: Context) -> WaveformLayerView { WaveformLayerView(bars: bars) }

    func updateNSView(_ view: WaveformLayerView, context: Context) {
        view.update(playing: playing && !context.environment.accessibilityReduceMotion, color: NSColor(color))
        view.setAccessibilityLabel(playing ? "Playing" : "Paused")
    }
}

final class WaveformLayerView: NSView {
    private var barLayers: [CALayer] = []
    private var animating = false
    private var color = NSColor.white

    init(bars: Int) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = false
        for _ in 0..<bars {
            let bar = CALayer()
            bar.backgroundColor = color.cgColor
            bar.transform = CATransform3DMakeScale(1, 0.3, 1)
            layer?.addSublayer(bar)
            barLayers.append(bar)
        }
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        let n = CGFloat(barLayers.count)
        let w = max(2, min(3, bounds.width / (n * 2)))
        let gap = (bounds.width - w * n) / max(1, n - 1)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        for (i, bar) in barLayers.enumerated() {
            bar.bounds = CGRect(x: 0, y: 0, width: w, height: bounds.height)
            bar.position = CGPoint(x: CGFloat(i) * (w + gap) + w / 2, y: bounds.midY)
            bar.cornerRadius = w / 2
        }
        CATransaction.commit()
    }

    func update(playing: Bool, color newColor: NSColor) {
        if newColor != color {
            color = newColor
            CATransaction.begin(); CATransaction.setAnimationDuration(0.4)
            barLayers.forEach { $0.backgroundColor = newColor.cgColor }
            CATransaction.commit()
        }
        guard playing != animating else { return }
        animating = playing
        let patterns: [[CGFloat]] = [[0.35, 1.0, 0.5, 0.85, 0.35], [0.6, 0.3, 0.95, 0.45, 0.6], [0.3, 0.75, 0.4, 1.0, 0.3], [0.8, 0.45, 0.7, 0.3, 0.8], [0.4, 0.9, 0.3, 0.6, 0.4]]
        for (i, bar) in barLayers.enumerated() {
            if playing {
                let a = CAKeyframeAnimation(keyPath: "transform.scale.y")
                a.values = patterns[i % patterns.count]
                a.keyTimes = [0, 0.25, 0.5, 0.75, 1]
                a.calculationMode = .cubic
                a.duration = 0.95 + Double(i) * 0.18
                a.repeatCount = .infinity
                a.beginTime = CACurrentMediaTime() - Double(i) * 0.21
                bar.add(a, forKey: "wave")
            } else {
                // Settle smoothly from wherever the bar is right now.
                let current = (bar.presentation()?.value(forKeyPath: "transform.scale.y") as? CGFloat) ?? 0.3
                bar.removeAnimation(forKey: "wave")
                let settle = CABasicAnimation(keyPath: "transform.scale.y")
                settle.fromValue = current; settle.toValue = 0.3
                settle.duration = 0.3; settle.timingFunction = CAMediaTimingFunction(name: .easeOut)
                bar.transform = CATransform3DMakeScale(1, 0.3, 1)
                bar.add(settle, forKey: "settle")
            }
        }
    }
}
import Foundation
import CoreAudio

struct AudioSnapshot: Equatable {
    var volume: Float = 0
    var supported = false
    var muted = false
    var muteSupported = false
    var name = "No output device"
    var effectiveVolume: Float { muted ? 0 : volume }
}

enum Audio {
    static func address(_ selector: AudioObjectPropertySelector, _ element: UInt32 = 0) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioDevicePropertyScopeOutput, mElement: element)
    }
    static func writable(_ device: AudioDeviceID, _ address: AudioObjectPropertyAddress) -> Bool {
        var address = address; var flag: DarwinBoolean = false
        return AudioObjectHasProperty(device, &address) && AudioObjectIsPropertySettable(device, &address, &flag) == noErr && flag.boolValue
    }
    static func defaultOutputDevice() -> AudioDeviceID? {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0)
        var id: AudioDeviceID = 0; var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id) == noErr, id != 0 else { return nil }
        return id
    }
    static func snapshot(_ device: AudioDeviceID?) -> AudioSnapshot {
        guard let device else { return AudioSnapshot() }
        var result = AudioSnapshot()
        var nameAddress = AudioObjectPropertyAddress(mSelector: kAudioObjectPropertyName, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0)
        var name: Unmanaged<CFString>?; var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        if AudioObjectGetPropertyData(device, &nameAddress, 0, nil, &size, &name) == noErr, let name { result.name = name.takeRetainedValue() as String }
        var levels: [Float] = []
        for element: UInt32 in [0, 1, 2] {
            var property = address(kAudioDevicePropertyVolumeScalar, element)
            var value: Float = 0; size = UInt32(MemoryLayout<Float>.size)
            if AudioObjectHasProperty(device, &property), AudioObjectGetPropertyData(device, &property, 0, nil, &size, &value) == noErr {
                levels.append(max(0, min(1, value)))
                result.supported = result.supported || writable(device, property)
                if element == 0 && result.supported { break }
            }
        }
        result.volume = levels.isEmpty ? 0 : levels.reduce(0, +) / Float(levels.count)
        for element: UInt32 in [0, 1, 2] {
            var property = address(kAudioDevicePropertyMute, element)
            var value: UInt32 = 0; size = UInt32(MemoryLayout<UInt32>.size)
            if AudioObjectHasProperty(device, &property), AudioObjectGetPropertyData(device, &property, 0, nil, &size, &value) == noErr {
                result.muted = result.muted || value != 0
                result.muteSupported = result.muteSupported || writable(device, property)
                if element == 0 && result.muteSupported { break }
            }
        }
        return result
    }
    static func volume(of device: AudioDeviceID) -> Float { snapshot(device).effectiveVolume }
    @discardableResult static func setVolume(_ requested: Float, on device: AudioDeviceID) -> Bool {
        guard requested.isFinite else { return false }
        var value = max(0, min(1, requested)); var success = false
        for element: UInt32 in [0, 1, 2] {
            var property = address(kAudioDevicePropertyVolumeScalar, element)
            guard writable(device, property) else { continue }
            let written = AudioObjectSetPropertyData(device, &property, 0, nil, UInt32(MemoryLayout<Float>.size), &value) == noErr
            success = success || written
            if element == 0 && written { break }
        }
        return success
    }
    @discardableResult static func setMuted(_ muted: Bool, on device: AudioDeviceID) -> Bool {
        var value: UInt32 = muted ? 1 : 0; var success = false
        for element: UInt32 in [0, 1, 2] {
            var property = address(kAudioDevicePropertyMute, element)
            guard writable(device, property) else { continue }
            let written = AudioObjectSetPropertyData(device, &property, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value) == noErr
            success = success || written
            if element == 0 && written { break }
        }
        return success
    }
}
