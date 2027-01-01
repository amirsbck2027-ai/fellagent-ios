import SwiftUI

struct NativeSettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var lockManager: AppLockManager
    @ObservedObject var webModel: WebViewModel

    @Environment(\.dismiss) private var dismiss

    @State private var draftURL: String = ""
    @State private var showResetConfirm = false
    @State private var statusBanner: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("https://fella.amirs3486j.workers.dev", text: $draftURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Button("Save & Reload") {
                        if let url = AppSettings.serverURL(from: draftURL) {
                            settings.serverURLString = url.absoluteString
                            webModel.load(url: url)
                            dismiss()
                        } else {
                            statusBanner = "Enter a valid https:// address."
                        }
                    }

                    if settings.serverURLString != AppSettings.defaultServerURL {
                        Button("Reset to Default URL") {
                            settings.resetServerURL()
                            draftURL = settings.serverURLString
                            webModel.load(url: settings.baseURL)
                        }
                    }
                } header: {
                    Text("Fella Server")
                } footer: {
                    Text("Points directly to your live Fella Cloudflare Worker. Haptics and the icon badge only work with the default address.")
                }

                Section {
                    Toggle("Require \(lockManager.biometryDisplayName) on Open", isOn: lockBinding)
                    Toggle("Native Haptic Feedback", isOn: $settings.hapticsEnabled)
                    Toggle("Keep Screen Awake on Calls", isOn: $settings.keepAwakeDuringCalls)
                    Toggle("Shake Phone for iOS Settings", isOn: $settings.shakeForSettingsEnabled)
                } header: {
                    Text("Native iOS Features")
                } footer: {
                    Text("You can also open this screen anytime via fella://ios-settings. Note: Free Apple IDs don't support APNs push notifications inside sideloaded apps—use Fella's Telegram alerts or calls for background notifications.")
                }

                Section("Maintenance") {
                    Button("Reload Fella") {
                        webModel.reload(baseURL: settings.baseURL)
                        dismiss()
                    }

                    Button("Clear Web Cache (Keep Sign-In)") {
                        Task {
                            await webModel.clearCacheKeepingSession(baseURL: settings.baseURL)
                            statusBanner = "Cache cleared."
                        }
                    }

                    Button("Sign Out & Reset App Data", role: .destructive) {
                        showResetConfirm = true
                    }
                }

                Section {
                    LabeledContent("Version", value: appVersion)
                    LabeledContent("Bundle ID", value: Bundle.main.bundleIdentifier ?? "ai.amirsbck.fella")
                    LabeledContent("Deep Links", value: "fella://ask, fella://inbox, fella://snap")
                } header: {
                    Text("About")
                } footer: {
                    Text("Signed with a free Apple ID for 7 days at a time. Keep SideStore refreshing so Fella keeps opening.")
                }

                if let statusBanner {
                    Section {
                        Text(statusBanner)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Fella iOS Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .onAppear {
                draftURL = settings.serverURLString
            }
            .confirmationDialog(
                "Reset all local Fella cookies and sign out?",
                isPresented: $showResetConfirm,
                titleVisibility: .visible
            ) {
                Button("Sign Out & Reset", role: .destructive) {
                    Task {
                        await webModel.resetAllSiteData(baseURL: settings.baseURL)
                        dismiss()
                    }
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    /// Switching the lock either way needs the owner, and it can't be switched on without a passcode.
    private var lockBinding: Binding<Bool> {
        Binding(
            get: { settings.faceIDLockEnabled },
            set: { on in
                Task {
                    if await lockManager.confirmOwner() {
                        settings.faceIDLockEnabled = on
                    } else {
                        statusBanner = lockManager.errorMessage
                    }
                }
            }
        )
    }

    private var appVersion: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }
}
