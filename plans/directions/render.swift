// Renders every board to PNG and prints overflow warnings.
// Usage: swift render.swift <output folder>   (run from this folder)
import AppKit
import WebKit

final class Waiter: NSObject, WKNavigationDelegate {
    var done = false
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { done = true }
}

func spin(_ seconds: Double) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }

_ = NSApplication.shared
let folder = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
guard CommandLine.arguments.count > 1 else { print("usage: swift render.swift <output folder>"); exit(1) }
let output = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
var failed = false
let overflow = """
[...document.querySelectorAll('.mac,.phone')].map((f,i)=>{const bad=[...f.querySelectorAll('.col,.body,.wall')]
.filter(e=>e.scrollHeight>e.clientHeight+4).length;return bad?i+':'+bad:''}).filter(Boolean).join(' ')
"""

let chosen = Array(CommandLine.arguments.dropFirst(2))
for direction in chosen.isEmpty ? ["a", "b", "c", "d"] : chosen {
    for theme in ["light", "dark"] {
        for page in [1, 2] {
            let view = WKWebView(frame: NSRect(x: 0, y: 0, width: 2800, height: 1640))
            let window = NSWindow(contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.contentView = view
            let waiter = Waiter()
            view.navigationDelegate = waiter
            var url = URLComponents(url: folder.appendingPathComponent("index.html"), resolvingAgainstBaseURL: false)!
            url.query = "d=\(direction)&t=\(theme)&p=\(page)"
            view.loadFileURL(url.url!, allowingReadAccessTo: folder.appendingPathComponent("../..").standardizedFileURL)
            for _ in 0..<80 where !waiter.done { spin(0.1) }
            spin(0.8)
            var warnings = "?"
            view.evaluateJavaScript(overflow) { value, _ in warnings = value as? String ?? "script error" }
            spin(0.3)
            var image: NSImage?
            let configuration = WKSnapshotConfiguration()
            configuration.snapshotWidth = 1400
            view.takeSnapshot(with: configuration) { result, _ in image = result }
            for _ in 0..<80 where image == nil { spin(0.1) }
            let name = "\(direction)-\(theme)-\(page)"
            if let tiff = image?.tiffRepresentation,
               let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                try png.write(to: output.appendingPathComponent("\(name).png"))
            }
            if image == nil { failed = true }
            print(name, image == nil ? "NO IMAGE" : "ok", warnings.isEmpty ? "" : "clipped frames: \(warnings)")
        }
    }
}
exit(failed ? 1 : 0)
