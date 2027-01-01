# Fella for iOS (`fellagent-ios`)

Native iOS shell for [Fella](https://github.com/amirsbck2027-ai/fellagent) built with SwiftUI + [xtool](https://github.com/xtool-org/xtool) so you can keep Fella on your iPhone for **$0** without a MacBook and without modifying the existing web app codebase.

## How it works

GitHub's free macOS runner does the part that needs a Mac: `xtool` builds the SwiftPM project into an unsigned `Fella.ipa`, runs a simulator check, and publishes the file under **Releases**. SideStore then signs it on your iPhone with your own free Apple ID.

## What's inside

- **Your live web app**, from `https://fella.amirs3486j.workers.dev`. Web changes show up without a new build.
- **Opens at once, and offline**: the web app's service worker runs, because its address is listed in `WKAppBoundDomains`. If the address ever changes, change it there and in `AppSettings.swift`.
- **Face ID lock** that also covers open sheets and the app switcher picture.
- **Haptics and an icon badge**, which the web app already asks for.
- **Files and photos** open in Quick Look, where they can be saved or shared.
- **WhatsApp and Telegram links** open in those apps. Other links open in an in-app Safari sheet.
- **Calls** keep the screen on.
- **Deep links**: `fella://` plus any page, such as `fella://ask`, `fella://inbox`, `fella://sites`, `fella://snap` or `fella://talk`. `fella://ios-settings`, or a shake, opens the app's own settings.

## What a free Apple ID can't do

- **Push notifications.** Use Fella's Telegram alerts. The badge updates while the app is open.
- **Passkeys.** Sign in with the owner key. The app stays signed in, and the Face ID lock protects it.
- **Last longer than 7 days without a refresh.** SideStore does the refresh on the phone.
- **More than 3 sideloaded apps at once.** SideStore is one of them.

## Install

You need the PC and a cable once.

1. On the PC, install [iTunes from Apple](https://www.apple.com/itunes/download/win64) and [iloader](https://github.com/nab138/iloader/releases/latest).
2. Plug in the iPhone and tap **Trust**. In iloader, sign in with your Apple ID, pick the iPhone, and choose **Install SideStore (Stable)**.
3. On the iPhone, trust your Apple ID in **Settings > General > VPN & Device Management**, then turn on **Settings > Privacy & Security > Developer Mode**.
4. Follow [SideStore's own steps](https://docs.sidestore.io/docs/installation/install) for its VPN, and sign in to SideStore.
5. In SideStore, add this source, then install Fella from it:

   ```
   https://github.com/amirsbck2027-ai/fellagent-ios/releases/latest/download/apps.json
   ```

New versions then appear in SideStore as updates.

To refresh without thinking about it, make a daily automation in **Shortcuts** that turns on the SideStore VPN and runs SideStore's **Refresh All Apps**. The phone has to be on Wi-Fi.

## Build on your own machine

On Linux or WSL this needs Swift, `usbmuxd` and a downloaded `Xcode.xip`. See [xtool's guide](https://github.com/xtool-org/xtool/blob/main/Documentation/xtool.docc/Installation-Linux.md).

```bash
xtool dev                          # build, sign and install over USB
xtool dev build -c release --ipa   # unsigned .ipa only
```
