import Foundation
import LocalAuthentication
import SwiftUI
import UIKit

@MainActor
final class AppLockManager: ObservableObject {
    /// Read straight from storage so the very first frame is already covered.
    @Published private(set) var isLocked = UserDefaults.standard.bool(forKey: AppSettings.faceIDLockKey)
    @Published private(set) var isAuthenticating = false
    @Published var errorMessage: String?

    /// The Face ID sheet itself makes the scene inactive and then active again. Prompting on every
    /// activation would reopen the sheet each time it is cancelled, so each lock prompts only once.
    private var shouldPromptAutomatically = true

    var biometryDisplayName: String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch context.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        default: return "Passcode"
        }
    }

    var biometrySymbol: String {
        switch biometryDisplayName {
        case "Face ID": return "faceid"
        case "Touch ID": return "touchid"
        case "Optic ID": return "opticid"
        default: return "lock.open"
        }
    }

    func lock() {
        isLocked = true
        errorMessage = nil
        shouldPromptAutomatically = true
    }

    /// Called whenever the app becomes active.
    func promptIfNeeded() async {
        guard isLocked, shouldPromptAutomatically else { return }
        shouldPromptAutomatically = false
        await unlock()
    }

    func unlock() async {
        guard isLocked, !isAuthenticating else { return }
        if await authenticate(reason: "Unlock Fella") {
            isLocked = false
        }
    }

    /// Confirms the owner before the lock is switched on or off.
    func confirmOwner() async -> Bool {
        await authenticate(reason: "Change the Fella lock", allowWithoutPasscode: false)
    }

    private func authenticate(reason: String, allowWithoutPasscode: Bool = true) async -> Bool {
        guard !isAuthenticating else { return false }
        isAuthenticating = true
        errorMessage = nil
        defer { isAuthenticating = false }

        let context = LAContext()
        var policyError: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &policyError) else {
            // Without a device passcode there is nothing to check against, and staying locked
            // would shut the owner out for good. Removing a passcode already requires knowing it.
            if allowWithoutPasscode, policyError?.code == LAError.passcodeNotSet.rawValue {
                return true
            }
            errorMessage = policyError?.localizedDescription ?? "Set a passcode on this device first."
            return false
        }

        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}

/// Covers the app from a window of its own, so sheets, Safari, file previews and alerts are hidden
/// too, as is the picture iOS takes for the app switcher.
@MainActor
final class ShieldWindow {
    private var window: UIWindow?

    func update(visible: Bool, lockManager: AppLockManager) {
        guard visible else {
            window?.isHidden = true
            window = nil
            return
        }
        guard window == nil,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
        else { return }

        scene.windows.forEach { $0.endEditing(true) }
        let shield = UIWindow(windowScene: scene)
        shield.windowLevel = .alert + 1
        shield.rootViewController = UIHostingController(rootView: ShieldView(lockManager: lockManager))
        shield.isHidden = false
        window = shield
    }
}

struct ShieldView: View {
    @ObservedObject var lockManager: AppLockManager

    var body: some View {
        ZStack {
            SkyGradient().ignoresSafeArea()
            VStack(spacing: 20) {
                FellaMark()
                if lockManager.isLocked {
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
                        Task { await lockManager.unlock() }
                    } label: {
                        Label(
                            "Unlock with \(lockManager.biometryDisplayName)",
                            systemImage: lockManager.biometrySymbol
                        )
                        .fellaPill()
                    }
                    .disabled(lockManager.isAuthenticating)
                }
            }
        }
    }
}
