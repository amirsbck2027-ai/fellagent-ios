import SwiftUI

@main
struct FellaApp: App {
    @StateObject private var settings = AppSettings()
    @StateObject private var lockManager = AppLockManager()
    @StateObject private var webModel = WebViewModel()

    @Environment(\.scenePhase) private var scenePhase
    @State private var showNativeSettings = false
    @State private var didApplyInitialLock = false

    var body: some Scene {
        WindowGroup {
            ContentView(
                settings: settings,
                lockManager: lockManager,
                webModel: webModel,
                showNativeSettings: $showNativeSettings
            )
            .onAppear {
                if !didApplyInitialLock {
                    didApplyInitialLock = true
                    lockManager.lockIfEnabled(settings.faceIDLockEnabled)
                }
            }
            .onOpenURL { url in
                handleDeepLink(url)
            }
            .onChange(of: scenePhase) { _, newPhase in
                switch newPhase {
                case .background:
                    lockManager.lockIfEnabled(settings.faceIDLockEnabled)
                case .active:
                    if lockManager.isLocked {
                        Task { await lockManager.authenticate() }
                    }
                default:
                    break
                }
            }
        }
    }

    private func handleDeepLink(_ url: URL) {
        guard url.scheme?.lowercased() == "fella" else { return }
        let host = url.host?.lowercased() ?? ""
        if host == "ios-settings" {
            showNativeSettings = true
            return
        }

        var pathComponents: [String] = []
        if !host.isEmpty {
            pathComponents.append(host)
        }
        let extraPath = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if !extraPath.isEmpty {
            pathComponents.append(extraPath)
        }

        var path = "/" + pathComponents.joined(separator: "/")
        if let query = url.query, !query.isEmpty {
            path += "?\(query)"
        }
        webModel.navigateToPath(path, baseURL: settings.baseURL)
    }
}
