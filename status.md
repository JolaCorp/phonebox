# PhoneBox — Project Status

**Updated:** 2026-12-04  
**JCDS Kind:** `native_app` (`disabled: true`, suite `jolacorp`, `"released": true` for TestFlight `0.1.0`)  
**Repository:** `https://github.com/JolaCorp/phonebox` (upstream `https://github.com/ersinkoc/phonebox`)  
**GitLab Mirror:** `jolacorp/phonebox` (ID `131`, `git@gitlab.binteca.io:jolacorp/phonebox.git`, synced `59/59` refs)

## What Is Done & Verified

- **Apple Apps (`io.binteca.phonebox`, App ID `6842184618`, Team `7H64C3G53A`):**
  - **iOS Companion (`ios/PhoneBox`):** SwiftUI + `WKWebView` wrapper bundling `android/app/src/main/assets/www` via `PanelShim.js`, QR/deep-link pairing (`phonebox://pair`), TLS certificate pinning, Keychain token custody, and `usbmuxd` loopback USB relay.
    - **`0.1.0 (2)`** (source `8cf5485`, `arm64`): archived `2026-12-02T22:22:11Z`, uploaded `2026-12-02T22:24:15Z` (`b165b496-9715-4285-bae2-bf7c66efcffa`), binary `580,304` B, SHA-256 `789f0af72b4d016b64ecc67d290b8d9c7b9c7d5b930479d5250fead16a4087c2`.
    - **`0.1.0 (3)`** (source `8e919ff`, `arm64`): `--verify-export` `EXPORT SUCCEEDED`, binary SHA-256 `9e57677fcbe98b6fcc933ae80c6d57ee3fd0a50ef91100dedac11b7433726dc4`, uploaded `2026-12-03T18:21:09Z` (`8bbbfaef-6b43-4d7d-99a5-5e0411ee43cd`).
    - **`0.1.0 (4)`** (source `5fdc921`, `arm64`): `--verify-export` `EXPORT SUCCEEDED`, binary `581,488` B, SHA-256 `d1a1d751b7cc56ef5cdf7c58790409d026853677eead1e0685505fe69688697d`, uploaded `2026-12-03T21:41:53Z` (`9a77b56d-7e96-4939-8ee9-57216f7bf49a`).
  - **macOS Desktop Shell (`macos/PhoneBox`):** Sandboxed SwiftUI window + MenuBarExtra app (Overview, QR pairing, Settings WebView, security-scoped `agent.log` reader) attaching to local `PhoneBoxAgent` on `127.0.0.1:8765`.
    - **`0.1.0 (2)`** (source `8cf5485`, `x86_64`/`arm64`): archived `2026-12-02T22:24:27Z`, uploaded `2026-12-02T22:26:36Z` (`8239687f-a804-4dc5-9413-939255942c17`), binary `806,240` B, SHA-256 `bca9dfec8534a311217d201692e9fd58800b765bbb432a1e9c23d96d725349ac`.
    - **`0.1.0 (3)`** (source `8e919ff`, `x86_64`/`arm64`): `--verify-export` `EXPORT SUCCEEDED`, binary SHA-256 `874d9d6572ac18eae777f11bbcfab48b51e09848492956bf278b25ad716d0ead`, uploaded `2026-12-03T18:24:36Z` (`e67c8558-fafe-4411-8b3d-e1e128c6d527`).
  - **Installed Mac TestFlight Build:** `/Applications/PhoneBox.app` (`0.1.0 (2)`, `Contents/MacOS/PhoneBox` `806,512` B, SHA-256 `4729f31edf9355ec067caad8a65989ebb8b7e91130cb910a1dc8f399a94ca7d3`, `codesign` clean), verified running on `MacBook-Pro` (`Mac17,9`) with `0` crash reports.
