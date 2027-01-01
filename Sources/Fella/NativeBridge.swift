import Foundation
import UIKit
import UserNotifications
import WebKit

/// JavaScript bridge injected into Fella so web calls like `navigator.vibrate`,
/// `navigator.setAppBadge`, and standalone PWA detection map to native iOS APIs
/// without changing a single line of the web app's codebase.
enum NativeBridge {
    static let handlerName = "fellaNative"

    static let userScriptSource: String = """
    (function() {
      if (window.__fellaNativeInstalled) return;
      window.__fellaNativeInstalled = true;

      function post(type, payload) {
        try {
          if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.fellaNative) {
            window.webkit.messageHandlers.fellaNative.postMessage(Object.assign({ type: type }, payload || {}));
          }
        } catch (_) {}
      }

      // 1. Report standalone mode so Fella skips the "Add to Home Screen" Safari prompt.
      try {
        Object.defineProperty(navigator, 'standalone', {
          get: function() { return true; },
          configurable: true
        });
      } catch (_) {}

      // 2. Bridge navigator.vibrate() (unsupported in iOS Safari) to native iOS haptics.
      try {
        navigator.vibrate = function(pattern) {
          if (Array.isArray(pattern)) {
            post('haptic', { style: 'ring', pattern: pattern });
          } else if (Number(pattern) > 0) {
            var ms = Number(pattern);
            post('haptic', { style: ms >= 8 ? 'medium' : 'light', duration: ms });
          }
          return true;
        };
      } catch (_) {}

      // 3. Bridge Badging API to native Home Screen app icon badge count.
      try {
        navigator.setAppBadge = function(count) {
          var n = (typeof count === 'number' && isFinite(count)) ? Math.max(0, Math.floor(count)) : 1;
          post('badge', { count: n });
          return Promise.resolve();
        };
        navigator.clearAppBadge = function() {
          post('badge', { count: 0 });
          return Promise.resolve();
        };
      } catch (_) {}

      // 4. Passkeys need an Associated Domains entitlement, which free Apple IDs can't have.
      //    Without this the sign-in page leads with a Face ID button that always fails.
      try { delete window.PublicKeyCredential; } catch (_) {}
    })();
    """

    @MainActor
    static func makeUserScript() -> WKUserScript {
        WKUserScript(
            source: userScriptSource,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        )
    }
}

@MainActor
final class NativeActionExecutor {
    private let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private let notificationFeedback = UINotificationFeedbackGenerator()
    private var badgeCount = 0

    func handle(message: [String: Any], settings: AppSettings) {
        guard let type = message["type"] as? String else { return }

        switch type {
        case "haptic":
            guard settings.hapticsEnabled else { return }
            let style = message["style"] as? String ?? "light"
            switch style {
            case "ring":
                notificationFeedback.notificationOccurred(.warning)
            case "medium":
                mediumImpact.impactOccurred()
            default:
                lightImpact.impactOccurred()
            }

        case "badge":
            let count = message["count"] as? Int ?? 0
            updateBadgeCount(count)

        default:
            break
        }
    }

    private func updateBadgeCount(_ count: Int) {
        badgeCount = max(0, count)
        Task {
            let center = UNUserNotificationCenter.current()
            if badgeCount > 0 {
                // iOS only ever asks once; later calls return the existing answer.
                _ = try? await center.requestAuthorization(options: [.badge])
            }
            // Read again: the count may have changed while the question was on screen.
            try? await center.setBadgeCount(badgeCount)
        }
    }
}
