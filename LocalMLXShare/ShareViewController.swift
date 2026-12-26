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
            show(text)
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

    private func show(_ text: String) {
        let view = ShareChoiceView(
            hasText: !text.isEmpty,
            save: { [weak self] action in
                self?.save(action?.prompt(for: text) ?? text) ?? false
            },
            done: { [weak self] in
                self?.extensionContext?.completeRequest(returningItems: nil)
            }
        )
        let host = PlatformHostingController(rootView: view)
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

/// Asks what to do with the shared text, then says where to find it.
private struct ShareChoiceView: View {
    let hasText: Bool
    let save: (QuickTextAction?) -> Bool
    let done: () -> Void

    @State private var saved: Bool?

    var body: some View {
        VStack(spacing: 12) {
            if hasText, saved == nil {
                Text("What should Local MLX do?")
                    .font(.headline)
                ForEach(QuickTextAction.allCases) { action in
                    Button { saved = save(action) } label: {
                        Label(action.title, systemImage: action.symbol).frame(maxWidth: .infinity)
                    }
                }
                Button { saved = save(nil) } label: {
                    Label("Ask a Question", systemImage: "questionmark.bubble").frame(maxWidth: .infinity)
                }
                Button("Cancel", role: .cancel, action: done)
                    .buttonStyle(.borderless)
            } else {
                Image(systemName: saved == true ? "checkmark.circle.fill" : "exclamationmark.circle")
                    .font(.system(size: 44))
                    .foregroundStyle(saved == true ? Color.green : Color.orange)
                    .accessibilityHidden(true)
                Text(saved == true ? "Saved to Local MLX" : "Nothing to share")
                    .font(.headline)
                Text(saved == true ? "Open Local MLX to send it." : "Share some text or a link.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Done", action: done)
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
            }
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
