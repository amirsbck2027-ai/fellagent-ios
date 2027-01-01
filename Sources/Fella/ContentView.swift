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

    @Environment(\.colorScheme) private var colorScheme
    @State private var promptInput: String = ""

    var body: some View {
        ZStack {
            skyGradient
                .ignoresSafeArea()

            FellaWebView(model: webModel, settings: settings)
                .ignoresSafeArea()

            if !webModel.hasFinishedInitialLoad && webModel.loadErrorMessage == nil {
                splashOverlay
                    .transition(.opacity)
            }

            if let errorMessage = webModel.loadErrorMessage, !webModel.hasFinishedInitialLoad {
                offlineOverlay(message: errorMessage)
                    .transition(.opacity)
            }

            if lockManager.isLocked {
                lockOverlay
                    .transition(.opacity)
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
        .onReceive(NotificationCenter.default.publisher(for: .fellaShakeDetected)) { _ in
            if settings.shakeForSettingsEnabled && !lockManager.isLocked {
                showNativeSettings = true
            }
        }
        .alert(
            "Fella",
            isPresented: Binding(
                get: { webModel.activeDialog != nil },
                set: { shown in
                    if !shown {
                        dismissActiveDialogWithCancel()
                    }
                }
            ),
            presenting: webModel.activeDialog
        ) { dialog in
            switch dialog.kind {
            case .alert(_, let completion):
                Button("OK") {
                    webModel.activeDialog = nil
                    completion()
                }
            case .confirm(_, let completion):
                Button("Cancel", role: .cancel) {
                    webModel.activeDialog = nil
                    completion(false)
                }
                Button("OK") {
                    webModel.activeDialog = nil
                    completion(true)
                }
            case .prompt(_, _, let completion):
                TextField("", text: $promptInput)
                Button("Cancel", role: .cancel) {
                    webModel.activeDialog = nil
                    completion(nil)
                }
                Button("OK") {
                    let value = promptInput
                    webModel.activeDialog = nil
                    completion(value)
                }
            }
        } message: { dialog in
            switch dialog.kind {
            case .alert(let msg, _), .confirm(let msg, _), .prompt(let msg, _, _):
                Text(msg)
            }
        }
        .onChange(of: webModel.activeDialog?.id) { _, _ in
            if case .prompt(_, let defaultText, _) = webModel.activeDialog?.kind {
                promptInput = defaultText
            }
        }
    }

    private func dismissActiveDialogWithCancel() {
        guard let dialog = webModel.activeDialog else { return }
        webModel.activeDialog = nil
        switch dialog.kind {
        case .alert(_, let completion):
            completion()
        case .confirm(_, let completion):
            completion(false)
        case .prompt(_, _, let completion):
            completion(nil)
        }
    }

    private var skyGradient: LinearGradient {
        if colorScheme == .dark {
            return LinearGradient(
                colors: [
                    Color(red: 0x12 / 255, green: 0x3c / 255, blue: 0x66 / 255),
                    Color(red: 0x1c / 255, green: 0x4f / 255, blue: 0x80 / 255),
                    Color(red: 0x2d / 255, green: 0x66 / 255, blue: 0x98 / 255),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        } else {
            return LinearGradient(
                colors: [
                    Color(red: 0x24 / 255, green: 0x6a / 255, blue: 0xa8 / 255),
                    Color(red: 0x2f / 255, green: 0x78 / 255, blue: 0xb6 / 255),
                    Color(red: 0x7d / 255, green: 0xb7 / 255, blue: 0xe0 / 255),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    private var fellaMark: some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            Color.white,
                            Color(red: 0xf3 / 255, green: 0xec / 255, blue: 0xd9 / 255),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .shadow(color: .black.opacity(0.16), radius: 16, y: 8)

            HStack(spacing: 13) {
                Capsule()
                    .fill(Color(red: 0x16 / 255, green: 0x16 / 255, blue: 0x1a / 255))
                    .frame(width: 9, height: 18)
                Capsule()
                    .fill(Color(red: 0x16 / 255, green: 0x16 / 255, blue: 0x1a / 255))
                    .frame(width: 9, height: 18)
            }
        }
        .frame(width: 88, height: 88)
    }

    private var splashOverlay: some View {
        ZStack {
            skyGradient.ignoresSafeArea()
            VStack(spacing: 20) {
                fellaMark
                ProgressView()
                    .tint(.white)
            }
        }
    }

    private func offlineOverlay(message: String) -> some View {
        ZStack {
            skyGradient.ignoresSafeArea()
            VStack(spacing: 18) {
                fellaMark
                Text("Couldn't reach Fella")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white)
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.86))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)

                VStack(spacing: 10) {
                    Button {
                        webModel.reload(baseURL: settings.baseURL)
                    } label: {
                        Text("Try again")
                            .font(.headline)
                            .foregroundStyle(Color(red: 0x16 / 255, green: 0x16 / 255, blue: 0x1a / 255))
                            .frame(maxWidth: 240)
                            .padding(.vertical, 14)
                            .background(Color(red: 0xf7 / 255, green: 0xf4 / 255, blue: 0xee / 255))
                            .clipShape(Capsule())
                    }

                    Button {
                        showNativeSettings = true
                    } label: {
                        Text("iOS App Settings")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.vertical, 10)
                    }
                }
                .padding(.top, 8)
            }
        }
    }

    private var lockOverlay: some View {
        ZStack {
            skyGradient.ignoresSafeArea()
            VStack(spacing: 20) {
                fellaMark
                Text("Fella is locked")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white)

                if let error = lockManager.errorMessage {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.85))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }

                Button {
                    Task { await lockManager.authenticate() }
                } label: {
                    Label("Unlock with \(lockManager.biometryDisplayName)", systemImage: "faceid")
                        .font(.headline)
                        .foregroundStyle(Color(red: 0x16 / 255, green: 0x16 / 255, blue: 0x1a / 255))
                        .padding(.horizontal, 26)
                        .padding(.vertical, 14)
                        .background(Color(red: 0xf7 / 255, green: 0xf4 / 255, blue: 0xee / 255))
                        .clipShape(Capsule())
                }
                .disabled(lockManager.isAuthenticating)
            }
        }
        .task {
            await lockManager.authenticate()
        }
    }
}
