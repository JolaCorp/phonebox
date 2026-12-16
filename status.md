# PhoneBox — Project Status

- **Updated:** 2026-12-16
- **JCDS Kind:** `native_app` (`disabled: true`, suite `jolacorp`, `"released": true` for TestFlight `0.1.0`)
- **Repository:** `https://github.com/JolaCorp/phonebox` (`main` merged upstream `v0.11.6` `acee7a21` at `dd5cf890`, synced with tags `v0.11.0`–`v0.11.6`)
- **GitLab Mirror:** `jolacorp/phonebox` (ID `131`, `git@gitlab.binteca.io:jolacorp/phonebox.git`, local tracking ref at `dd84f20d`; live sync pending WireGuard `binteca` connection on `Mac17,14`)

## What Is Done & Verified (2026-12-16, `Mac17,14`)

- **Upstream `v0.11.2`–`v0.11.6` Merge (`acee7a21` -> `dd5cf890`) + Wireless-Only VPN Transport:**
  - Merged all upstream `v0.11.4` (`a8d13cfc`, commit `cc4dd442`) and `v0.11.6` (`acee7a21`, commit `dd5cf890`) mobile, panel, and agent updates (browser panel `#41`, paste pairing link `#988`, plugins stages 1–3 `#40`, safe graphics mode `#1674`, OpenCode DB sessions, sub pages `#1668`, rings of pages, opt-in direct Wi-Fi standby `#1704`, Now playing skip buttons & phone media player switcher, Audio devices + Output icons, `PreferredWifiHosts`, iOS sub-frame navigation guard in `PanelView.swift`, and `agy usage --json` support for `agy >= 1.5.22`).
  - Preserved USB/cable (`adb reverse`, `usbmuxd`), wired Ethernet, and bare cellular disabled (`wifiOnly: true` in `/api/info`, `deviceEntries: []`) and retained **Wi-Fi, Tailscale (`100.64.0.0/10`), Tacete (`100.64.0.0/10`), and WireGuard (RFC 1918 & `100.64.0.0/10`)** across:
    - **Desktop Agent (`Lan.cs`, `Program.cs`, `RequestGate.cs`, `PhoneRegistry.cs`, `Config.cs`, `QuotaMonitor.cs`, `settings.html`, `i18n.js`):** Kestrel binds only detected Wi-Fi + VPN IPs (`Lan.Addresses()`); added `Lan.HasUnboundAddresses` so `/api/lan` reports `restartNeeded: true` when a new Wi-Fi/VPN interface comes up after agent start; wired `BrowserPanel` (`Lan.AdvertisedAddresses(lan.ExtraHosts)`) and `PluginStore`/`OutputIcons` cleanly; kept Setup Guide defaulted to Wi-Fi/VPN only and `settings.html` free of ADB DOM references.
    - **Android Companion (`AgentLink.kt`, `MainActivity.kt`, `StandbyPolicy.kt`, `AgentLinkRouteTest.kt`, `strings.xml`):** Kept `AgentLink.Route { WIFI, NONE }` (no `Route.USB`), combined upstream `PreferredWifiHosts` (`preferredHosts.order/remember/forget`) inside our Wi-Fi/VPN `routesFor(host)` routing loop, removed duplicate `TransportRoute` declarations outside `AgentLink.Companion`, integrated `SafeGraphics`, `PairingClipboard`, `StandbyPolicy.WIFI_DATA` (adapted for wireless-only `Route`), and `PhoneMediaModel` alongside `ScreenKeepAwakePolicy` and `WebViewHeader.isOsLockedWebView` (`window.__phoneboxOsWebView`).
    - **iOS Companion & `PhoneBoxKit` (`PairLink.swift`, `WirelessPathPolicy.swift`, `PinnedSession.swift`, `PanelView.swift`, `project.yml`):** Preserves RFC 1918 + `100.64.0.0/10` pairing, `NWPathMonitor` + `getifaddrs` Wi-Fi/VPN tunnel gating (blocking bare cellular and wired Ethernet), `PanelView` sub-frame navigation block, and `SUPPORTS_MACCATALYST: NO` / `SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD: NO` (Rule #74).
    - **Arch CI (`scripts/ci-arch.sh`):** Updated Gradle 8.11.1 wrapper download to try `services.gradle.org` first and fall back to `repo.huaweicloud.com` with SHA-256 verification.
- **Live Desktop Agent (`PhoneBoxAgent 0.11.6` on `Mac17,14`):**
  - Published self-contained `osx-arm64` single-file binary (`dd5cf890`), ad-hoc signed (`--identifier net.oxog.phonebox.agent`, `codesign --verify --strict`), installed at `~/Library/Application Support/PhoneBox/app/PhoneBoxAgent` (SHA-256 `3bd6fba27d400e8fb43f31c707d493ffe557836e79a5f36693fab9237004beb6`), restarted via `net.oxog.phonebox.agent` (`PID 16857`).
  - Live `lsof` + `GET /api/info` + `GET /api/lan` confirm listeners strictly on `127.0.0.1:8765`, **`192.168.43.97:8766`** (Wi-Fi), and **`100.115.54.52:8766`** (Tailscale), `version: "0.11.6"`, `wifiOnly: true`, `active: true`, `restartNeeded: false`, `hosts: ["192.168.43.97","100.115.54.52"]`, `portProblem: null`, `devices: []`, `deviceEntries: []`, and `.lan.panelKey` redacted in `/api/settings`.
  - Isolated ephemeral-port smoke test (`~/Harness/agent-out/phonebox/wifi-vpn/smoke/verify.py`) verified TLS certificate pin matching, `/api/pair/start` -> `/api/pair/claim`, `GET /api/state` (`200 OK`) across both `192.168.43.97` and `100.115.54.52` (port `64363`), and `403` rejection on mismatched device ID.
- **Automated Verification (`2026-12-16`, `Mac17,14`):**
  - `PhoneBox.Agent.Tests` (`dotnet test -c Release`, `SIGHUP=SIG_DFL`): **`7,663/7,663` passed** (`0` failed, `0` skipped, `4 m 23 s`).
  - `node --check` on every `www/*.js` and `www/widgets/*.js` (`0`); `python3 -B tools/check-release.py` PASS (`0.11.6; Android metadata; 164 widgets; 34 templates; README/demo counts`, `25 interface variants`); `scripts/test_testflight_apple.py` (`5/5` OK).
  - `ios/PhoneBox/PhoneBoxKit` (`swift test`): **`46/46` passed** (`0` failures, `0.007 s`).
  - `ios/PhoneBox`: `xcodegen generate` + unsigned `iOS Simulator` build (`** BUILD SUCCEEDED **`).
  - `macos/PhoneBox`: `xcodegen generate` + ad-hoc sandboxed `PhoneBoxMacTests` (**`13/13` passed**, `0` failures, `0.466 s`, `** TEST SUCCEEDED **`).
  - `jcds standards` (`✓ phonebox conforms to the estate standard`) & `jcds gitlab guard check` (`✓ no secret files tracked`).
- **Apple Apps (`io.binteca.phonebox`, App ID `6842184618`, Team `7H64C3G53A`):**
  - Historical ASC uploads remain at iOS `0.1.0 (9)` (`9d6d43da`, `2026-12-08`) and macOS `0.1.0 (5)` (`f0bf23f5`, `2026-12-07`); iOS `0.1.0 (10)` (`41ffeb0c`) is archived locally only.
  - Current `Mac17,14` host has `0 valid identities found` in `security find-identity` and no Xcode account signed in (`IDEProvisioningTeams` missing), so signed iOS (`0.1.0 (11)`) & macOS (`0.1.0 (6)`) TestFlight builds/uploads are blocked until Xcode Accounts re-auth (or running on `MziMacBookPro` `Mac17,9`, Rule #75).
- **Android & GitLab Arch CI (`jolacorp/phonebox`, Runner `#37`):**
  - `jcds gitlab doctor` unreachable (`gitlab.binteca.io` `i/o timeout`) while WireGuard `binteca` is down on `Mac17,14`. Local Android unit tests and Gradle APK builds are not run on Mac per Rules #52 & #60 (`testDebugUnitTest`/`assembleRelease` unverified until Runner `#37` runs).
  - Attached Huawei `7YZYD26618408999` (`HUAWEI MGA-LX3`) remains on upstream-signed `0.10.20 (74)` (`net.oxog.phonebox.deskpanel`, `adb reverse --list` empty). Note: `jolacorp/phonebox` currently has no project-level `PHONEBOX_ANDROID_SIGNING_CREDENTIAL` set and `vars set-project` requires `MziMacBookPro`.
- **Tailscale / `.int` Split-DNS Diagnosis (`Mac17,14`):**
  - `dig @100.100.100.100 intranet.int` -> `172.29.82.117` and `gitlab.binteca.io` -> `100.88.99.104` work over Tailscale, and HTTPS is reachable (`intranet.int` `301`, `gitlab.binteca.io` `200`). However, `/etc/resolver/*` overrides Tailscale Split DNS with only `nameserver 172.29.82.1`, causing `ERR_NAME_NOT_RESOLVED` while WireGuard `binteca` is down.

## Technical Architecture

- **Desktop Engine:** `.NET 10` (`agent/PhoneBox.Agent`, upstream `ersinkoc/phonebox` `v0.11.6`), loopback HTTP control/settings on `127.0.0.1:8765`, wireless/VPN HTTPS on port `8766` (Wi-Fi RFC 1918 + Tailscale/Tacete `100.64.0.0/10` + WireGuard RFC 1918) with self-signed pinned TLS certificate and per-device tokens.
- **Native macOS Shell:** SwiftUI + `WebKit` (`macos/PhoneBox`), Mac App Sandbox (`app-sandbox`, `network.client`, user-selected read-only file + app-scope bookmark for `agent.log`).
- **Native iOS Companion:** SwiftUI + `WKWebView` + `PhoneBoxKit` (`ios/PhoneBox`), Keychain token storage (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`), custom scheme `phonebox://localhost/www/`, `PanelShim.js`, `PanelView` sub-frame guard, and `NWPathMonitor` + `getifaddrs` Wi-Fi/VPN gating.

## Outstanding / Next

- Bring WireGuard up on `Mac17,14` (`sudo wg-quick up binteca`), sync `main` to GitLab (`jcds gitlab sync /Users/mziwamadoda/Projects/JolaCorp/phonebox --apply`), verify Runner `#37` `agent` & `android` jobs, configure `PHONEBOX_ANDROID_SIGNING_CREDENTIAL` from `MziMacBookPro` (`jcds gitlab vars set-project jolacorp/phonebox PHONEBOX_ANDROID_SIGNING_CREDENTIAL --vault apps/phonebox-dev-android-signing --environment phonebox/android-signing --apply`), play manual `sign-android`, uninstall upstream `0.10.20 (74)` from Huawei `7YZYD26618408999`, and install fork-signed `panel.apk` (`0.11.6 (81)`).
- Sign into Xcode → Settings → Accounts for Team `7H64C3G53A` (or run on `MziMacBookPro` `Mac17,9`), then build & upload iOS `0.1.0 (11)` and macOS `0.1.0 (6)` via `python3 scripts/testflight-apple.py --platform both --verify-export --upload` and install from TestFlight (Rule #69).
- Submit `0.1.0` for App Store Review in Google Chrome (`https://appstoreconnect.apple.com/apps/6842184618`) using [docs/APP-STORE-RELEASE.md](docs/APP-STORE-RELEASE.md).
