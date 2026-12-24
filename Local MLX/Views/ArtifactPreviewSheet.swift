import Observation
import SwiftUI
import UniformTypeIdentifiers
import WebKit

struct ArtifactPreviewSheet: View {
    let request: MarkdownArtifactPreviewRequest

    @Environment(\.dismiss) private var dismiss
    @State private var showSource = false
    @State private var copied = false
    @State private var exportDocument: ArtifactTextExportDocument?
    @State private var isExporterPresented = false
    @State private var exportError: String?

    private var renderedHTML: String {
        Self.wrapOfflineHTML(language: request.language, code: request.code)
    }

    private var exportFilename: String {
        switch request.language {
        case "svg": return "artifact.svg"
        case "mermaid": return "diagram.html"
        default: return "artifact.html"
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let exportError {
                    LocalMLXInlineNotice(
                        tone: .warning,
                        message: exportError,
                        onDismiss: { self.exportError = nil }
                    )
                    .padding(12)
                }

                if showSource {
                    ScrollView([.horizontal, .vertical]) {
                        Text(MarkdownSyntaxHighlighter.highlight(request.code, language: request.language == "mermaid" ? "yaml" : request.language))
                            .font(.system(.callout, design: .monospaced))
                            .textSelection(.enabled)
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    OfflineArtifactWebView(
                        htmlContent: renderedHTML,
                        allowsJavaScript: request.language.lowercased() != "svg"
                    )
                }

                Divider()

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        offlineShieldLabel
                        Spacer()
                        modePicker
                            .frame(maxWidth: 190)
                        actionButtons
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            offlineShieldLabel
                            Spacer()
                            modePicker
                                .frame(maxWidth: 190)
                        }
                        HStack(spacing: 8) {
                            actionButtons
                            Spacer(minLength: 0)
                        }
                    }
                }
                .padding(12)
                .background(.bar)
            }
            .localizedNavigationTitle("Artifact Preview")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .keyboardShortcut(.defaultAction)
                }
            }
            .fileExporter(
                isPresented: $isExporterPresented,
                document: exportDocument,
                contentType: request.language == "svg" ? .svg : .html,
                defaultFilename: exportFilename
            ) { result in
                if case .failure(let error) = result {
                    let nsError = error as NSError
                    if nsError.domain != NSCocoaErrorDomain || nsError.code != NSUserCancelledError {
                        exportError = error.localizedDescription
                    }
                }
                exportDocument = nil
            }
        }
        #if os(macOS)
        .frame(minWidth: 680, minHeight: 520)
        #endif
    }

    private var offlineShieldLabel: some View {
        Label("Offline sandboxed preview", systemImage: "lock.shield")
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    private var modePicker: some View {
        Picker("View mode", selection: $showSource) {
            Text("Preview").tag(false)
            Text("Source").tag(true)
        }
        .labelsHidden()
        .pickerStyle(.segmented)
    }

    @ViewBuilder
    private var actionButtons: some View {
        Button {
            LocalMLXClipboard.copy(request.code)
            copied = true
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.5))
                copied = false
            }
        } label: {
            Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
        }
        .localMLXGlassButton()
        .controlSize(.small)

        Button {
            exportError = nil
            let content = request.language == "svg" ? request.code : renderedHTML
            exportDocument = ArtifactTextExportDocument(text: content)
            isExporterPresented = true
        } label: {
            Label("Export", systemImage: "square.and.arrow.up")
        }
        .localMLXGlassButton()
        .controlSize(.small)
    }

    static let strictSVGCSP = #"<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; img-src data:; script-src 'none'; form-action 'none'; base-uri 'none'; frame-src 'none'; object-src 'none'; connect-src 'none';">"#
    static let strictHTMLCSP = #"<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; img-src data: blob:; font-src data:; form-action 'none'; base-uri 'none'; frame-src 'none'; object-src 'none'; connect-src 'none';">"#

    static func wrapOfflineHTML(language: String, code: String) -> String {
        let lower = language.lowercased()

        if lower == "svg" {
            let sanitizedSVG = stripSVGScripts(code)
            return """
            <!doctype html>
            <html>
            <head>
            <meta charset="utf-8">
            <meta name="viewport" content="width=device-width, initial-scale=1">
            \(strictSVGCSP)
            <style>
            :root { color-scheme: light dark; }
            body { margin: 0; padding: 24px; display: flex; align-items: center; justify-content: center; min-height: 100vh; box-sizing: border-box; font-family: -apple-system, BlinkMacSystemFont, sans-serif; }
            svg { max-width: 100%; max-height: 85vh; height: auto; }
            </style>
            </head>
            <body>
            \(sanitizedSVG)
            </body>
            </html>
            """
        }

        if lower == "mermaid" {
            let escaped = code
                .replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
            return """
            <!doctype html>
            <html>
            <head>
            <meta charset="utf-8">
            <meta name="viewport" content="width=device-width, initial-scale=1">
            \(strictHTMLCSP)
            <style>
            :root { color-scheme: light dark; }
            body { margin: 0; padding: 20px; font-family: -apple-system, BlinkMacSystemFont, sans-serif; line-height: 1.5; }
            .card { border: 1px solid rgba(128,128,128,0.28); border-radius: 14px; padding: 16px; background: rgba(128,128,128,0.06); }
            .badge { font-size: 11px; font-weight: 600; text-transform: uppercase; letter-spacing: 0.06em; opacity: 0.7; margin-bottom: 10px; }
            svg.graph { width: 100%; height: auto; display: block; margin-bottom: 14px; }
            pre { margin: 0; padding: 12px; border-radius: 10px; background: rgba(128,128,128,0.08); overflow-x: auto; font: 12px/1.5 ui-monospace, SFMono-Regular, monospace; }
            </style>
            </head>
            <body>
            <div class="card">
            <div class="badge">Mermaid (Offline Preview)</div>
            <svg id="diagram" class="graph"></svg>
            <pre id="src">\(escaped)</pre>
            </div>
            <script>
            (function(){
              function esc(s) {
                return String(s).replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;').replace(/"/g,'&quot;').replace(/'/g,'&#39;');
              }
              const raw = document.getElementById('src').textContent || '';
              const edges = [];
              const nodes = new Set();
              for (const line of raw.split(/\\r?\\n/)) {
                const m = line.match(/([A-Za-z0-9_]+)(?:\\[([^\\]]+)\\])?\\s*[-.=]+>+\\s*(?:\\|([^|]+)\\|\\s*)?([A-Za-z0-9_]+)(?:\\[([^\\]]+)\\])?/);
                if (m) {
                  const from = m[2] || m[1], to = m[5] || m[4], label = m[3] || '';
                  nodes.add(from); nodes.add(to);
                  edges.push({from, to, label});
                }
              }
              const svg = document.getElementById('diagram');
              if (edges.length === 0) { svg.style.display = 'none'; return; }
              const list = Array.from(nodes);
              const cols = Math.min(3, Math.max(1, list.length));
              const w = 720, rowH = 90, colW = w / cols;
              const h = Math.ceil(list.length / cols) * rowH + 30;
              svg.setAttribute('viewBox', `0 0 ${w} ${h}`);
              const pos = {};
              list.forEach((n, i) => {
                const col = i % cols, row = Math.floor(i / cols);
                pos[n] = { x: col * colW + colW / 2, y: row * rowH + 46 };
              });
              let inner = '<defs><marker id="arr" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="6" markerHeight="6" orient="auto-start-reverse"><path d="M 0 1 L 10 5 L 0 9 z" fill="currentColor" opacity="0.65"/></marker></defs>';
              for (const e of edges) {
                const a = pos[e.from], b = pos[e.to];
                inner += `<line x1="${a.x}" y1="${a.y}" x2="${b.x}" y2="${b.y}" stroke="currentColor" stroke-opacity="0.45" stroke-width="1.6" marker-end="url(#arr)"/>`;
              }
              for (const n of list) {
                const p = pos[n];
                const bw = Math.min(200, Math.max(96, n.length * 8 + 24));
                inner += `<rect x="${p.x - bw/2}" y="${p.y - 18}" width="${bw}" height="36" rx="10" fill="rgba(10,132,255,0.12)" stroke="rgba(10,132,255,0.55)" stroke-width="1.4"/>`;
                inner += `<text x="${p.x}" y="${p.y + 4}" text-anchor="middle" fill="currentColor" font-size="12" font-weight="600">${esc(n)}</text>`;
              }
              svg.innerHTML = inner;
            })();
            </script>
            </body>
            </html>
            """
        }

        return injectCSP(strictHTMLCSP, into: code)
    }

    static func injectCSP(_ cspMeta: String, into html: String) -> String {
        let stripped = html.replacingOccurrences(
            of: #"<meta\b[^>]*http-equiv\s*=\s*["']?refresh["']?[^>]*>"#,
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )

        if let headRange = stripped.range(of: #"<head(\s[^>]*)?>"#, options: [.regularExpression, .caseInsensitive]) {
            var result = stripped
            result.insert(contentsOf: "\n\(cspMeta)", at: headRange.upperBound)
            return result
        }

        if let htmlRange = stripped.range(of: #"<html(\s[^>]*)?>"#, options: [.regularExpression, .caseInsensitive]) {
            var result = stripped
            result.insert(contentsOf: "\n<head>\n\(cspMeta)\n</head>", at: htmlRange.upperBound)
            return result
        }

        return """
        <!doctype html>
        <html>
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        \(cspMeta)
        <style>
        :root { color-scheme: light dark; }
        body { margin: 0; padding: 20px; font-family: -apple-system, BlinkMacSystemFont, sans-serif; }
        </style>
        </head>
        <body>
        \(stripped)
        </body>
        </html>
        """
    }

    private static func stripSVGScripts(_ svg: String) -> String {
        svg
            .replacingOccurrences(
                of: #"<script\b[\s\S]*?</script>"#,
                with: "",
                options: [.regularExpression, .caseInsensitive]
            )
            .replacingOccurrences(
                of: #"<script\b[^>]*/>"#,
                with: "",
                options: [.regularExpression, .caseInsensitive]
            )
    }
}

