import AVFoundation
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
          } else {
            var ms = Number(pattern) || 5;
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

      // 4. Keep audio session & screen awake state synced when Fella starts/ends voice calls.
      try {
        var origGetUserMedia = navigator.mediaDevices && navigator.mediaDevices.getUserMedia
          ? navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices)
          : null;
        if (origGetUserMedia) {
          navigator.mediaDevices.getUserMedia = function(constraints) {
            if (constraints && constraints.audio) {
              post('callAudio', { active: true });
            }
            return origGetUserMedia(constraints).then(function(stream) {
              if (constraints && constraints.audio && stream && stream.getAudioTracks) {
                stream.getAudioTracks().forEach(function(track) {
                  var origStop = track.stop.bind(track);
                  track.stop = function() {
                    post('callAudio', { active: false });
                    return origStop();
                  };
                  track.addEventListener('ended', function() {
                    post('callAudio', { active: false });
                  });
                });
              }
              return stream;
            }).catch(function(err) {
              post('callAudio', { active: false });
              throw err;
            });
          };
        }
      } catch (_) {}
    })();
    """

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
    private var requestedBadgePermission = false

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

        case "callAudio":
            let active = message["active"] as? Bool ?? false
            configureAudioSession(active: active, keepAwake: settings.keepAwakeDuringCalls)

        default:
            break
        }
    }

    private func updateBadgeCount(_ count: Int) {
        Task {
            let center = UNUserNotificationCenter.current()
            if !requestedBadgePermission && count > 0 {
                requestedBadgePermission = true
                _ = try? await center.requestAuthorization(options: [.badge])
            }
            try? await center.setBadgeCount(max(0, count))
        }
    }

    private func configureAudioSession(active: Bool, keepAwake: Bool) {
        UIApplication.shared.isIdleTimerDisabled = active && keepAwake
        let session = AVAudioSession.sharedInstance()
        do {
            if active {
                try session.setCategory(
                    .playAndRecord,
                    mode: .voiceChat,
                    options: [.defaultToSpeaker, .allowBluetooth]
                )
                try session.setActive(true)
            } else {
                try session.setActive(false, options: .notifyOthersOnDeactivation)
            }
        } catch {
            // Keep going gracefully if WebKit already owns the session.
        }
    }
}
