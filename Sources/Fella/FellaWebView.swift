import Combine
import Foundation
import SafariServices
import SwiftUI
import UIKit
import WebKit

struct ExternalURLItem: Identifiable, Equatable {
    let id = UUID()
    let url: URL
}

@MainActor
final class WebViewModel: ObservableObject {
    @Published var hasFinishedInitialLoad = false
    @Published var loadErrorMessage: String?
    @Published var externalURL: ExternalURLItem?
    /// A downloaded file, shown in Quick Look, where it can be saved or shared.
    @Published var previewURL: URL?

    weak var webView: WKWebView?
    /// A link that arrived before the web view existed, such as one that launched the app.
    private var pendingURL: URL?

    func attach(_ webView: WKWebView, baseURL: URL) {
        self.webView = webView
        hasFinishedInitialLoad = false
        load(url: pendingURL ?? baseURL)
        pendingURL = nil
    }

    func load(url: URL) {
        loadErrorMessage = nil
        webView?.load(URLRequest(url: url))
    }

    func navigate(to path: String, baseURL: URL) {
        guard let target = URL(string: path, relativeTo: baseURL)?.absoluteURL,
              target.host?.lowercased() == baseURL.host?.lowercased() else { return }
        externalURL = nil
        previewURL = nil
        if webView == nil {
            pendingURL = target
        } else {
            load(url: target)
        }
    }

    func reload(baseURL: URL) {
        loadErrorMessage = nil
        if webView?.url != nil {
            webView?.reload()
        } else {
            load(url: baseURL)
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
        load(url: baseURL)
    }

    func resetAllSiteData(baseURL: URL) async {
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        let store = WKWebsiteDataStore.default()
        let records = await store.dataRecords(ofTypes: types)
        await store.removeData(ofTypes: types, for: records)
        hasFinishedInitialLoad = false
        load(url: baseURL)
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
        // Service workers, which let Fella open at once and offline, only run in app-bound web views.
        let boundDomains = Bundle.main.object(forInfoDictionaryKey: "WKAppBoundDomains") as? [String] ?? []
        config.limitsNavigationsToAppBoundDomains = boundDomains.contains(settings.allowedHost ?? "")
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

        context.coordinator.watchCalls(in: webView)
        model.attach(webView, baseURL: settings.baseURL)
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        context.coordinator.settings = settings
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        coordinator.stopWatchingCalls()
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: NativeBridge.handlerName)
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, WKDownloadDelegate {
        let model: WebViewModel
        var settings: AppSettings
        private let executor = NativeActionExecutor()
        private var callWatcher: AnyCancellable?
        private var downloads: [ObjectIdentifier: URL] = [:]

        init(model: WebViewModel, settings: AppSettings) {
            self.model = model
            self.settings = settings
        }

        // MARK: - Calls

        /// Keeps the screen on while the microphone is in use. WebKit runs the audio session itself,
        /// and its state also resets when a page closes or crashes in the middle of a call.
        func watchCalls(in webView: WKWebView) {
            callWatcher = webView.publisher(for: \.microphoneCaptureState).sink { [weak self] state in
                guard let self else { return }
                UIApplication.shared.isIdleTimerDisabled = state != .none && self.settings.keepAwakeDuringCalls
            }
        }

        func stopWatchingCalls() {
            callWatcher = nil
            UIApplication.shared.isIdleTimerDisabled = false
        }

        // MARK: - WKScriptMessageHandler

        func userContentController(
            _ userContentController: WKUserContentController,
            didReceive message: WKScriptMessage
        ) {
            // Embedded pages, such as a site preview, can reach the handler too. Only Fella may use it.
            guard message.name == NativeBridge.handlerName,
                  message.frameInfo.isMainFrame,
                  message.frameInfo.securityOrigin.host.lowercased() == settings.allowedHost,
                  let body = message.body as? [String: Any] else { return }
            executor.handle(message: body, settings: settings)
        }

        // MARK: - WKNavigationDelegate

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            model.loadErrorMessage = nil
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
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
            model.reload(baseURL: settings.baseURL)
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

            if navigationAction.shouldPerformDownload {
                decisionHandler(.download)
                return
            }

            let scheme = url.scheme?.lowercased() ?? ""
            let isMainFrame = navigationAction.targetFrame?.isMainFrame ?? true

            // Allow about:, data:, blob: inside the WebView.
            if scheme == "about" || scheme == "data" || scheme == "blob" {
                decisionHandler(.allow)
                return
            }

            // Hand off tel:, mailto:, tg:, etc. directly to iOS.
            if scheme != "http" && scheme != "https" {
                // An embedded page may only do so when its link is tapped.
                if isMainFrame || navigationAction.navigationType == .linkActivated {
                    UIApplication.shared.open(url)
                }
                decisionHandler(.cancel)
                return
            }

            let isSameHost = url.host?.lowercased() == settings.allowedHost

            if isMainFrame && !isSameHost {
                if model.hasFinishedInitialLoad {
                    openExternal(url)
                } else {
                    model.loadErrorMessage = "The server sent Fella to \(url.host ?? "another site")."
                }
                decisionHandler(.cancel)
                return
            }

            decisionHandler(.allow)
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationResponse: WKNavigationResponse,
            decisionHandler: @escaping @MainActor (WKNavigationResponsePolicy) -> Void
        ) {
            let disposition = (navigationResponse.response as? HTTPURLResponse)?
                .value(forHTTPHeaderField: "Content-Disposition")?.lowercased() ?? ""
            let isFile = disposition.hasPrefix("attachment") || !navigationResponse.canShowMIMEType
            decisionHandler(isFile ? .download : .allow)
        }

        /// WhatsApp, Telegram and the like open in their own app when it is installed.
        private func openExternal(_ url: URL) {
            UIApplication.shared.open(url, options: [.universalLinksOnly: true]) { [weak self] opened in
                if !opened {
                    self?.model.externalURL = ExternalURLItem(url: url)
                }
            }
        }

        // MARK: - WKDownloadDelegate

        func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
            download.delegate = self
        }

