# PhoneBox — Roadmap & Release Plan

## Phase 1 — Native Apple Shells & TestFlight (`0.1.0`) [Complete]

- [x] Build native SwiftUI macOS shell (`macos/PhoneBox`) around `PhoneBoxAgent`.
- [x] Configure iOS companion (`ios/PhoneBox`) under Team `7H64C3G53A` and Bundle ID `io.binteca.phonebox`.
- [x] Archive, verify, and upload iOS and macOS `0.1.0 (2)` (`8cf5485`) to App Store Connect TestFlight (`adamId` `6842184618`).
- [x] Verify TestFlight macOS install on `MacBook-Pro` (`Mac17,9`) and live iPhone Wi-Fi pairing (`iOS 27.2.1 iPhone`).
- [x] Fast-forward `main` to `native-shell`, clean up merged branches, onboard into JCDS (`native_app`), complete `PREGOLIVE.md`, and sync GitLab mirror `jolacorp/phonebox` (ID `131`).
- [x] Archive, verify local export (`--verify-export`), and upload iOS and macOS `0.1.0 (3)` from `8e919ff` to App Store Connect TestFlight.
- [x] Reclaim the 44 pt iOS top toolbar strip into unused safe area (`PanelChromeLayout`), lift portrait page dots / add card clearance (`pb-ios-layout`), verify in `iPhone 18 Pro` Simulator, and upload iOS `0.1.0 (4)` from `5fdc921` to App Store Connect TestFlight (`--verify-export` `EXPORT SUCCEEDED`).

## Phase 2 — TestFlight Build Install & App Store Connect Public Release (`0.1.0`) [Next]

