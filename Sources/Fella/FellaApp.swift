import SwiftUI

@main
struct FellaApp: App {
    @StateObject private var settings = AppSettings()
    @StateObject private var lockManager = AppLockManager()
    @StateObject private var webModel = WebViewModel()

    @Environment(\.scenePhase) private var scenePhase
    @State private var showNativeSettings = false
    @State private var shield = ShieldWindow()

    var body: some Scene {
        WindowGroup {
            ContentView(
                settings: settings,
                lockManager: lockManager,
                webModel: webModel,
                showNativeSettings: $showNativeSettings
            )
            .onAppear { updateShield(phase: scenePhase) }
            .onOpenURL(perform: handleDeepLink)
            .onChange(of: lockManager.isLocked) { _, _ in updateShield(phase: scenePhase) }
            .onChange(of: scenePhase, initial: true) { _, phase in
                if phase == .background, settings.faceIDLockEnabled {
                    lockManager.lock()
                }
                updateShield(phase: phase)
                if phase == .active {
                    Task { await lockManager.promptIfNeeded() }
                }
            }
        }
    }

    private func updateShield(phase: ScenePhase) {
        let covered = lockManager.isLocked || (settings.faceIDLockEnabled && phase != .active)
        shield.update(visible: covered, lockManager: lockManager)
    }

    /// `fella://site/abc?x=1` opens `/site/abc?x=1`.
    private func handleDeepLink(_ url: URL) {
        guard url.scheme?.lowercased() == "fella",
              let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
        let host = parts.host?.lowercased() ?? ""
        if host == "ios-settings" {
            showNativeSettings = true
            return
        }

        let rest = parts.percentEncodedPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        var path = "/" + [host, rest].filter { !$0.isEmpty }.joined(separator: "/")
        if let query = parts.percentEncodedQuery, !query.isEmpty {
            path += "?\(query)"
        }
        showNativeSettings = false
        webModel.navigate(to: path, baseURL: settings.baseURL)
    }
}
