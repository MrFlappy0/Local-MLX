import SwiftUI
import WebKit

/// Renders model-written HTML without any network access, on top of the page's content security policy.
struct OfflineArtifactWebView {
    let htmlContent: String
    let allowsJavaScript: Bool

    func makeCoordinator() -> Coordinator { Coordinator() }

    fileprivate func makeWebView(coordinator: Coordinator) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = allowsJavaScript
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = coordinator
        update(webView, coordinator: coordinator)
        return webView
    }

    fileprivate func update(_ webView: WKWebView, coordinator: Coordinator) {
        guard coordinator.lastHTML != htmlContent || coordinator.lastAllowsJavaScript != allowsJavaScript else { return }
        coordinator.lastHTML = htmlContent
        coordinator.lastAllowsJavaScript = allowsJavaScript
        coordinator.load(htmlContent, allowsJavaScript: allowsJavaScript, in: webView)
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var lastHTML: String?
        var lastAllowsJavaScript = true
        private var isNetworkBlocked = false
        private var loading: Task<Void, Never>?

        private static let networkBlockList = """
        [{"trigger":{"url-filter":"^https?:"},"action":{"type":"block"}},
         {"trigger":{"url-filter":"^wss?:"},"action":{"type":"block"}},
         {"trigger":{"url-filter":"^ftps?:"},"action":{"type":"block"}}]
        """

        /// Loads only once the block list is in place.
        func load(_ html: String, allowsJavaScript: Bool, in webView: WKWebView) {
            loading?.cancel()
            loading = Task {
                if !isNetworkBlocked,
                   let rules = try? await WKContentRuleListStore.default()?.compileContentRuleList(
                       forIdentifier: "localMLX.offlineArtifacts",
                       encodedContentRuleList: Self.networkBlockList
                   ) {
                    webView.configuration.userContentController.add(rules)
                    isNetworkBlocked = true
                }
                guard !Task.isCancelled else { return }
                // Without the block list, scripts stay off.
                webView.configuration.defaultWebpagePreferences.allowsContentJavaScript = allowsJavaScript && isNetworkBlocked
                webView.loadHTMLString(html, baseURL: nil)
            }
        }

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

#if os(macOS)
extension OfflineArtifactWebView: NSViewRepresentable {
    func makeNSView(context: Context) -> WKWebView { makeWebView(coordinator: context.coordinator) }
    func updateNSView(_ webView: WKWebView, context: Context) { update(webView, coordinator: context.coordinator) }
}
#else
extension OfflineArtifactWebView: UIViewRepresentable {
    func makeUIView(context: Context) -> WKWebView { makeWebView(coordinator: context.coordinator) }
    func updateUIView(_ webView: WKWebView, context: Context) { update(webView, coordinator: context.coordinator) }
}
#endif
