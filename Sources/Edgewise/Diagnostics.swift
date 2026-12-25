import AppKit
import SwiftUI

/// Command-line helpers for bug reports and for the README picture.
enum Diagnostics {
    /// Prints what works on this Mac, without changing anything.
    static func printReport() {
        let trackpad = TrackpadReader.shared
        trackpad.restart()
        func describe(_ value: Double?) -> String { value.map { String(format: "%.2f", $0) } ?? "unavailable" }
        print("macOS:         \(ProcessInfo.processInfo.operatingSystemVersionString)")
        print("Trackpads:     \(trackpad.deviceCount)")
        print("Volume:        \(describe(Volume.level))\(Volume.isMuted ? " (muted)" : "")")
        print("Brightness:    \(describe(Brightness.level))")
        print("Accessibility: \(AXIsProcessTrusted() ? "granted" : "not granted")")
        trackpad.stop()
    }

    @MainActor static func renderMap(to path: String) throws {
        let model = MapModel()
        model.isVisible = true
        model.activeZone = .volume
        model.volume = 0.62
        model.brightness = 0.45
        let renderer = ImageRenderer(content: MapView(model: model).overlay {
            Circle().fill(.white.opacity(0.35))
                .overlay(Circle().stroke(.white.opacity(0.8), lineWidth: 1.5))
                .frame(width: 24, height: 24)
                .offset(x: MapView.size.width * 0.415, y: -MapView.size.height * 0.05)
        })
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try png.write(to: URL(fileURLWithPath: path))
    }
}
