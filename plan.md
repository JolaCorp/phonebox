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
- [x] Restart `net.oxog.phonebox.agent` LaunchAgent on `Mac17,14` (`launchctl kickstart -k gui/501/net.oxog.phonebox.agent`), verify live `lsof` + `/api/info` + `/api/lan` + `verify.py` (`PASS smoke TLS+pair+state over hosts=['192.168.0.7', '100.115.54.52'] port=52121`), and upgrade `MziMacBookPro` (`Mac17,9`) to `PhoneBoxAgent 0.11.6` (`9db5efe6...`, per-IP `:8766` listeners `192.168.0.25`, `100.91.119.38`, `172.29.82.15`).
- [x] Push `main` (`2a14397f`) and `v0.11.2`–`v0.11.6` tags to GitHub `fork` (`JolaCorp/phonebox` via SSH).

## Phase 3 — CI Android Build, Apple TestFlight `0.1.0 (12)/(6)` Builds & App Store Release [In Progress]

- [x] Bring WireGuard `binteca` up, set `PHONEBOX_ANDROID_SIGNING_CREDENTIAL` (`env_var,protected,hidden`, `phonebox/android-signing`) from `MziMacBookPro`, fix `vm-linux/arch-desktop` `eth0` `MTUBytes=1230`, update `scripts/ci-arch.sh` (`2a14397f`), pass Runner `#37` pipeline `#11260` (`#67753` `agent`, `#67759` `android`, `#67755` `sign-android`, `panel.apk` SHA-256 `5eb02f38b06ea9b8ccb4c7b06d3bd693602b3350d9a62644d67e5b98f5d8635a`), uninstall upstream `0.10.20 (74)` from Huawei `7YZYD26618408999`, and stage/checksum-verify `PhoneBox-0.11.6.apk` at `/sdcard/Download/PhoneBox-0.11.6.apk`.
- [x] Fix `scripts/testflight-apple.py` (`4f560e9b`), harden iOS `PinnedSession.swift` & `PairingService.swift` (`2a14397f`), verify `5/5` live `iPhone 17` Simulator tests, and upload iOS `0.1.0 (12)` (`9ef02667...`) and macOS `0.1.0 (6)` (`d84e5c76...`) to App Store Connect TestFlight from `Mac17,14`.
- [ ] Approve tap-to-install of staged `/sdcard/Download/PhoneBox-0.11.6.apk` on Huawei `7YZYD26618408999` (EMUI `InstallStaging` blocked headless `adb install` twice), install iOS `0.1.0 (12)` & macOS `0.1.0 (6)` from TestFlight (Rule #69), confirm physical iPhone Wi-Fi/Tailscale pairing, capture platform screenshots, and submit `0.1.0` for App Store Review in Google Chrome (`https://appstoreconnect.apple.com/apps/6842184618`).
