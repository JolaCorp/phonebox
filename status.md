# PhoneBox — Project Status

- **Updated:** 2026-12-15
- **JCDS Kind:** `native_app` (`disabled: true`, suite `jolacorp`, `"released": true` for TestFlight `0.1.0`)
- **Repository:** `https://github.com/JolaCorp/phonebox` (`main` at `5f033415`, synced with tags `v0.11.0`, `v0.11.1`; upstream `https://github.com/ersinkoc/phonebox` currently has `v0.11.3` available)
- **GitLab Mirror:** `jolacorp/phonebox` (ID `131`, `git@gitlab.binteca.io:jolacorp/phonebox.git`, local tracking ref at `dd84f20d`; live sync pending WireGuard `binteca` connection)

## What Is Done & Verified (2026-12-15, `Mac17,14`)

- **Wireless-Only + VPN Transport (`5f033415`, upstream `v0.11.1` base):**
  - Kept USB / cable (`adb reverse`, `usbmuxd`), wired Ethernet, and bare cellular disabled (`wifiOnly: true` in `/api/info`).
  - Enabled **Wi-Fi, Tailscale (`100.64.0.0/10`), Tacete (`100.64.0.0/10`), and WireGuard (RFC 1918 & `100.64.0.0/10` on tunnel adapters)** across:
    - **Desktop Agent (`agent/PhoneBox.Agent/Lan.cs`, `Program.cs`, `settings.html`, `i18n.js`):** Ranks Wi-Fi RFC 1918 addresses first, followed by Tailscale/Tacete `100.64.0.0/10` and WireGuard/VPN RFC 1918, excluding wired Ethernet, USB LAN, Docker/virtual bridges, and loopback; Kestrel binds all detected Wi-Fi + VPN IPs.
    - **Android Companion (`android/app/src/main/java/net/oxog/phonebox/deskpanel/AgentLink.kt`, `strings.xml`):** `PairLink.isLocalAddress` accepts RFC 1918 and `100.64.0.0/10` (while keeping `/24` LAN subnet scan strictly RFC 1918), adds VPN-aware `TransportRoute` selection (`WIFI` first on local Wi-Fi subnet, `VPN` first for `100.64/10` and non-local VPN subnets, blocking bare cellular), and preserves unknown-POST safety.
    - **iOS Companion & `PhoneBoxKit` (`PairLink.swift`, `WirelessPathPolicy.swift`, `PinnedSession.swift`, `UnpairedView.swift`, `PairingService.swift`, `project.yml`):** `PairLink.isLocalAddress` accepts RFC 1918 and `100.64.0.0/10`; `PinnedSession` uses `WirelessPathPolicy` with `NWPathMonitor` + `getifaddrs` VPN interface inspection so Wi-Fi and active VPNs (even over 5G/LTE) work while bare cellular and wired Ethernet are rejected (`SUPPORTS_MACCATALYST: NO`, `SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD: NO` preserved).
    - **macOS Shell (`OverviewView.swift`, `PairView.swift`, READMEs):** Updated copy for Wi-Fi & VPN (`Tailscale`, `Tacete`, `WireGuard`).
- **Live Desktop Agent (`PhoneBoxAgent 0.11.1` on `Mac17,14`):**
  - Rebuilt self-contained `osx-arm64` binary, ad-hoc signed (`--identifier net.oxog.phonebox.agent`), installed at `~/Library/Application Support/PhoneBox/app/PhoneBoxAgent` (SHA-256 `5406dc671bf8230913dc34a57a6b3cd32e7ea08a12f6069d48ed143ff71302bb`), running via `~/Library/LaunchAgents/net.oxog.phonebox.agent.plist`.
  - Live `lsof` + `GET /api/info` + `GET /api/lan` confirm listeners on `127.0.0.1:8765`, **`192.168.0.167:8766`** (Wi-Fi), and **`100.115.54.52:8766`** (Tailscale), `wifiOnly: true`, `active: true`, `hosts: ["192.168.0.167","100.115.54.52"]`, `portProblem: null`, and `/api/settings` `.lan` redacts `panelKey`.
  - Isolated ephemeral-port smoke test (`~/Harness/agent-out/phonebox/wifi-vpn/smoke/verify.py`) verified TLS certificate pin matching, `/api/pair/start` -> `/api/pair/claim`, `GET /api/state` (`200 OK`) over both `192.168.0.167` and `100.115.54.52`, and `403` rejection on mismatched device IDs.
  - Quotas (`/api/quotas`): `codex` and `antigravity` active; `claude` reports unauthenticated on `Mac17,14` (`claude auth status` `loggedIn: false`).