- [ ] Re-authenticate Xcode Accounts for Team `7H64C3G53A` (or supply `ASC_ISSUER_ID` beside Key ID `V9G3Q7RBA7` / `keys/apple-app-store-connect-api-key`), upload iOS `0.1.0 (10)` (`41ffeb0c`, `i18n.js` fix), and install from TestFlight on iPhone once App Store Connect marks it **Ready to Test** (Rule #69; `0.1.0 (9)` from `9d6d43da` is on TestFlight and `/Applications/PhoneBox.app` already runs `0.1.0 (5)`).
- [ ] Capture and upload platform App Store screenshots (iPhone 6.7"/6.9" and macOS desktop sizes).
- [ ] Populate App Privacy, Export Compliance, URLs, and App Review Notes from [docs/APP-STORE-RELEASE.md](docs/APP-STORE-RELEASE.md) in App Store Connect (`https://appstoreconnect.apple.com/apps/6842184618`).
- [ ] Submit iOS `0.1.0 (10)` (or `9`) and macOS `0.1.0 (5)` for App Review.

## Phase 3 — Upstream Sync (`0.10.20`), Crash/Quota Fixes, & Next Build (`build 10` / `11+`)

- [x] Merge upstream `ersinkoc/phonebox` `v0.10.10` (`57161af`) cleanly onto `JolaCorp/phonebox` `main`.
- [x] Land Android keep-awake (`d432a182`) and Huawei EMUI WebView fix (`3c089bf`), rebuild local `osx-arm64` `PhoneBoxAgent 0.10.10`, and verify live `HUAWEI MGA-LX3` connection (`webviewProblem: null`).
- [x] Merge upstream `ersinkoc/phonebox` `v0.10.14+` (`f0bf23f5`), land macOS `posix_spawn`/orphan-port fix (`e67f294d`), restore OS-locked `com.huawei.webview` exemption alongside `#1255` (`878602ac`), rebuild `PhoneBoxAgent 0.10.14` (`5,737/5,737` `.NET` tests), and upgrade Huawei `7YZYD26618408999` in-place to `PhoneBox-0.10.14.apk` (`versionCode=68`, `chromium: 99`, `webviewProblem: null`).
- [x] Archive, `--verify-export`, and upload iOS & macOS `0.1.0 (5)` from `f0bf23f5` via `python3 scripts/testflight-apple.py --platform both --build-number 5 --verify-export --upload`.
- [x] Fix iOS `NSGenericException` (`URLSession` invalidation) crash (`PinnedSession.swift`, `AgentClient.swift`, `PanelProxyHandler.swift`, `PanelSchemeHandler.swift`, `PanelView.swift`), `LastWorkingHost`/timeout failover, duplicate `.onOpenURL` (`UnpairedView.swift`), and `.large` detent (`Compat.swift`); verify on `iPhone 18 Pro` Simulator and upload iOS `0.1.0 (6)` (`dc570f7a`) to TestFlight (`--verify-export` `EXPORT SUCCEEDED`).
- [x] Restore Claude (`claude auth login`, `Max · Max 20x`) and Antigravity/Gemini (`agy 1.5.25` + macOS metadata-only Keychain check & `~/.local/bin/agy`, `Lan.cs` primary-LAN-first ordering, `_claudeCredsReadAt = 0` refresh reset, standalone `"gemini"` provider UI/config) quotas in `PhoneBoxAgent 0.10.14` (`5,741/5,741` `.NET` tests), and install `grok 2.0.13` CLI (`~/.local/bin/grok`).
- [x] Implement Grok CLI `cursor::session` (`grok usage --json`) quota support, automatic post-launch sign-in pickup across Grok/Claude/Antigravity, `POST /api/quotas/refresh`, and double-tap quota widget refresh (`2d745d27`, `5,755/5,755` `.NET` tests); rebuild live `PhoneBoxAgent 0.10.14` (`PID 72101`) with 4/4 live `/api/quotas` (`error: null`) and upload iOS `0.1.0 (7)` to TestFlight (`--verify-export` `EXPORT SUCCEEDED`).
- [x] Merge upstream `ersinkoc/phonebox` `v0.10.15`–`v0.10.18` (`e90b0448`, parents `b46cf217` & `cf34a2d6`, `5,810/5,810` `.NET` tests), rebuild live `PhoneBoxAgent 0.10.18` (`PID 36781` with `MacSpawn` + `MacMedia` + `Pasteboard`, `4/4` live `/api/quotas`), upgrade Huawei `7YZYD26618408999` in-place to verified upstream `PhoneBox-0.10.18.apk` (`versionCode=72`, `state.update: null`, `appUpdate: false`), and upload iOS `0.1.0 (8)` to TestFlight (`--verify-export` `EXPORT SUCCEEDED`).
- [x] Merge upstream `ersinkoc/phonebox` `v0.10.19`–`v0.10.20` (`9d6d43da`, parents `79aaeff2` & `395b0ed9`), fix missing `'Gemini'` catalog and `'Refreshing…'` panel translations in `android/app/src/main/assets/www/i18n.js` (`41ffeb0c`), fix Antigravity transient `Unavailable` 30 m lockout when keyring confirms signed-in plus parallel `RunUsagePassAsync` quota refreshes (`5,817/5,817` `.NET` tests, `13/13` `PhoneBoxMacTests`, `45/45` `PhoneBoxKit`), rebuild live `PhoneBoxAgent 0.10.20` (`e63d9cb7ccc65b9822c5c20052466b1b3bae3b1d187dd330804dd4a11ad18a14`, `POST /api/quotas/refresh` `6,646 ms`), upload iOS `0.1.0 (9)` (`9d6d43da`) to TestFlight, and locally archive + verify export of iOS `0.1.0 (10)` (`41ffeb0c`, awaiting Xcode Apple Account re-auth for upload).
- [x] Synchronize GitLab mirror `jolacorp/phonebox` (`ID 131`) and GitHub fork `JolaCorp/phonebox` with `main` and upstream tags (`70` tags through `v0.10.20`).
- [ ] Re-attach USB `adb` on Huawei `7YZYD26618408999` if live `dumpsys` / `adb reverse` confirmation of `0.10.20` over USB is desired (`0.10.20` was observed live over `Wi-Fi` prior to agent restart), or build custom-signed fork Android APK including `d432a182` `WAKE_LOCK` + `2d745d27` double-tap JS refresh + `41ffeb0c` `i18n.js` fix via `vm-linux/arch-desktop` GitLab CI once estate Android keystore & runner authorization are ready per Rules #52/#60.
- [ ] Upload iOS `0.1.0 (10)` (`41ffeb0c`) after Xcode Apple Account re-auth (`python3 scripts/testflight-apple.py --platform ios --build-number 10 --verify-export --upload`) or after supplying `ASC_ISSUER_ID`, and bump build (`--build-number 11` or higher) on future upstream releases (`0.10.21+`).
