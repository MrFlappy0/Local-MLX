// Renders the app icon from the avatar drawn in the app. Run tools/generate-app-icon.sh.
import AppKit
import SwiftUI

private struct IconArtwork: View {
    /// iOS icons are full bleed; macOS icons keep a transparent margin around a rounded tile.
    let isMac: Bool

    var body: some View {
        let tile: CGFloat = isMac ? 824 : 1024
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.13, green: 0.13, blue: 0.30), Color(red: 0.03, green: 0.05, blue: 0.11)],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [Color(red: 0.36, green: 0.42, blue: 1.0).opacity(0.55), .clear],
                center: .center,
                startRadius: 0,
                endRadius: tile * 0.52
            )
            LocalMLXAvatar(size: tile * 0.74)
                .shadow(color: .black.opacity(0.45), radius: tile * 0.04, y: tile * 0.03)
        }
        .frame(width: tile, height: tile)
        .clipShape(RoundedRectangle(cornerRadius: isMac ? tile * 0.225 : 0, style: .continuous))
        .frame(width: 1024, height: 1024)
    }
}

@main
struct GenerateAppIcon {
    @MainActor
    static func main() throws {
        let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let outputs: [(name: String, pixels: Int, isMac: Bool)] = [
            ("AppIcon-1024.png", 1024, false), ("AppIcon-Mac-1024.png", 1024, true),
            ("AppIcon-512.png", 512, true), ("AppIcon-256.png", 256, true), ("AppIcon-128.png", 128, true),
            ("AppIcon-64.png", 64, true), ("AppIcon-32.png", 32, true), ("AppIcon-16.png", 16, true)
        ]
        for output in outputs {
            let renderer = ImageRenderer(content: IconArtwork(isMac: output.isMac))
            renderer.scale = CGFloat(output.pixels) / 1024
            // The iOS icon must not carry an alpha channel.
            renderer.isOpaque = !output.isMac
            guard let image = renderer.cgImage,
                  let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
            else { throw CocoaError(.fileWriteUnknown) }
            try data.write(to: folder.appendingPathComponent(output.name))
        }
    }
}
