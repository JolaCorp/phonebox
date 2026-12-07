# PhoneBox — Project Status

**Updated:** 2026-12-07  
**JCDS Kind:** `native_app` (`disabled: true`, suite `jolacorp`, `"released": true` for TestFlight `0.1.0`)  
**Repository:** `https://github.com/JolaCorp/phonebox` (upstream `https://github.com/ersinkoc/phonebox`)  
**GitLab Mirror:** `jolacorp/phonebox` (ID `131`, `git@gitlab.binteca.io:jolacorp/phonebox.git`, synced `main` + `64` tags including `v0.10.11`–`v0.10.14`)

## What Is Done & Verified

- **Apple Apps (`io.binteca.phonebox`, App ID `6842184618`, Team `7H64C3G53A`):**
  - **iOS Companion (`ios/PhoneBox`):** SwiftUI + `WKWebView` wrapper bundling `android/app/src/main/assets/www` via `PanelShim.js`, QR/deep-link pairing (`phonebox://pair`), TLS certificate pinning, Keychain token custody, and `usbmuxd` loopback USB relay.
    - **`0.1.0 (2)`** (source `8cf5485`, `arm64`): archived `2026-12-02T22:22:11Z`, uploaded `2026-12-02T22:24:15Z` (`b165b496-9715-4285-bae2-bf7c66efcffa`), binary `580,304` B, SHA-256 `789f0af72b4d016b64ecc67d290b8d9c7b9c7d5b930479d5250fead16a4087c2`.
    - **`0.1.0 (3)`** (source `8e919ff`, `arm64`): `--verify-export` `EXPORT SUCCEEDED`, binary SHA-256 `9e57677fcbe98b6fcc933ae80c6d57ee3fd0a50ef91100dedac11b7433726dc4`, uploaded `2026-12-03T18:21:09Z` (`8bbbfaef-6b43-4d7d-99a5-5e0411ee43cd`).
    - **`0.1.0 (4)`** (source `5fdc921`, `arm64`): `--verify-export` `EXPORT SUCCEEDED`, binary `581,488` B, SHA-256 `d1a1d751b7cc56ef5cdf7c58790409d026853677eead1e0685505fe69688697d`, uploaded `2026-12-03T21:41:53Z` (`9a77b56d-7e96-4939-8ee9-57216f7bf49a`).
    - **`0.1.0 (5)`** (source `f0bf23f5`, `arm64`): `--verify-export` `EXPORT SUCCEEDED` (`codesign --verify --deep --strict` valid), binary `632,624` B, SHA-256 `4180cde843e4ab9931dbe7be3d0d53077195296be56cc49f02f65367762c6f84`, uploaded `2026-12-07T15:53:16Z` (`76f13e9f-68a7-4a9c-aed1-36fc44c2bac8`, ASC `buildUploads` `PROCESSING`).
  - **macOS Desktop Shell (`macos/PhoneBox`):** Sandboxed SwiftUI window + MenuBarExtra app (Overview, QR pairing, Settings WebView, security-scoped `agent.log` reader) attaching to local `PhoneBoxAgent` on `127.0.0.1:8765`.
    - **`0.1.0 (2)`** (source `8cf5485`, `x86_64`/`arm64`): archived `2026-12-02T22:24:27Z`, uploaded `2026-12-02T22:26:36Z` (`8239687f-a804-4dc5-9413-939255942c17`), binary `806,240` B, SHA-256 `bca9dfec8534a311217d201692e9fd58800b765bbb432a1e9c23d96d725349ac`.
    - **`0.1.0 (3)`** (source `8e919ff`, `x86_64`/`arm64`): `--verify-export` `EXPORT SUCCEEDED`, binary SHA-256 `874d9d6572ac18eae777f11bbcfab48b51e09848492956bf278b25ad716d0ead`, uploaded `2026-12-03T18:24:36Z` (`e67c8558-fafe-4411-8b3d-e1e128c6d527`).
    - **`0.1.0 (5)`** (source `f0bf23f5`, `x86_64`/`arm64`): `--verify-export` `EXPORT SUCCEEDED` (`pkgutil --check-signature` + `codesign --verify --deep --strict` valid), binary `806,240` B, SHA-256 `9735d5263c67526118521f4b842c563f2a1fc40f7227394e2aec78d72daa5573`, uploaded `2026-12-07T15:57:44Z` (`621d790f-2795-48ea-bed6-1634c337856c`, ASC `buildUploads` `PROCESSING`).
  - **Installed Mac TestFlight Build:** `/Applications/PhoneBox.app` (`0.1.0 (3)`, `io.binteca.phonebox`, `Contents/MacOS/PhoneBox` `806,512` B, SHA-256 `46274cb963b6eff939b4a23ddbeef081c619307dcfea46d43432e164147214d`, universal `x86_64 arm64`, `codesign --verify --deep --strict` valid) while `0.1.0 (5)` is in ASC `PROCESSING`, verified on `MacBook-Pro` (`Mac17,9`) with `0` crash reports.
