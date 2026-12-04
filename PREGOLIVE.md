# PhoneBox Release Acceptance (`PREGOLIVE.md`)

Release scope: **`io.binteca.phonebox`** (`adamId` `6842184618`, Team `7H64C3G53A`), **v0.1.0 (build 2 accepted on device; macOS build 3 and iOS build 4 uploaded to App Store Connect)** for **iOS** and **macOS**.

## Automated Tests & Build Verification (2026-12-03, `Mac17,9`)

- [x] **Python release script tests (`8cf5485` & `5fdc921`):** `python3 -m unittest scripts/test_testflight_apple.py` — `5` tests passed (`OK`).
- [x] **iOS Swift package tests (`8cf5485`, `8e919ff`, & `5fdc921`):** `swift test --package-path ios/PhoneBox/PhoneBoxKit` — `45` tests passed on `5fdc921` (`0` warnings with `-warnings-as-errors`), `0` failures (`0` unexpected).
- [x] **macOS unit & sandbox live-agent tests (`8cf5485` & `8e919ff`):** `xcodebuild test -project macos/PhoneBox/PhoneBox.xcodeproj -scheme PhoneBox -destination 'platform=macOS,arch=arm64'` — `13` tests passed (`PhoneBoxMacTests`, including `testSandboxedLoopbackURLSessionAndWKWebViewLoadLiveAgent`), `0` failures (`0` unexpected).
- [x] **Signed iOS TestFlight archive & upload (`0.1.0 (2)`, source `8cf5485`):** `ios/PhoneBox/build.noindex/PhoneBox.xcarchive` (`arm64`, archived `2026-12-02T22:22:11Z`, uploaded to App Store Connect `2026-12-02T22:24:15Z`, distribution ID `b165b496-9715-4285-bae2-bf7c66efcffa`); `codesign --verify --deep --strict` exit `0`; `PhoneBox.app/PhoneBox` `580,304` B, SHA-256 `789f0af72b4d016b64ecc67d290b8d9c7b9c7d5b930479d5250fead16a4087c2`.
- [x] **Signed macOS TestFlight archive & upload (`0.1.0 (2)`, source `8cf5485`):** `macos/PhoneBox/build.noindex/PhoneBox.xcarchive` (`x86_64`, `arm64`; archived `2026-12-02T22:24:27Z`, uploaded to App Store Connect `2026-12-02T22:26:36Z`, distribution ID `8239687f-a804-4dc5-9413-939255942c17`); `codesign --verify --deep --strict` exit `0`; `PhoneBox.app/Contents/MacOS/PhoneBox` `806,240` B, SHA-256 `bca9dfec8534a311217d201692e9fd58800b765bbb432a1e9c23d96d725349ac`.
- [x] **Signed iOS TestFlight archive, export & upload (`0.1.0 (3)`, source `8e919ff931a6a47a4edb69071c85b86124912bdb`):** `ios/PhoneBox/build.noindex/PhoneBox.xcarchive` (`arm64`), `--verify-export` `EXPORT SUCCEEDED`, SHA-256 `9e57677fcbe98b6fcc933ae80c6d57ee3fd0a50ef91100dedac11b7433726dc4`, uploaded to App Store Connect `2026-12-03T18:21:09Z` (`success`, `0` errors, distribution ID `8bbbfaef-6b43-4d7d-99a5-5e0411ee43cd`).
- [x] **Signed macOS TestFlight archive, export & upload (`0.1.0 (3)`, source `8e919ff931a6a47a4edb69071c85b86124912bdb`):** `macos/PhoneBox/build.noindex/PhoneBox.xcarchive` (`x86_64,arm64`), `--verify-export` `EXPORT SUCCEEDED`, SHA-256 `874d9d6572ac18eae777f11bbcfab48b51e09848492956bf278b25ad716d0ead`, uploaded to App Store Connect `2026-12-03T18:24:36Z` (`success`, `0` errors, distribution ID `e67c8558-fafe-4411-8b3d-e1e128c6d527`).
- [x] **Signed iOS TestFlight archive, export & upload (`0.1.0 (4)`, source `5fdc921806f04b0a118a2fac88436bacc2a550d9`):** `ios/PhoneBox/build.noindex/PhoneBox.xcarchive` (`arm64`), `--verify-export` `EXPORT SUCCEEDED`, `PhoneBox.app/PhoneBox` `581,488` B, SHA-256 `d1a1d751b7cc56ef5cdf7c58790409d026853677eead1e0685505fe69688697d`, uploaded to App Store Connect `2026-12-03T21:41:53Z` (`success`, `0` errors, distribution ID `9a77b56d-7e96-4939-8ee9-57216f7bf49a`).
- [x] **iOS Simulator UI verification (`5fdc921` on `iPhone 18 Pro` paired with local `PhoneBoxAgent`):** Portrait (`402×874`) and landscape (`874×402`) XCUITests verified 44 pt safe-area view shift, hittable `Paired computers` button in unused safe area opening the sheet, and bottom page-dot clearance.
- [x] **Privacy & App Sandbox compliance:** `PrivacyInfo.xcprivacy` checked on both iOS and macOS (`NSPrivacyTracking = false`, empty `NSPrivacyCollectedDataTypes`, `NSPrivacyAccessedAPICategoryUserDefaults` reason `CA92.1`); macOS sandbox entitlements checked (`app-sandbox`, `network.client`, `files.user-selected.read-only`, `files.bookmarks.app-scope`); `ITSAppUsesNonExemptEncryption = false`.
- [x] **Repository, GitLab mirror & artifact hygiene:** `jcds gitlab guard check` reports `0` tracked secret files; `0` `Packaging.log` files in tree; `jolacorp/phonebox` (ID `131`) created and synced cleanly via `jcds gitlab sync --apply` (`59/59` refs).

