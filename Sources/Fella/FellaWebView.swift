import Foundation
import SafariServices
import SwiftUI
import UIKit
import WebKit

struct ExternalURLItem: Identifiable, Equatable {
    let id = UUID()
    let url: URL
}

struct WebDialogRequest: Identifiable {
    enum Kind {
        case alert(message: String, completion: @MainActor () -> Void)
        case confirm(message: String, completion: @MainActor (Bool) -> Void)
        case prompt(message: String, defaultText: String, completion: @MainActor (String?) -> Void)
    }

    let id = UUID()
    let kind: Kind
}

@MainActor
final class WebViewModel: ObservableObject {
    @Published var hasFinishedInitialLoad = false
    @Published var isLoading = false
    @Published var loadErrorMessage: String?
    @Published var externalURL: ExternalURLItem?
    @Published var activeDialog: WebDialogRequest?

    weak var webView: WKWebView?
    private var loadedBaseURLString: String?

    func load(url: URL, force: Bool = false) {
        guard let webView else { return }
        if !force, loadedBaseURLString == url.absoluteString, hasFinishedInitialLoad {
            return
        }
        loadedBaseURLString = url.absoluteString
        loadErrorMessage = nil
        webView.load(URLRequest(url: url))
    }

    func navigateToPath(_ path: String, baseURL: URL) {
        let normalized = path.hasPrefix("/") ? path : "/\(path)"
        guard let target = URL(string: normalized, relativeTo: baseURL)?.absoluteURL else { return }
        loadErrorMessage = nil
        webView?.load(URLRequest(url: target))
    }

    func reload(baseURL: URL) {
        loadErrorMessage = nil
        if webView?.url != nil {
            webView?.reload()
        } else {
            load(url: baseURL, force: true)
        }
    }

    func clearCacheKeepingSession(baseURL: URL) async {
        let types: Set<String> = [
            WKWebsiteDataTypeDiskCache,
            WKWebsiteDataTypeMemoryCache,
            WKWebsiteDataTypeOfflineWebApplicationCache,
            WKWebsiteDataTypeFetchCache,
            WKWebsiteDataTypeServiceWorkerRegistrations,
        ]
        let store = WKWebsiteDataStore.default()
        let records = await store.dataRecords(ofTypes: types)
        await store.removeData(ofTypes: types, for: records)
        load(url: baseURL, force: true)
    }

    func resetAllSiteData(baseURL: URL) async {
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        let store = WKWebsiteDataStore.default()
        let records = await store.dataRecords(ofTypes: types)
        await store.removeData(ofTypes: types, for: records)
        hasFinishedInitialLoad = false
        load(url: baseURL, force: true)
    }
}

struct FellaWebView: UIViewRepresentable {
    @ObservedObject var model: WebViewModel
    @ObservedObject var settings: AppSettings

    func makeCoordinator() -> Coordinator {
        Coordinator(model: model, settings: settings)
    }

    func makeUIView(context: Context) -> WKWebView {
        let controller = WKUserContentController()
        controller.addUserScript(NativeBridge.makeUserScript())
        controller.add(context.coordinator, name: NativeBridge.handlerName)

        let config = WKWebViewConfiguration()
        config.userContentController = controller
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        config.allowsAirPlayForMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.applicationNameForUserAgent = "Version/18.0 Mobile/15E148 Safari/604.1 FellaIOS/1.0"

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsLinkPreview = false
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.scrollView.bounces = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.scrollView.showsVerticalScrollIndicator = false
        webView.scrollView.showsHorizontalScrollIndicator = false

        model.webView = webView
        model.load(url: settings.baseURL, force: true)
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        context.coordinator.settings = settings
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: NativeBridge.handlerName)
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        let model: WebViewModel
        var settings: AppSettings
        private let executor = NativeActionExecutor()

        init(model: WebViewModel, settings: AppSettings) {
            self.model = model
            self.settings = settings
        }

        // MARK: - WKScriptMessageHandler

        func userContentController(
            _ userContentController: WKUserContentController,
            didReceive message: WKScriptMessage
        ) {
            guard message.name == NativeBridge.handlerName,
                  let body = message.body as? [String: Any] else { return }
            executor.handle(message: body, settings: settings)
        }

