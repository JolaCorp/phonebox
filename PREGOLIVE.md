# PhoneBox Release Acceptance (`PREGOLIVE.md`)

Release scope: **`io.binteca.phonebox`** (`adamId` `6842184618`, Team `7H64C3G53A`), **v0.1.0 (build 2 accepted on device; build 3 uploaded to App Store Connect)** for **iOS** and **macOS**.

## Automated Tests & Build Verification (2026-12-03, `Mac17,9`)

- [x] **Python release script tests (`8cf5485`):** `python3 -m unittest scripts/test_testflight_apple.py` — `5` tests passed (`OK`).
- [x] **iOS Swift package tests (`8cf5485` & `8e919ff`):** `swift test --package-path ios/PhoneBox/PhoneBoxKit` — `33` tests passed, `0` failures (`0` unexpected).
- [x] **macOS unit & sandbox live-agent tests (`8cf5485` & `8e919ff`):** `xcodebuild test -project macos/PhoneBox/PhoneBox.xcodeproj -scheme PhoneBox -destination 'platform=macOS,arch=arm64'` — `13` tests passed (`PhoneBoxMacTests`, including `testSandboxedLoopbackURLSessionAndWKWebViewLoadLiveAgent`), `0` failures (`0` unexpected).
- [x] **Signed iOS TestFlight archive & upload (`0.1.0 (2)`, source `8cf5485`):** `ios/PhoneBox/build.noindex/PhoneBox.xcarchive` (`arm64`, archived `2026-12-02T22:22:11Z`, uploaded to App Store Connect `2026-12-02T22:24:15Z`, distribution ID `b165b496-9715-4285-bae2-bf7c66efcffa`); `codesign --verify --deep --strict` exit `0`; `PhoneBox.app/PhoneBox` `580,304` B, SHA-256 `789f0af72b4d016b64ecc67d290b8d9c7b9c7d5b930479d5250fead16a4087c2`.
- [x] **Signed macOS TestFlight archive & upload (`0.1.0 (2)`, source `8cf5485`):** `macos/PhoneBox/build.noindex/PhoneBox.xcarchive` (`x86_64`, `arm64`; archived `2026-12-02T22:24:27Z`, uploaded to App Store Connect `2026-12-02T22:26:36Z`, distribution ID `8239687f-a804-4dc5-9413-939255942c17`); `codesign --verify --deep --strict` exit `0`; `PhoneBox.app/Contents/MacOS/PhoneBox` `806,240` B, SHA-256 `bca9dfec8534a311217d201692e9fd58800b765bbb432a1e9c23d96d725349ac`.
- [x] **Signed iOS TestFlight archive, export & upload (`0.1.0 (3)`, source `8e919ff931a6a47a4edb69071c85b86124912bdb`):** `ios/PhoneBox/build.noindex/PhoneBox.xcarchive` (`arm64`), `--verify-export` `EXPORT SUCCEEDED`, SHA-256 `9e57677fcbe98b6fcc933ae80c6d57ee3fd0a50ef91100dedac11b7433726dc4`, uploaded to App Store Connect `2026-12-03T18:21:09Z` (`success`, `0` errors, distribution ID `8bbbfaef-6b43-4d7d-99a5-5e0411ee43cd`).
- [x] **Signed macOS TestFlight archive, export & upload (`0.1.0 (3)`, source `8e919ff931a6a47a4edb69071c85b86124912bdb`):** `macos/PhoneBox/build.noindex/PhoneBox.xcarchive` (`x86_64,arm64`), `--verify-export` `EXPORT SUCCEEDED`, SHA-256 `874d9d6572ac18eae777f11bbcfab48b51e09848492956bf278b25ad716d0ead`, uploaded to App Store Connect `2026-12-03T18:24:36Z` (`success`, `0` errors, distribution ID `e67c8558-fafe-4411-8b3d-e1e128c6d527`).
- [x] **Privacy & App Sandbox compliance:** `PrivacyInfo.xcprivacy` checked on both iOS and macOS (`NSPrivacyTracking = false`, empty `NSPrivacyCollectedDataTypes`, `NSPrivacyAccessedAPICategoryUserDefaults` reason `CA92.1`); macOS sandbox entitlements checked (`app-sandbox`, `network.client`, `files.user-selected.read-only`, `files.bookmarks.app-scope`); `ITSAppUsesNonExemptEncryption = false`.
- [x] **Repository, GitLab mirror & artifact hygiene:** `jcds gitlab guard check` reports `0` tracked secret files; `0` `Packaging.log` files in tree; `jolacorp/phonebox` (ID `131`) created and synced cleanly via `jcds gitlab sync --apply` (`59/59` refs).

## Physical Device & Live Runtime Acceptance (2026-12-03)

- [x] **TestFlight macOS installation (`/Applications/PhoneBox.app` `0.1.0 (2)`):** `io.binteca.phonebox`, `codesign --verify --deep --strict` exit `0`, `Contents/MacOS/PhoneBox` `806,512` B, SHA-256 `4729f31edf9355ec067caad8a65989ebb8b7e91130cb910a1dc8f399a94ca7d3`.
- [x] **macOS desktop app launch & live agent attach:** Launched `/Applications/PhoneBox.app` (PID `45746`, `System Events` `frontmost: true`, `1` window, `0` crash reports) attaching to `PhoneBoxAgent` `0.10.9` (`127.0.0.1:8765`, LAN HTTPS `:8766`, check code `404C ADCF`).
- [x] **Physical iPhone pairing acceptance:** Operator Charles paired his iPhone with the MacBook Pro and confirmed pairing success (`2026-12-03`); live `GET http://127.0.0.1:8765/api/phones` returned `id="bc9726984fa9"`, `model="iOS 27.2.1 iPhone"`, `via="Wi-Fi"` (alongside `HUAWEI MGA-LX3` via `USB`).

## Pending Operator / Downstream Gates

- [ ] **TestFlight install of `0.1.0 (3)` (Rule #69):** Once App Store Connect processes build `3` to **Ready to Test**, install `0.1.0 (3)` from TestFlight on Mac & iPhone.
- [ ] **App Store Connect public release submission:** Operator reviews metadata, uploads platform screenshots, and submits `0.1.0` (`3` once Ready to Test, or `2`) for iOS & macOS in Google Chrome at `https://appstoreconnect.apple.com/apps/6842184618` using [docs/APP-STORE-RELEASE.md](docs/APP-STORE-RELEASE.md).
- [ ] **Optional upstream sync:** Review upstream `ersinkoc/phonebox` changes after `ca6c102` (such as agent `0.10.9`) before bumping to a future `0.1.1` / `1.0.0` (`build 4+`).