@Observable
final class ArtifactTextExportDocument: WritableDocument {
    static let writableContentTypes: [UTType] = [.html, .svg, .plainText]

    var text: String

    init(text: String) {
        self.text = text
    }

    nonisolated func writer(configuration: sending WriteConfiguration) -> sending FileWrapperDocumentWriter<String> {
        FileWrapperDocumentWriter(configuration) { text, _ in
            FileWrapper(regularFileWithContents: Data(text.utf8))
        }
    }

    @MainActor
    func snapshot(contentType: UTType) async throws -> sending String {
        text
    }
}

#if os(macOS)
private struct OfflineArtifactWebView: NSViewRepresentable {
    let htmlContent: String
    let allowsJavaScript: Bool

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.defaultWebpagePreferences.allowsContentJavaScript = allowsJavaScript
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.loadHTMLString(htmlContent, baseURL: nil)
        context.coordinator.lastHTML = htmlContent
        context.coordinator.lastAllowsJavaScript = allowsJavaScript
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        if context.coordinator.lastAllowsJavaScript != allowsJavaScript {
            context.coordinator.lastAllowsJavaScript = allowsJavaScript
            webView.configuration.defaultWebpagePreferences.allowsContentJavaScript = allowsJavaScript
        }
        guard context.coordinator.lastHTML != htmlContent else { return }
        context.coordinator.lastHTML = htmlContent
        webView.loadHTMLString(htmlContent, baseURL: nil)
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var lastHTML = ""
        var lastAllowsJavaScript = true

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction
        ) async -> WKNavigationActionPolicy {
            let urlString = navigationAction.request.url?.absoluteString
            if navigationAction.navigationType == .other,
               urlString == nil || urlString == "about:blank" {
                return .allow
            }
            return .cancel
        }
    }
}
#else
private struct OfflineArtifactWebView: UIViewRepresentable {
    let htmlContent: String
    let allowsJavaScript: Bool

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.defaultWebpagePreferences.allowsContentJavaScript = allowsJavaScript
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.loadHTMLString(htmlContent, baseURL: nil)
        context.coordinator.lastHTML = htmlContent
        context.coordinator.lastAllowsJavaScript = allowsJavaScript
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        if context.coordinator.lastAllowsJavaScript != allowsJavaScript {
            context.coordinator.lastAllowsJavaScript = allowsJavaScript
            webView.configuration.defaultWebpagePreferences.allowsContentJavaScript = allowsJavaScript
        }
        guard context.coordinator.lastHTML != htmlContent else { return }
        context.coordinator.lastHTML = htmlContent
        webView.loadHTMLString(htmlContent, baseURL: nil)
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var lastHTML = ""
        var lastAllowsJavaScript = true

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction
        ) async -> WKNavigationActionPolicy {
            let urlString = navigationAction.request.url?.absoluteString
            if navigationAction.navigationType == .other,
               urlString == nil || urlString == "about:blank" {
                return .allow
            }
            return .cancel
        }
    }
}
#endif
