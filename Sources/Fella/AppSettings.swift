import Foundation
import SwiftUI

@MainActor
final class AppSettings: ObservableObject {
    static let defaultServerURL = "https://fella.amirs3486j.workers.dev"

    @AppStorage("fella.serverURL") var serverURLString: String = AppSettings.defaultServerURL {
        didSet { objectWillChange.send() }
    }

    @AppStorage("fella.faceIDLock") var faceIDLockEnabled: Bool = false {
        didSet { objectWillChange.send() }
    }

    @AppStorage("fella.hapticsEnabled") var hapticsEnabled: Bool = true {
        didSet { objectWillChange.send() }
    }

    @AppStorage("fella.keepAwakeDuringCalls") var keepAwakeDuringCalls: Bool = true {
        didSet { objectWillChange.send() }
    }

    @AppStorage("fella.shakeForSettings") var shakeForSettingsEnabled: Bool = true {
        didSet { objectWillChange.send() }
    }

    var baseURL: URL {
        let trimmed = serverURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: trimmed),
           let scheme = url.scheme?.lowercased(),
           (scheme == "https" || scheme == "http"),
           url.host != nil {
            return url
        }
        return URL(string: Self.defaultServerURL)!
    }

    var allowedHost: String? {
        baseURL.host?.lowercased()
    }

    func resetServerURL() {
        serverURLString = Self.defaultServerURL
    }
}
