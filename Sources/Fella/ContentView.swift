import QuickLook
import SwiftUI
import UIKit

extension Notification.Name {
    static let fellaShakeDetected = Notification.Name("fella.shakeDetected")
}

extension UIWindow {
    open override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        super.motionEnded(motion, with: event)
        if motion == .motionShake {
            NotificationCenter.default.post(name: .fellaShakeDetected, object: nil)
        }
    }
}

struct ContentView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var lockManager: AppLockManager
    @ObservedObject var webModel: WebViewModel

    @Binding var showNativeSettings: Bool

    var body: some View {
        ZStack {
            SkyGradient()
                .ignoresSafeArea()

            // App-bound mode is fixed when the web view is made, so a new server gets a new one.
            FellaWebView(model: webModel, settings: settings)
                .id(settings.allowedHost)
                .ignoresSafeArea()

            if !webModel.hasFinishedInitialLoad {
                if let message = webModel.loadErrorMessage {
                    offlineOverlay(message: message)
                        .transition(.opacity)
                } else {
                    splashOverlay
                        .transition(.opacity)
                }
            }
        }
        .sheet(isPresented: $showNativeSettings) {
            NativeSettingsView(
                settings: settings,
                lockManager: lockManager,
                webModel: webModel
            )
        }
        .sheet(item: $webModel.externalURL) { item in
            SafariView(url: item.url)
                .ignoresSafeArea()
        }
        .quickLookPreview($webModel.previewURL)
        .onReceive(NotificationCenter.default.publisher(for: .fellaShakeDetected)) { _ in
            if settings.shakeForSettingsEnabled && !lockManager.isLocked {
                showNativeSettings = true
            }
        }
    }

    private var splashOverlay: some View {
        ZStack {
            SkyGradient().ignoresSafeArea()
            VStack(spacing: 20) {
                FellaMark()
                ProgressView()
                    .tint(.white)
            }
        }
    }

    private func offlineOverlay(message: String) -> some View {
        ZStack {
            SkyGradient().ignoresSafeArea()
            VStack(spacing: 18) {
                FellaMark()
                Text("Couldn't reach Fella")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white)
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.86))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)

                Button {
                    webModel.load(url: settings.baseURL)
                } label: {
                    Text("Try again").fellaPill()
                }
                .padding(.top, 8)

                Button("iOS App Settings") { showNativeSettings = true }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
            }
        }
    }
}