## Physical Device & Live Runtime Acceptance (2026-12-03)

- [x] **TestFlight macOS installation (`/Applications/PhoneBox.app` `0.1.0 (2)`):** `io.binteca.phonebox`, `codesign --verify --deep --strict` exit `0`, `Contents/MacOS/PhoneBox` `806,512` B, SHA-256 `4729f31edf9355ec067caad8a65989ebb8b7e91130cb910a1dc8f399a94ca7d3`.
- [x] **macOS desktop app launch & live agent attach:** Launched `/Applications/PhoneBox.app` (PID `45746`, `System Events` `frontmost: true`, `1` window, `0` crash reports) attaching to `PhoneBoxAgent` `0.10.9` (`127.0.0.1:8765`, LAN HTTPS `:8766`, check code `404C ADCF`).
- [x] **Physical iPhone pairing acceptance:** Operator Charles paired his iPhone with the MacBook Pro and confirmed pairing success (`2026-12-03`); live `GET http://127.0.0.1:8765/api/phones` returned `id="bc9726984fa9"`, `model="iOS 27.2.1 iPhone"`, `via="Wi-Fi"` (alongside `HUAWEI MGA-LX3` via `USB`).

## Desktop Agent & Huawei EMUI WebView Fix (2026-12-04, `Mac17,9`)

- [x] **Upstream `v0.10.10` merge & WebView fix (`57161af`, `3c089bf`):** Merged `ersinkoc/phonebox` `v0.10.10` preserving local iOS/macOS/Android changes (`d432a18`) and fixed `WebViewDoctor` / `settings.html` / Android `WebViewHeader` for OS-locked `com.huawei.webview`.
- [x] **`PhoneBox.Agent.Tests` (`dotnet@10` `10.0.404` on `3c089bf`):** `4,943/4,943` passed (`0` failures, `0` skipped, including `24/24` `WebViewDoctorTests`, executed with `SIGHUP=SIG_DFL` for `HangupGuardTests`).
- [x] **Installed `osx-arm64` `PhoneBoxAgent 0.10.10`:** Published single-file binary to `~/Library/Application Support/PhoneBox/app/PhoneBoxAgent` (`codesign` ad-hoc clean, SHA-256 `7e62ea2443265f38874a3e1faf916ad85ffc180e6212e05d9f3e1c2b823c2c08`) and verified running via `net.oxog.phonebox.agent`.
- [x] **Live `HUAWEI MGA-LX3` USB acceptance (no GBox/GMS):** `GET http://127.0.0.1:8765/api/info` and `GET http://127.0.0.1:8765/api/phones` returned `version: "0.10.10"`, `HUAWEI MGA-LX3` over `USB` (`webView: "com.huawei.webview/14.0.2.322"`, `viewport: 802×360`), and `webviewProblem: null`, with `0` new `WebView:` warnings in `agent.log`.

## Pending Operator / Downstream Gates

- [ ] **TestFlight install of iOS `0.1.0 (4)` & macOS `0.1.0 (3)` (Rule #69):** Once App Store Connect processes iOS build `4` (and macOS build `3`) to **Ready to Test**, install from TestFlight on iPhone & Mac.
- [ ] **App Store Connect public release submission:** Operator reviews metadata, uploads platform screenshots, and submits `0.1.0` (`4` on iOS, `3` or `2` on macOS) for App Review in Google Chrome at `https://appstoreconnect.apple.com/apps/6842184618` using [docs/APP-STORE-RELEASE.md](docs/APP-STORE-RELEASE.md).
- [ ] **Android APK CI build (`vm-linux/arch-desktop`, Rules #52 & #60):** Build and install updated Android APK including `d432a18` (keep-awake) and `3c089bf` (`WebViewHeader` / `__phoneboxOsWebView`).
- [ ] **Future upstream sync (`0.10.11+`):** Track upstream `ersinkoc/phonebox` releases after `v0.10.10` before bumping Apple shells to `0.1.1` / `1.0.0` (`build 5+`).
