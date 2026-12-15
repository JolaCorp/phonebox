# PhoneBox — Roadmap & Release Plan

## Phase 1 — Native Apple Shells & TestFlight (`0.1.0`) [Complete]

- [x] Build native SwiftUI macOS shell (`macos/PhoneBox`) around `PhoneBoxAgent`.
- [x] Configure iOS companion (`ios/PhoneBox`) under Team `7H64C3G53A` and Bundle ID `io.binteca.phonebox`.
- [x] Archive, verify, and upload iOS & macOS `0.1.0 (2)`–`(3)`, iOS `(4)`–`(9)`, and macOS `(5)` to App Store Connect TestFlight (`adamId` `6842184618`).
- [x] Onboard into JCDS (`native_app`, `jolacorp`), complete initial `PREGOLIVE.md`, and set up GitLab mirror `jolacorp/phonebox` (ID `131`).

## Phase 2 — Upstream `v0.11.1`, Wireless-Only + VPN Transport (`5f033415`) [Verified Locally]

- [x] Merge upstream `ersinkoc/phonebox` `v0.11.1` (`5df05fb4`), enforce wireless-only panel connections (no USB/cable, no wired Ethernet, no bare cellular), and add **Tailscale (`100.64.0.0/10`), Tacete (`100.64.0.0/10`), and WireGuard (RFC 1918 & `100.64.0.0/10`)** support across desktop agent (`Lan.cs`, `Program.cs`, `settings.html`, `i18n.js`), Android (`AgentLink.kt`, `strings.xml`), iOS (`PairLink.swift`, `WirelessPathPolicy.swift`, `PinnedSession.swift`), and macOS (`OverviewView.swift`, `PairView.swift`).
- [x] Stand up protected Arch GitLab CI pipeline (`.gitlab-ci.yml`, `scripts/ci-arch.sh`, Runner `#37`).
- [x] Verify `6,978/6,978` `.NET` agent tests, `46/46` `PhoneBoxKit` Swift tests, `13/13` macOS `PhoneBoxTests`, unsigned iOS Simulator build, `tools/check-release.py`, `scripts/test_testflight_apple.py`, `jcds standards`, and `jcds gitlab guard check` on `Mac17,14`.
- [x] Rebuild and install live `PhoneBoxAgent 0.11.1` (`5406dc671bf8230913dc34a57a6b3cd32e7ea08a12f6069d48ed143ff71302bb`) bound on `192.168.0.167:8766` (Wi-Fi) and `100.115.54.52:8766` (Tailscale), and verify isolated TLS-pinned pairing + `/api/state` across both addresses.
- [x] Push `main` (`5f033415`) and `v0.11.0`/`v0.11.1` tags to GitHub `fork` (`JolaCorp/phonebox`).

## Phase 3 — CI Android Build, Apple TestFlight `0.11.1` Builds & App Store Release [Next]

- [ ] Bring WireGuard `binteca` up (`sudo wg-quick up binteca`), push `main` via `jcds gitlab sync /Users/mziwamadoda/Projects/JolaCorp/phonebox --apply`, verify Runner `#37` `agent` + `android` jobs, trigger manual `sign-android`, uninstall upstream `0.10.20 (74)` from Huawei `7YZYD26618408999`, and install fork-signed `panel.apk` (`0.11.1 (76)`).
- [ ] Sign into Xcode → Settings → Accounts on `Mac17,14` (Team `7H64C3G53A`), then build, verify, and upload iOS `0.1.0 (11)` and macOS `0.1.0 (6)` via `python3 scripts/testflight-apple.py --platform both --verify-export --upload` and install via TestFlight (Rule #69).
- [ ] Optional on `Mac17,14`: sign into `claude` CLI (`claude`) for Claude quota tracking, and track upstream `ersinkoc/phonebox` `v0.11.3` for the next sync.
- [ ] Capture platform screenshots, populate App Store metadata/Review Notes from [docs/APP-STORE-RELEASE.md](docs/APP-STORE-RELEASE.md), and submit `0.1.0` for App Review in Google Chrome (`https://appstoreconnect.apple.com/apps/6842184618`).
