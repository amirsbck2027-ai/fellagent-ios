import Foundation
import SwiftUI

@MainActor
final class AppSettings: ObservableObject {
    static let defaultServerURL = "https://fella.amirs3486j.workers.dev"
    static let faceIDLockKey = "fella.faceIDLock"

    @AppStorage("fella.serverURL") var serverURLString: String = AppSettings.defaultServerURL {
        didSet { objectWillChange.send() }
    }

    @AppStorage(AppSettings.faceIDLockKey) var faceIDLockEnabled: Bool = false {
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
        Self.serverURL(from: serverURLString) ?? URL(string: Self.defaultServerURL)!
    }

    /// iOS blocks plain http, and the sign-in cookie needs https anyway.
    static func serverURL(from text: String) -> URL? {
        guard let parts = URLComponents(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              parts.scheme?.lowercased() == "https",
              let host = parts.host, !host.isEmpty else { return nil }
        var origin = URLComponents()
        origin.scheme = "https"
        origin.host = host
        origin.port = parts.port
        return origin.url
    }

    var allowedHost: String? {
        baseURL.host?.lowercased()
    }

    func resetServerURL() {
        serverURLString = Self.defaultServerURL
    }
}