- **Desktop Agent & Live Device Pairing (`2026-12-07`):**
  - Upstream `ersinkoc/phonebox` `v0.10.14+` merged (`f0bf23f5`) atop the `posix_spawn` macOS fork/orphan-port recovery fix (`e67f294d` `MacSpawn`), followed by `878602ac` restoring the OS-locked `com.huawei.webview` exemption (`major >= RunMajor (80)`) alongside upstream `#1255`'s `X-PhoneBox-WebView-Engine` handling and preserving `d432a182` `WAKE_LOCK`.
  - Self-contained single-file `osx-arm64` `PhoneBoxAgent 0.10.14` rebuilt with `.NET 10` (`net10.0`, `878602ac`), ad-hoc signed (`codesign --verify --strict` valid), and installed at `~/Library/Application Support/PhoneBox/app/PhoneBoxAgent` (SHA-256 `13d164f32b0f53a9443e656561cd0ad1fa2473b6ca0658b36b4e60ebba36ec99`) running via `~/Library/LaunchAgents/net.oxog.phonebox.agent.plist` (`libPhoneBoxMacSpawn.dylib` loaded, `updates.auto: false`, loopback `http://127.0.0.1:8765`, HTTPS listener on port `8766`, check code `404C ADCF`).
  - Huawei `7YZYD26618408999` (`HUAWEI MGA-LX3`) upgraded in-place to verified upstream `PhoneBox-0.10.14.apk` (`versionCode=68`, `versionName=0.10.14`, SHA-256 `0a82e8f987f4d6041c6404fc5f056c2ea2fdddc3247ae123110108f1e7649dcc`, signer `CN=PhoneBox, O=ersinkoc`); live `GET /api/info`, `GET /api/phones`, and `GET /api/lan` confirm `version: "0.10.14"`, `connected: true`, `via: "USB"`, `webView: "com.huawei.webview/14.0.2.322"`, `chromium: 99`, `webviewProblem: null`, `viewport: 802×360`, and LAN `:8766` active; attached iPhone `00008150-00041C591EF8401C` (`BintecaPhone`, `iPhone18,3`, `27.2.1`, build `24B156`) also confirmed (`idevice_id -l`), building on earlier `2026-12-03` Wi-Fi pairing (`id: bc9726984fa9`).
- **Unit & Script Tests (`2026-12-03` – `2026-12-07`):**
  - `agent/PhoneBox.Agent.Tests` (`dotnet test ... -c Release`, `878602ac`): `5,737/5,737` passed (`0` failed, `0` skipped, `3 m 34 s`, run with `SIGHUP=SIG_DFL` for `HangupGuardTests`).
  - Not run locally: Android Gradle / `tools/test-agent-stream.py` (no cached `kotlin-compiler-embeddable:2.0.21`; local Android builds forbidden on MacBook Pro per Estate Rules #52 & #60) and Playwright UI tests (`tools/ui-tests/node_modules` absent).
  - `scripts/test_testflight_apple.py` (`f0bf23f5`): `5/5` passed (`0.000s`).
  - `ios/PhoneBox/PhoneBoxKit` (`swift test`, `f0bf23f5`): `45/45` passed (`0` failures, `0.006 (0.009) s`; `0` warnings with `-warnings-as-errors` verified on `5fdc921`).
  - `macos/PhoneBox` (`PhoneBoxTests`, `xcodebuild test`, `f0bf23f5`): `13/13` passed against live local agent (`0` failures, `0.789 (0.794) s`).
  - **iOS Simulator XCUITest (`5fdc921` on `iPhone 18 Pro`):** Verified 44 pt safe-area reclaim in portrait (`y = 62.0`), hittable `⋯` button (`(344, 9, 44, 44)` portrait, `(812, 24, 44, 44)` landscape) opening `Paired computers`, and bottom `#dots` clearance.
- **JCDS Onboarding & Git:**
  - Onboarded via `jcds project-init` as `native_app` under `jolacorp`; `native-shell` (`8cf5485`) merged into `main`, branches cleaned up on `JolaCorp/phonebox`, and GitLab mirror `jolacorp/phonebox` (ID `131`) initialized and synced (`main` + `64` tags including `v0.10.11`–`v0.10.14`).

## Technical Architecture

- **Desktop Engine:** `.NET 10` (`agent/PhoneBox.Agent`, upstream `ersinkoc/phonebox`), loopback HTTP control/settings on `127.0.0.1:8765`, optional LAN/Tailscale/WireGuard HTTPS on port `8766` with self-signed pinned TLS certificate, and `usbmuxd` (`IosUsbBridge.cs`) / `adb reverse` phone transport.
- **Native macOS Shell:** SwiftUI + `WebKit` (`macos/PhoneBox`), Mac App Sandbox (`app-sandbox`, `network.client`, user-selected read-only file + app-scope bookmark for `agent.log`).
- **Native iOS Companion:** SwiftUI + `WKWebView` + `PhoneBoxKit` (`ios/PhoneBox`), Keychain token storage (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`), custom scheme `phonebox://localhost/www/`, and `PanelShim.js` bridge.

## Outstanding / Next

- Install iOS `0.1.0 (5)` and macOS `0.1.0 (5)` from TestFlight on iPhone & Mac once App Store Connect marks them **Ready to Test** (Rule #69; `/Applications/PhoneBox.app` currently runs `0.1.0 (3)`).
- Submit `0.1.0 (5)` (iOS and macOS) for App Store Review in App Store Connect (`https://appstoreconnect.apple.com/apps/6842184618`) in Google Chrome using [docs/APP-STORE-RELEASE.md](docs/APP-STORE-RELEASE.md).
- Custom-signed fork Android CI APK (with `d432a182` `WAKE_LOCK`) still awaits estate Android keystore & `vm-linux/arch-desktop` GitLab CI runner authorization per estate Rules #52 and #60.
- Track future upstream `ersinkoc/phonebox` releases (`0.10.15+`) when ready for next release bump (`build 6+`); `config.json` `updates.auto` is `false` so auto-updates do not overwrite our patched `MacSpawn` + Huawei WebView exemption `PhoneBoxAgent`.
