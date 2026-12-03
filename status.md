# PhoneBox — Project Status

**Updated:** 2026-12-03  
**JCDS Kind:** `native_app` (`disabled: true`, suite `jolacorp`, `"released": true` for TestFlight `0.1.0 (2)`)  
**Repository:** `https://github.com/JolaCorp/phonebox` (upstream `https://github.com/ersinkoc/phonebox`)  
**GitLab Mirror:** `jolacorp/phonebox` (`git@gitlab.binteca.io:jolacorp/phonebox.git`)

## What Is Done & Verified

- **Apple Apps (`io.binteca.phonebox`, App ID `6842184618`, Team `7H64C3G53A`):**
  - **iOS Companion `0.1.0 (2)`** (`ios/PhoneBox`): SwiftUI + `WKWebView` wrapper bundling `android/app/src/main/assets/www` via `PanelShim.js`, QR/deep-link pairing (`phonebox://pair`), TLS certificate pinning, Keychain token custody, and `usbmuxd` loopback USB relay. Archived `2026-12-02T22:22:11Z` and uploaded to TestFlight `2026-12-02T22:24:15Z` from source `8cf5485` (`PhoneBox` binary `580,304` B, SHA-256 `789f0af72b4d016b64ecc67d290b8d9c7b9c7d5b930479d5250fead16a4087c2`, `arm64`, `codesign` clean).
  - **macOS Desktop Shell `0.1.0 (2)`** (`macos/PhoneBox`): Sandboxed SwiftUI window + MenuBarExtra app (Overview, QR pairing, Settings WebView, security-scoped `agent.log` reader) attaching to local `PhoneBoxAgent` on `127.0.0.1:8765`. Archived `2026-12-02T22:24:27Z` and uploaded to TestFlight `2026-12-02T22:26:36Z` from source `8cf5485` (`PhoneBox` binary `806,240` B, SHA-256 `bca9dfec8534a311217d201692e9fd58800b765bbb432a1e9c23d96d725349ac`, `x86_64`/`arm64`, `codesign` clean).
  - **Installed Mac TestFlight Build:** `/Applications/PhoneBox.app` (`0.1.0 (2)`, `Contents/MacOS/PhoneBox` `806,512` B, SHA-256 `4729f31edf9355ec067caad8a65989ebb8b7e91130cb910a1dc8f399a94ca7d3`, `codesign` clean), verified running on `MacBook-Pro` (`Mac17,9`) with `0` crash reports.
- **Desktop Agent & Live Device Pairing (`2026-12-03`):**
  - `PhoneBoxAgent` `0.10.9` running via `~/Library/LaunchAgents/net.oxog.phonebox.agent.plist` (`http://127.0.0.1:8765`, HTTPS listener on port `8766`, check code `404C ADCF`).
  - Live `GET /api/phones` verified paired `iOS 27.2.1 iPhone` (`id: bc9726984fa9`) over `Wi-Fi` alongside `HUAWEI MGA-LX3` (`id: 099dba1d66cd`) over `USB`.
- **Unit & Script Tests (`2026-12-03`):**
  - `scripts/test_testflight_apple.py`: `5/5` passed.
  - `ios/PhoneBox/PhoneBoxKit`: `33/33` passed.
  - `macos/PhoneBox` (`PhoneBoxTests`): `13/13` passed against live local agent.
- **JCDS Onboarding & Git:**
  - Onboarded via `jcds project-init` as `native_app` under `jolacorp`; `native-shell` (`8cf5485`) merged into `main`; App Store Connect submission kit added at [docs/APP-STORE-RELEASE.md](docs/APP-STORE-RELEASE.md).

## Technical Architecture

- **Desktop Engine:** `.NET 10` (`agent/PhoneBox.Agent`, upstream `ersinkoc/phonebox`), loopback HTTP control/settings on `127.0.0.1:8765`, optional LAN/Tailscale/WireGuard HTTPS on port `8766` with self-signed pinned TLS certificate, and `usbmuxd` (`IosUsbBridge.cs`) / `adb reverse` phone transport.
- **Native macOS Shell:** SwiftUI + `WebKit` (`macos/PhoneBox`), Mac App Sandbox (`app-sandbox`, `network.client`, user-selected read-only file + app-scope bookmark for `agent.log`).
- **Native iOS Companion:** SwiftUI + `WKWebView` + `PhoneBoxKit` (`ios/PhoneBox`), Keychain token storage (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`), custom scheme `phonebox://localhost/www/`, and `PanelShim.js` bridge.

## Outstanding / Next

- Submit `0.1.0 (2)` (iOS & macOS) for App Store Review in App Store Connect (`https://appstoreconnect.apple.com/apps/6842184618`) in Google Chrome using [docs/APP-STORE-RELEASE.md](docs/APP-STORE-RELEASE.md).
- Complete GitLab `jolacorp/phonebox` SSH sync once `172.29.82.1:22` is reachable (if not already synced).
- Future upstream `ersinkoc/phonebox` sync (`0.10.9+`) when ready for next release bump.