        // MARK: - WKNavigationDelegate

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            model.isLoading = true
            model.loadErrorMessage = nil
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            model.isLoading = false
            model.loadErrorMessage = nil
            if !model.hasFinishedInitialLoad {
                withAnimation(.easeOut(duration: 0.25)) {
                    model.hasFinishedInitialLoad = true
                }
            }
        }

        func webView(
            _ webView: WKWebView,
            didFailProvisionalNavigation navigation: WKNavigation!,
            withError error: Error
        ) {
            handleLoadFailure(error)
        }

        func webView(
            _ webView: WKWebView,
            didFail navigation: WKNavigation!,
            withError error: Error
        ) {
            handleLoadFailure(error)
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            webView.reload()
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
        ) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }

            let scheme = url.scheme?.lowercased() ?? ""

            // Allow about:, data:, blob: inside the WebView.
            if scheme == "about" || scheme == "data" || scheme == "blob" {
                decisionHandler(.allow)
                return
            }

            // Hand off tel:, mailto:, tg:, etc. directly to iOS.
            if scheme != "http" && scheme != "https" {
                UIApplication.shared.open(url)
                decisionHandler(.cancel)
                return
            }

            let isMainFrame = navigationAction.targetFrame?.isMainFrame ?? true
            let isSameHost = url.host?.lowercased() == settings.allowedHost

            if isMainFrame && !isSameHost && navigationAction.navigationType == .linkActivated {
                model.externalURL = ExternalURLItem(url: url)
                decisionHandler(.cancel)
                return
            }

            decisionHandler(.allow)
        }

        // MARK: - WKUIDelegate

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            guard let url = navigationAction.request.url else { return nil }
            let scheme = url.scheme?.lowercased() ?? ""
            if scheme == "http" || scheme == "https" {
                if url.host?.lowercased() == settings.allowedHost {
                    webView.load(navigationAction.request)
                } else {
                    model.externalURL = ExternalURLItem(url: url)
                }
            } else {
                UIApplication.shared.open(url)
            }
            return nil
        }

        func webView(
            _ webView: WKWebView,
            requestMediaCapturePermissionFor origin: WKSecurityOrigin,
            initiatedByFrame frame: WKFrameInfo,
            type: WKMediaCaptureType,
            decisionHandler: @escaping @MainActor (WKPermissionDecision) -> Void
        ) {
            if origin.host.lowercased() == settings.allowedHost {
                decisionHandler(.grant)
            } else {
                decisionHandler(.prompt)
            }
        }

        func webView(
            _ webView: WKWebView,
            runJavaScriptAlertPanelWithMessage message: String,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping @MainActor () -> Void
        ) {
            model.activeDialog = WebDialogRequest(
                kind: .alert(message: message, completion: completionHandler)
            )
        }

        func webView(
            _ webView: WKWebView,
            runJavaScriptConfirmPanelWithMessage message: String,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping @MainActor (Bool) -> Void
        ) {
            model.activeDialog = WebDialogRequest(
                kind: .confirm(message: message, completion: completionHandler)
            )
        }

        func webView(
            _ webView: WKWebView,
            runJavaScriptTextInputPanelWithPrompt prompt: String,
            defaultText: String?,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping @MainActor (String?) -> Void
        ) {
            model.activeDialog = WebDialogRequest(
                kind: .prompt(
                    message: prompt,
                    defaultText: defaultText ?? "",
                    completion: completionHandler
                )
            )
        }

        private func handleLoadFailure(_ error: Error) {
            model.isLoading = false
            let nsError = error as NSError
            // Ignore cancelled navigations (e.g., fast redirects or user-cancelled loads).
            if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled {
                return
            }
            // Ignore WebKit frame load interrupted by policy change (external Safari sheet).
            if nsError.domain == "WebKitErrorDomain" && nsError.code == 102 {
                return
            }
            model.loadErrorMessage = error.localizedDescription
        }
    }
}

struct SafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let vc = SFSafariViewController(url: url)
        vc.dismissButtonStyle = .close
        return vc
    }

    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {}
}