        func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
            download.delegate = self
        }

        func download(
            _ download: WKDownload,
            decideDestinationUsing response: URLResponse,
            suggestedFilename: String,
            completionHandler: @escaping @MainActor (URL?) -> Void
        ) {
            let name = (suggestedFilename as NSString).lastPathComponent
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let file = folder.appendingPathComponent(name.isEmpty ? "File" : name)
                downloads[ObjectIdentifier(download)] = file
                completionHandler(file)
            } catch {
                completionHandler(nil)
            }
        }

        func downloadDidFinish(_ download: WKDownload) {
            model.previewURL = downloads.removeValue(forKey: ObjectIdentifier(download))
        }

        func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
            downloads[ObjectIdentifier(download)] = nil
            if (error as NSError).code != NSURLErrorCancelled, let webView = download.webView {
                present("That didn't download. \(error.localizedDescription)", over: webView) { $0.addAction(UIAlertAction(title: "OK", style: .default)) }
            }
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
                if url.host?.lowercased() != settings.allowedHost {
                    openExternal(url)
                } else if url.path.hasPrefix("/api/") {
                    // A photo or file. Loading it here would replace the whole app with no way back.
                    webView.startDownload(using: navigationAction.request) { [weak self] download in
                        download.delegate = self
                    }
                } else {
                    webView.load(navigationAction.request)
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
            let shown = present(message, over: webView) { alert in
                alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
            }
            if !shown { completionHandler() }
        }

        func webView(
            _ webView: WKWebView,
            runJavaScriptConfirmPanelWithMessage message: String,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping @MainActor (Bool) -> Void
        ) {
            let shown = present(message, over: webView) { alert in
                alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(false) })
                alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
            }
            if !shown { completionHandler(false) }
        }

        func webView(
            _ webView: WKWebView,
            runJavaScriptTextInputPanelWithPrompt prompt: String,
            defaultText: String?,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping @MainActor (String?) -> Void
        ) {
            let shown = present(prompt, over: webView) { alert in
                alert.addTextField { $0.text = defaultText }
                alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(nil) })
                alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak alert] _ in
                    completionHandler(alert?.textFields?.first?.text ?? "")
                })
            }
            if !shown { completionHandler(nil) }
        }

        /// WebKit crashes the app if a dialog is never answered, so the caller is told when none was shown.
        @discardableResult
        private func present(_ message: String, over webView: WKWebView, setUp: (UIAlertController) -> Void) -> Bool {
            var top = webView.window?.rootViewController
            while let next = top?.presentedViewController, !next.isBeingDismissed { top = next }
            guard let top, !(top is UIAlertController) else { return false }
            let alert = UIAlertController(title: "Fella", message: message, preferredStyle: .alert)
            setUp(alert)
            top.present(alert, animated: true)
            return true
        }

        private func handleLoadFailure(_ error: Error) {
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