- **Desktop Agent & Live Device Pairing (`2026-12-04`):**
  - Upstream `ersinkoc/phonebox` `v0.10.10` merged (`57161af`), preserving all local iOS/macOS shells and Android keep-awake (`d432a18`) alongside the Huawei EMUI WebView fix (`3c089bf`).
  - Self-contained single-file `osx-arm64` `PhoneBoxAgent` `0.10.10` rebuilt with `dotnet@10` (`10.0.404`), ad-hoc signed, and installed at `~/Library/Application Support/PhoneBox/app/PhoneBoxAgent` (SHA-256 `7e62ea2443265f38874a3e1faf916ad85ffc180e6212e05d9f3e1c2b823c2c08`) running via `~/Library/LaunchAgents/net.oxog.phonebox.agent.plist` (`http://127.0.0.1:8765`, HTTPS listener on port `8766`, check code `404C ADCF`).
  - Live `GET /api/info` and `GET /api/phones` (`2026-12-04`) verified `HUAWEI MGA-LX3` (`id: 099dba1d66cd`, `via: USB`, `webView: com.huawei.webview/14.0.2.322`, `viewport: 802×360`) reports `webviewProblem: null` without installing GBox or GMS; earlier `2026-12-03` acceptance also verified paired `iOS 27.2.1 iPhone` (`id: bc9726984fa9`) over `Wi-Fi`.
- **Unit & Script Tests (`2026-12-03` – `2026-12-04`):**
  - `agent/PhoneBox.Agent.Tests` (`dotnet@10` `10.0.404`, `3c089bf`): `4,943/4,943` passed (`0` failures, `0` skipped, including `24/24` `WebViewDoctorTests`; run with `SIGHUP=SIG_DFL` for `HangupGuardTests`).
  - Not run locally: Android Gradle / `tools/test-agent-stream.py` (no cached `kotlin-compiler-embeddable:2.0.21`) and Playwright UI tests (`tools/ui-tests/node_modules` absent).
  - `scripts/test_testflight_apple.py`: `5/5` passed (`2026-12-03`).
  - `ios/PhoneBox/PhoneBoxKit`: `45/45` passed (`5fdc921`, `0` warnings with `-warnings-as-errors`; `33/33` earlier on `8cf5485` and `8e919ff`).
  - `macos/PhoneBox` (`PhoneBoxTests`): `13/13` passed against live local agent (`8cf5485` and `8e919ff`).
  - **iOS Simulator XCUITest (`5fdc921` on `iPhone 18 Pro`):** Verified 44 pt safe-area reclaim in portrait (`y = 62.0`), hittable `⋯` button (`(344, 9, 44, 44)` portrait, `(812, 24, 44, 44)` landscape) opening `Paired computers`, and bottom `#dots` clearance.
- **JCDS Onboarding & Git:**
  - Onboarded via `jcds project-init` as `native_app` under `jolacorp`; `native-shell` (`8cf5485`) merged into `main`, branches cleaned up on `JolaCorp/phonebox`, and GitLab mirror `jolacorp/phonebox` (ID `131`) initialized and synced (`59/59` refs).

## Technical Architecture

- **Desktop Engine:** `.NET 10` (`agent/PhoneBox.Agent`, upstream `ersinkoc/phonebox`), loopback HTTP control/settings on `127.0.0.1:8765`, optional LAN/Tailscale/WireGuard HTTPS on port `8766` with self-signed pinned TLS certificate, and `usbmuxd` (`IosUsbBridge.cs`) / `adb reverse` phone transport.
- **Native macOS Shell:** SwiftUI + `WebKit` (`macos/PhoneBox`), Mac App Sandbox (`app-sandbox`, `network.client`, user-selected read-only file + app-scope bookmark for `agent.log`).
- **Native iOS Companion:** SwiftUI + `WKWebView` + `PhoneBoxKit` (`ios/PhoneBox`), Keychain token storage (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`), custom scheme `phonebox://localhost/www/`, and `PanelShim.js` bridge.

## Outstanding / Next

- Install iOS `0.1.0 (4)` and macOS `0.1.0 (3)` from TestFlight on iPhone & Mac once App Store Connect marks them **Ready to Test** (Rule #69).
- Submit `0.1.0` (`4` on iOS, `3` or `2` on macOS) for App Store Review in App Store Connect (`https://appstoreconnect.apple.com/apps/6842184618`) in Google Chrome using [docs/APP-STORE-RELEASE.md](docs/APP-STORE-RELEASE.md).
- Build and install the updated Android APK (`d432a18` keep-awake + `3c089bf` `WebViewHeader`) via `vm-linux/arch-desktop` GitLab CI per estate Rules #52 and #60.
- Track future upstream `ersinkoc/phonebox` releases (`0.10.11+`) when ready for next release bump (`build 5+`); note `config.json` `updates.auto: true` points to `ersinkoc/phonebox`.
