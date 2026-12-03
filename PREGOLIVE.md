# PhoneBox Release Acceptance (`PREGOLIVE.md`)

Release scope: **`io.binteca.phonebox`** (`adamId` `6842184618`, Team `7H64C3G53A`), **v0.1.0 (build 2)** for **iOS** and **macOS** on source commit `8cf548508d75b9cd9e1d0a7b09f78cd6e1441247`.

## Automated Tests & Build Verification (2026-12-03, `Mac17,9`)

- [x] **Python release script tests:** `python3 -m unittest scripts/test_testflight_apple.py` — `5` tests passed (`OK`).
- [x] **iOS Swift package tests:** `swift test --package-path ios/PhoneBox/PhoneBoxKit` — `33` tests passed, `0` failures (`0` unexpected).
- [x] **macOS unit & sandbox live-agent tests:** `xcodebuild test -project macos/PhoneBox/PhoneBox.xcodeproj -scheme PhoneBox -destination 'platform=macOS,arch=arm64'` — `13` tests passed (`PhoneBoxMacTests`, including `testSandboxedLoopbackURLSessionAndWKWebViewLoadLiveAgent`), `0` failures (`0` unexpected).
- [x] **Signed iOS TestFlight archive & upload (`0.1.0 (2)`):** `ios/PhoneBox/build.noindex/PhoneBox.xcarchive` (`arm64`, archived `2026-12-02T22:22:11Z`, uploaded to App Store Connect `2026-12-02T22:24:15Z`, distribution ID `b165b496-9715-4285-bae2-bf7c66efcffa`); `codesign --verify --deep --strict` exit `0`; `PhoneBox.app/PhoneBox` `580,304` B, SHA-256 `789f0af72b4d016b64ecc67d290b8d9c7b9c7d5b930479d5250fead16a4087c2`.
- [x] **Signed macOS TestFlight archive & upload (`0.1.0 (2)`):** `macos/PhoneBox/build.noindex/PhoneBox.xcarchive` (`x86_64`, `arm64`; archived `2026-12-02T22:24:27Z`, uploaded to App Store Connect `2026-12-02T22:26:36Z`, distribution ID `8239687f-a804-4dc5-9413-939255942c17`); `codesign --verify --deep --strict` exit `0`; `PhoneBox.app/Contents/MacOS/PhoneBox` `806,240` B, SHA-256 `bca9dfec8534a311217d201692e9fd58800b765bbb432a1e9c23d96d725349ac`.
- [x] **Privacy & App Sandbox compliance:** `PrivacyInfo.xcprivacy` checked on both iOS and macOS (`NSPrivacyTracking = false`, empty `NSPrivacyCollectedDataTypes`, `NSPrivacyAccessedAPICategoryUserDefaults` reason `CA92.1`); macOS sandbox entitlements checked (`app-sandbox`, `network.client`, `files.user-selected.read-only`, `files.bookmarks.app-scope`); `ITSAppUsesNonExemptEncryption = false`.
- [x] **Repository & artifact hygiene:** `jcds gitlab guard check` reports `0` tracked secret files; `0` `Packaging.log` files in tree.

## Physical Device & Live Runtime Acceptance (2026-12-03)

- [x] **TestFlight macOS installation (`/Applications/PhoneBox.app`):** `0.1.0 (2)` (`io.binteca.phonebox`), `codesign --verify --deep --strict` exit `0`, `Contents/MacOS/PhoneBox` `806,512` B, SHA-256 `4729f31edf9355ec067caad8a65989ebb8b7e91130cb910a1dc8f399a94ca7d3`.
- [x] **macOS desktop app launch & live agent attach:** Launched `/Applications/PhoneBox.app` (PID `45746`, `System Events` `frontmost: true`, `1` window, `0` crash reports) attaching to `PhoneBoxAgent` `0.10.9` (`127.0.0.1:8765`, LAN HTTPS `:8766`, check code `404C ADCF`).
- [x] **Physical iPhone pairing acceptance:** Operator Charles paired his iPhone with the MacBook Pro and confirmed pairing success (`2026-12-03`); live `GET http://127.0.0.1:8765/api/phones` returned `id="bc9726984fa9"`, `model="iOS 27.2.1 iPhone"`, `via="Wi-Fi"` (alongside `HUAWEI MGA-LX3` via `USB`).

## Pending Operator / Downstream Gates

- [ ] **App Store Connect public release submission:** Operator reviews metadata, uploads platform screenshots, and submits `0.1.0 (2)` (iOS & macOS) in Google Chrome at `https://appstoreconnect.apple.com/apps/6842184618` using [docs/APP-STORE-RELEASE.md](docs/APP-STORE-RELEASE.md).
- [ ] **GitLab mirror push (`jolacorp/phonebox`):** Verify `git@gitlab.binteca.io:jolacorp/phonebox.git` SSH sync completes once port `22` on `172.29.82.1` is reachable.
- [ ] **Optional upstream sync:** Review upstream `ersinkoc/phonebox` changes after `ca6c102` (such as agent `0.10.9`) before bumping to a future `0.1.1` / `1.0.0` (`build 3`).
