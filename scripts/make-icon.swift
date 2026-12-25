// Draws the app icon. Run `swift scripts/make-icon.swift` from the project folder after changing it.
import AppKit
import SwiftUI

struct Icon: View {
    /// Small sizes drop the details that would turn to mush.
    let isSmall: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 1, green: 0.80, blue: 0.46), Color(red: 0.96, green: 0.52, blue: 0.20)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: 824, height: 824)
                .shadow(color: .black.opacity(0.3), radius: 12, y: 10)
            trackpad
        }
        .frame(width: 1024, height: 1024)
    }

    private var trackpad: some View {
        HStack(spacing: 28) {
            if isSmall {
                Color.clear
            } else {
                VStack(spacing: 28) {
                    HStack(spacing: 22) { ForEach(0..<3, id: \.self) { _ in zone } }.frame(height: 88)
                    Color.clear
                    zone.frame(height: 72)
                }
            }
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 40, style: .continuous).fill(.white.opacity(0.16))
                RoundedRectangle(cornerRadius: 40, style: .continuous)
                    .fill(Color(red: 1, green: 0.72, blue: 0.36)).frame(height: 262)
                Circle().fill(.white).frame(width: isSmall ? 170 : 132)
                    .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
                    .offset(y: isSmall ? -177 : -196)
            }
            .frame(width: isSmall ? 170 : 128)
        }
        .padding(40)
        .frame(width: 640, height: 500)
        .background(RoundedRectangle(cornerRadius: 84, style: .continuous)
            .fill(LinearGradient(colors: [Color(white: 0.20), Color(white: 0.10)], startPoint: .top, endPoint: .bottom))
            .shadow(color: .black.opacity(0.35), radius: 26, y: 16))
    }

    private var zone: some View {
        RoundedRectangle(cornerRadius: 26, style: .continuous).fill(.white.opacity(0.16))
    }
}

@MainActor func writePNG(pixels: Int, to url: URL) throws {
    let renderer = ImageRenderer(content: Icon(isSmall: pixels <= 32))
    renderer.scale = CGFloat(pixels) / 1024
    try NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])!.write(to: url)
}

let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try MainActor.assumeIsolated {
        try writePNG(pixels: size, to: iconset.appendingPathComponent("icon_\(size)x\(size).png"))
        try writePNG(pixels: size * 2, to: iconset.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
    }
}
let iconutil = try Process.run(URL(fileURLWithPath: "/usr/bin/iconutil"),
                               arguments: ["-c", "icns", iconset.path, "-o", "Resources/AppIcon.icns"])
iconutil.waitUntilExit()
try FileManager.default.removeItem(at: iconset)
exit(iconutil.terminationStatus)
