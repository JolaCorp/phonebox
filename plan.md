# PhoneBox — Roadmap & Release Plan

## Phase 1 — Native Apple Shells & TestFlight (`0.1.0`) [Complete]

- [x] Build native SwiftUI macOS shell (`macos/PhoneBox`) around `PhoneBoxAgent`.
- [x] Configure iOS companion (`ios/PhoneBox`) under Team `7H64C3G53A` and Bundle ID `io.binteca.phonebox`.
- [x] Archive, verify, and upload iOS & macOS `0.1.0 (2)`–`(3)`, iOS `(4)`–`(9)`, and macOS `(5)` to App Store Connect TestFlight (`adamId` `6842184618`).
- [x] Onboard into JCDS (`native_app`, `jolacorp`), complete initial `PREGOLIVE.md`, and set up GitLab mirror `jolacorp/phonebox` (ID `131`).

## Phase 2 — Upstream `v0.11.6`, Wireless-Only + VPN Transport & Automatic/Manual Reconnect [Verified Locally]

- [x] Merge upstream `ersinkoc/phonebox` `v0.11.4` (`cc4dd442`) through `v0.11.6` (`acee7a21` -> `dd5cf890`), enforce wireless-only panel connections (no USB/cable, no wired Ethernet, no bare cellular), and retain **Tailscale (`100.64.0.0/10`), Tacete (`100.64.0.0/10`), and WireGuard (RFC 1918 & `100.64.0.0/10`)** support alongside `PreferredWifiHosts`, `BrowserPanel`, `PluginStore` stage 3, `OutputIcons`, `SafeGraphics`, `PairingClipboard`, `StandbyPolicy.WIFI_DATA`, `PhoneMediaModel`, `Lan.HasUnboundAddresses`, and `PanelView` sub-frame navigation guard.
- [x] Add automatic & manual Wi-Fi/VPN reconnect across panel web UI (`window.onNetworkChanged`, `#reconnectBtn`/`#ovReconnect`, 25 locales, all themes + e-ink), Android (`NetworkChangeTracker`, `PreferredWifiHosts.forgetHost`/`clear`, `AgentStream.reconnectNow` + off-main-thread socket/stream close, `Android.reconnect(key)`, Connection Settings Reconnect button), iOS (`HostSelector`, `WirelessPathPolicy` transitions, `PinnedSession.resetConnections()`, `AgentClient` failover/staggered GETs, `PanelShim`/`PanelNativeBridge`, **Reconnect now**), and desktop agent (`LanListener` dynamic Kestrel per-IP HTTPS rebinding + `Lan.MacWifiCache` retryable cache).
- [x] Update protected Arch GitLab CI pipeline (`.gitlab-ci.yml`, `scripts/ci-arch.sh` with `services.gradle.org` primary + `repo.huaweicloud.com` fallback, Runner `#37`).
- [x] Verify `7,685/7,685` `.NET` agent tests (including `22/22` `DynamicLanListenerTests`), `52/52` `PhoneBoxKit` Swift tests (`6` new `ReconnectTests`), unsigned iOS Simulator build, `node --check`, `tools/check-release.py` (`0.11.6; 164 widgets; 34 templates; 25 interface variants`), 25-locale Android XML & static Kotlin/API-21 audit, `check-workspace-hygiene.py`, and `jcds standards` on `Mac17,14`.
- [x] Rebuild, ad-hoc sign (`codesign --verify --strict`), and atomically install `osx-arm64` `PhoneBoxAgent 0.11.6` (`9db5efe618e3ed7e9b9dadde223686c0c6cdbf6d7dd6b6c90672d8e0a740692f`; backup of `dd5cf890` `3bd6fba2...` saved at `~/Harness/agent-out/phonebox/reconnect/previous.bin`).
- [ ] Restart `net.oxog.phonebox.agent` LaunchAgent (`launchctl kickstart -k gui/501/net.oxog.phonebox.agent`), verify live `lsof` + `/api/info` + `/api/lan` on `9db5efe6...`, and run `~/Harness/agent-out/phonebox/wifi-vpn/smoke/verify.py` (pending interactive permission approval).
- [x] Push `main` (`dd5cf890`) and `v0.11.2`–`v0.11.6` tags to GitHub `fork` (`JolaCorp/phonebox` via SSH).

## Phase 3 — CI Android Build, Apple TestFlight `0.11.6` Builds & App Store Release [Next]

- [ ] Bring WireGuard `binteca` up on `Mac17,14` (`sudo wg-quick up binteca`), push `main` via `jcds gitlab sync /Users/mziwamadoda/Projects/JolaCorp/phonebox --apply`, verify Runner `#37` `agent` + `android` jobs, configure `PHONEBOX_ANDROID_SIGNING_CREDENTIAL` on `MziMacBookPro`, trigger manual `sign-android`, uninstall upstream `0.10.20 (74)` from Huawei `7YZYD26618408999`, and install fork-signed `panel.apk` (`0.11.6 (81)`).
- [ ] Sign into Xcode → Settings → Accounts for Team `7H64C3G53A` (or run on `MziMacBookPro` `Mac17,9`), then build, verify, and upload iOS `0.1.0 (11)` and macOS `0.1.0 (6)` via `python3 scripts/testflight-apple.py --platform both --verify-export --upload` and install via TestFlight (Rule #69).
- [ ] Capture platform screenshots, populate App Store metadata/Review Notes from [docs/APP-STORE-RELEASE.md](docs/APP-STORE-RELEASE.md), and submit `0.1.0` for App Review in Google Chrome (`https://appstoreconnect.apple.com/apps/6842184618`).
