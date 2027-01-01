# Fella for iOS (`fellagent-ios`)

Native iOS shell for [Fella](https://github.com/amirsbck2027-ai/fellagent) built with SwiftUI + [xtool](https://github.com/xtool-org/xtool) so you can keep Fella on your iPhone for **$0** without a MacBook and without modifying the existing web app codebase.

## What's inside

- **Always in sync with your live web app** — loads `https://fella.amirs3486j.workers.dev` (configurable in native iOS settings).
- **Native iOS haptics** — bridges `navigator.vibrate()` (which Safari ignores) to iOS `UIImpactFeedbackGenerator`.
- **Home Screen badge count** — bridges `navigator.setAppBadge()` to iOS app icon badges.
- **Native Face ID / Touch ID / Passcode lock** — optional local app lock on open/resume.
- **Voice calls & camera ready** — configured `AVAudioSession` (play-and-record, default-to-speaker, background audio), auto-granted media capture permissions for Fella's origin, plus camera, photo library, and location permissions for *Snap a shop*.
- **In-app Safari** — external links open cleanly in `SFSafariViewController` while Fella stays inside the app.
- **Deep links** — supports `fella://ask`, `fella://inbox`, `fella://sites`, `fella://snap`, `fella://talk`, and `fella://ios-settings`.
- **Shake for iOS Settings** — shake your iPhone anytime to change the server URL, toggle Face ID lock / haptics, or clear cache.

> **Note on free Apple IDs:** Apple does not allow APNs push notifications inside free-account sideloaded apps. Keep using Fella's Telegram alerts/calls for background notifications.

---

## Install on your iPhone (No Mac, $0)

### 1. Download `Fella.ipa`
Open **Releases → Latest** on this repository in Safari on your iPhone and download **`Fella.ipa`**.

### 2. Install via SideStore
1. Set up [SideStore](https://sidestore.io) on your iPhone (one-time setup from Windows/Linux using a free Apple ID + LocalDevVPN/StosVPN).
2. In the **Files** app (or Safari Downloads), tap **`Fella.ipa` → Share → SideStore** (or tap `+` inside SideStore and pick `Fella.ipa`).
3. On first launch, go to **Settings → General → VPN & Device Management → [Your Apple ID] → Trust**.
4. Open **Fella** and sign in with your Owner Key (your session cookie stays saved).

### 3. Keep it "forever" (Auto-Refresh Shortcut)
Free Apple ID certificates expire every 7 days. To keep Fella alive automatically without touching a computer:
1. Open the Apple **Shortcuts** app → **Automation** tab → **`+`** → **Time of Day** (e.g., daily at 6:00 AM, **Run Immediately**).
2. Add actions:
   - Connect your SideStore local VPN (**LocalDevVPN** / **StosVPN**)
   - **SideStore → Refresh All Apps**
   - Disconnect the local VPN
3. As long as your iPhone is on Wi-Fi at least once every 7 days, Fella stays signed indefinitely.

---

## Build locally with `xtool` (Linux / Windows WSL / macOS)

```bash
# Build & install directly to a connected iPhone over USB
xtool dev

# Or build an unsigned .ipa only
xtool dev build -c release --ipa
```