- **Automated Verification (`2026-12-15`, `Mac17,14`):**
  - `PhoneBox.Agent.Tests` (`dotnet test -c Release`, `SIGHUP=SIG_DFL`): **`6,978/6,978` passed** (`0` failed, `0` skipped, `4 m 26 s`).
  - `node --check` on `i18n.js` & `main.js` (`0`); `tools/check-release.py` (`0.11.1; 163 widgets; 33 templates; 25 interface variants`); `scripts/test_testflight_apple.py` (`5/5`).
  - `ios/PhoneBox/PhoneBoxKit` (`swift test`): **`46/46` passed** (`0` failures, `0.008 s`).
  - `ios/PhoneBox`: `xcodegen generate` + unsigned `iOS Simulator` build (`** BUILD SUCCEEDED **`).
  - `macos/PhoneBox`: `xcodegen generate` + ad-hoc sandboxed `PhoneBoxMacTests` (`13/13` passed, `0` failures, `0.422 s`).
  - `jcds standards` (`✓ phonebox conforms to the estate standard`) & `jcds gitlab guard check` (`✓ no secret files tracked`).
- **Apple Apps (`io.binteca.phonebox`, App ID `6842184618`, Team `7H64C3G53A`):**
  - Historical ASC uploads remain at iOS `0.1.0 (9)` (`9d6d43da`, `2026-12-08`) and macOS `0.1.0 (5)` (`f0bf23f5`, `2026-12-07`); iOS `0.1.0 (10)` (`41ffeb0c`) is archived locally only.
  - Current `Mac17,14` host has `0 valid identities found` in `security find-identity` and no Xcode account signed in (`IDEProvisioningTeams` missing), so signed iOS (`0.1.0 (11)`) & macOS (`0.1.0 (6)`) TestFlight builds/uploads are blocked until Xcode Accounts re-auth.
- **Android & GitLab Arch CI (`jolacorp/phonebox`, Runner `#37`):**
  - `jcds gitlab doctor` unreachable (`gitlab.binteca.io` `i/o timeout`) while WireGuard `binteca` is down. Local Android unit tests and Gradle APK builds are not run on Mac per Rules #52 & #60.
  - Attached Huawei `7YZYD26618408999` (`HUAWEI MGA-LX3`) currently has upstream-signed `0.10.20 (74)` (`net.oxog.phonebox.deskpanel`); upgrading to fork CI-signed `0.11.1 (76)` requires WireGuard up -> `jcds gitlab sync` -> Runner `#37` `android` + manual `sign-android` -> uninstall upstream APK and install `panel.apk`.

## Technical Architecture

- **Desktop Engine:** `.NET 10` (`agent/PhoneBox.Agent`, upstream `ersinkoc/phonebox` `v0.11.1`), loopback HTTP control/settings on `127.0.0.1:8765`, wireless/VPN HTTPS on port `8766` (Wi-Fi RFC 1918 + Tailscale/Tacete `100.64.0.0/10` + WireGuard RFC 1918) with self-signed pinned TLS certificate and per-device tokens.
- **Native macOS Shell:** SwiftUI + `WebKit` (`macos/PhoneBox`), Mac App Sandbox (`app-sandbox`, `network.client`, user-selected read-only file + app-scope bookmark for `agent.log`).
- **Native iOS Companion:** SwiftUI + `WKWebView` + `PhoneBoxKit` (`ios/PhoneBox`), Keychain token storage (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`), custom scheme `phonebox://localhost/www/`, `PanelShim.js`, and `NWPathMonitor` + `getifaddrs` Wi-Fi/VPN gating.

## Outstanding / Next

- Bring WireGuard up (`sudo wg-quick up binteca`), push `main` to GitLab (`jcds gitlab sync /Users/mziwamadoda/Projects/JolaCorp/phonebox --apply`), verify Runner `#37` `agent` & `android` jobs, play manual `sign-android`, and install `panel.apk` (`0.11.1 (76)`) on Huawei `7YZYD26618408999` (after uninstalling upstream-signed `0.10.20 (74)`).
- Sign into Xcode → Settings → Accounts on `Mac17,14` for Team `7H64C3G53A`, then build & upload iOS `0.1.0 (11)` and macOS `0.1.0 (6)` via `scripts/testflight-apple.py --platform both --verify-export --upload` and install from TestFlight (Rule #69).
- Optional on `Mac17,14`: run `claude` to sign in for the Claude quota card, and decide when to sync upstream `ersinkoc/phonebox` `v0.11.3`.
- Submit `0.1.0` for App Store Review in Google Chrome (`https://appstoreconnect.apple.com/apps/6842184618`) using [docs/APP-STORE-RELEASE.md](docs/APP-STORE-RELEASE.md).
