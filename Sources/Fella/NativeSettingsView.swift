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
                        let cleaned = draftURL.trimmingCharacters(in: .whitespacesAndNewlines)
                        if let url = URL(string: cleaned),
                           let scheme = url.scheme?.lowercased(),
                           (scheme == "https" || scheme == "http"),
                           url.host != nil {
                            settings.serverURLString = cleaned
                            webModel.load(url: settings.baseURL, force: true)
                            dismiss()
                        } else {
                            statusBanner = "Enter a valid http:// or https:// URL."
                        }
                    }

                    if settings.serverURLString != AppSettings.defaultServerURL {
                        Button("Reset to Default URL") {
                            settings.resetServerURL()
                            draftURL = settings.serverURLString
                            webModel.load(url: settings.baseURL, force: true)
                        }
                    }
                } header: {
                    Text("Fella Server")
                } footer: {
                    Text("Points directly to your live Fella Cloudflare Worker. Your existing web code stays untouched.")
                }

                Section {
                    Toggle("Require \(lockManager.biometryDisplayName) on Open", isOn: $settings.faceIDLockEnabled)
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
                    Text("Installed via SideStore / xtool. Set up a Shortcuts Automation to auto-refresh SideStore every few days so Fella stays active without a computer.")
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

    private var appVersion: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }
}
