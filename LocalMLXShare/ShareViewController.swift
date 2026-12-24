import SwiftUI
#if os(macOS)
import AppKit
typealias PlatformViewController = NSViewController
typealias PlatformHostingController = NSHostingController
#else
import UIKit
typealias PlatformViewController = UIViewController
typealias PlatformHostingController = UIHostingController
#endif

/// Keeps the shared text or link for the app. Nothing is sent or fetched from here.
final class ShareViewController: PlatformViewController {
    #if os(macOS)
    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 360, height: 240))
    }
    #endif

    override func viewDidLoad() {
        super.viewDidLoad()
        Task {
            let text = await sharedText()
            show(saved: save(text))
        }
    }

    private func save(_ text: String) -> Bool {
        guard !text.isEmpty else { return false }
        return (try? LocalMLXShareInbox.save(text)) != nil
    }

    private func sharedText() async -> String {
        let items = extensionContext?.inputItems as? [NSExtensionItem] ?? []
        var parts: [String] = []
        for provider in items.flatMap({ $0.attachments ?? [] }) {
            if provider.canLoadObject(ofClass: URL.self), let url = await load(URL.self, from: provider) {
                if !url.isFileURL { parts.append(url.absoluteString) }
            } else if provider.canLoadObject(ofClass: String.self),
                      let text = await load(String.self, from: provider) {
                parts.append(text)
            }
        }
        if parts.isEmpty {
            parts = items.compactMap { $0.attributedContentText?.string }
        }
        return parts.joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func load<T>(_ type: T.Type, from provider: NSItemProvider) async -> T?
    where T: _ObjectiveCBridgeable & Sendable, T._ObjectiveCType: NSItemProviderReading {
        await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: type) { value, _ in
                continuation.resume(returning: value)
            }
        }
    }

    private func show(saved: Bool) {
        let host = PlatformHostingController(rootView: ShareConfirmationView(saved: saved) { [weak self] in
            self?.extensionContext?.completeRequest(returningItems: nil)
        })
        addChild(host)
        host.view.frame = view.bounds
        #if os(macOS)
        host.view.autoresizingMask = [.width, .height]
        #else
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        #endif
        view.addSubview(host.view)
    }
}

private struct ShareConfirmationView: View {
    let saved: Bool
    let done: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: saved ? "checkmark.circle.fill" : "exclamationmark.circle")
                .font(.system(size: 44))
                .foregroundStyle(saved ? Color.green : Color.orange)
                .accessibilityHidden(true)
            Text(saved ? "Saved to Local MLX" : "Nothing to share")
                .font(.headline)
            Text(saved ? "Open Local MLX to ask about it." : "Share some text or a link.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Done", action: done)
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
