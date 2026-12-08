# PhoneBox — App Store Connect Submission Kit (`io.binteca.phonebox`)

Direct App Store Connect record: **<https://appstoreconnect.apple.com/apps/6842184618>**  
(Open in **Google Chrome** per Estate Rule #71.)

## Release Identity & Verified Builds

| Field | Value |
|---|---|
| **App Name** | PhoneBox |
| **Bundle ID** | `io.binteca.phonebox` |
| **Apple App ID (`adamId`)** | `6842184618` |
| **Team ID** | `7H64C3G53A` |
| **Platforms** | iOS (15.0+) and macOS (14.0+, Universal `x86_64` + `arm64`) |
| **Version / Build** | iOS `0.1.0 (9)` from `9d6d43da` on TestFlight (`0.1.0 (10)` from `41ffeb0c` archived & locally verified awaiting Xcode Apple Account re-auth for upload) · macOS `0.1.0 (5)` from `f0bf23f5` on TestFlight |
| **iOS Archive Binary SHA-256 (`0.1.0 (10)` local)** | `764f4b34ebdd061c6a7302d4e191380a89b62e052ad69000141ea822ecfd9a09` (`arm64`, `651,808` B, `--verify-export` `EXPORT SUCCEEDED`; `--upload` blocked on missing Xcode Accounts keychain credential for `49910D26-2C5F-42AC-8C3B-920CBD298008`, and JCDS vault `keys/apple-app-store-connect-api-key` lacks `ASC_ISSUER_ID`) |
| **iOS Archive Binary SHA-256 (`0.1.0 (9)` uploaded)** | `c28934db6deb03ecb11089c89bcf32958920858c75f8a24c1843616a46a3c031` (`arm64`, `651,808` B, uploaded `2026-12-08T12:18:10Z`, UUID `60de4431-1833-4b72-90c5-dc899d21b412`) |
| **macOS Archive Binary SHA-256 (`0.1.0 (5)`)** | `9735d5263c67526118521f4b842c563f2a1fc40f7227394e2aec78d72daa5573` (`x86_64,arm64`, `806,240` B, uploaded `2026-12-07T15:57:44Z`, UUID `621d790f-2795-48ea-bed6-1634c337856c`) |
| **Prior Builds** | `0.1.0 (8)` (`e90b0448`): iOS `62a35398e82bc6fd68af18f8dd200b03696ce6285f01eb50c2c219f10708b757` (`arm64`, `651,808` B, uploaded `2026-12-07T21:38:33Z`, UUID `04550247-ebba-4988-9f63-faad0120145a`) · `0.1.0 (7)` (`2d745d27`): iOS `d452a457a46c6ca469265eb4b1ca1d1a8089467a4b52eacfb83aa7af7372067c` (`arm64`, `651,808` B, uploaded `2026-12-07T20:30:51Z`, UUID `c56900ca-dbda-4afe-a476-7d268cda3973`) · `0.1.0 (6)` (`dc570f7a`): iOS `4bf3eeb0be7e5a3769cef34f8cdcbe0cec947a6e4b0352210b88ba5efd4c385e` (`arm64`, `651,808` B, uploaded `2026-12-07T18:37:17Z`, UUID `1bf097dd-e6ff-4e59-ae5b-d7cbed7dbd54`) · `0.1.0 (5)` (`f0bf23f5`): iOS `4180cde843e4ab9931dbe7be3d0d53077195296be56cc49f02f65367762c6f84` (`arm64`, `632,624` B, uploaded `2026-12-07T15:53:16Z`, UUID `76f13e9f-68a7-4a9c-aed1-36fc44c2bac8`) · `0.1.0 (4)` (`5fdc921`): iOS `d1a1d751b7cc56ef5cdf7c58790409d026853677eead1e0685505fe69688697d` (`arm64`, `581,488` B, uploaded `2026-12-03T21:41:53Z`) · `0.1.0 (3)` (`8e919ff`): iOS `9e57677fcbe98b6fcc933ae80c6d57ee3fd0a50ef91100dedac11b7433726dc4` (uploaded `2026-12-03T18:21:09Z`), macOS `874d9d6572ac18eae777f11bbcfab48b51e09848492956bf278b25ad716d0ead` (`x86_64,arm64`, uploaded `2026-12-03T18:24:36Z`) · `0.1.0 (2)` (`8cf5485`): iOS `789f0af72b4d016b64ecc67d290b8d9c7b9c7d5b930479d5250fead16a4087c2` (`580,304` B), macOS `bca9dfec8534a311217d201692e9fd58800b765bbb432a1e9c23d96d725349ac` (`806,240` B) |

If uploading `build 10` (`41ffeb0c`) after re-authenticating Xcode → Settings → Accounts, or building `build 11+` later, run from `Mac17,9`:

```sh
cd /Users/mziwamadoda/Projects/JolaCorp/phonebox && python3 scripts/testflight-apple.py --platform ios --build-number 10 --verify-export --upload
```

---

## Metadata & Store Listing

- **Primary Category:** Utilities
- **Support URL:** `https://github.com/JolaCorp/phonebox`
- **Privacy Policy URL:** `https://github.com/JolaCorp/phonebox/blob/main/PRIVACY.md`
- **Marketing URL (optional):** `https://github.com/JolaCorp/phonebox`
- **License / Copyright:** `PhoneBox is MIT licensed. Native shell by Binteca.`
- **Pricing:** Free (`$0.00`)

### Promotional Text (170 chars max)

> Turn an iPhone or iPad into a customizable local desk panel for your computer — live system metrics, media controls, AI session status, and shortcuts over Wi-Fi or USB.

### Description

> PhoneBox turns your iPhone or iPad into a full-screen desk panel for your computer, running entirely on your local network or over USB — no PhoneBox account, cloud relay, telemetry, or analytics required.
>
> Key features:
> - **Local PC & Mac Monitoring:** CPU, GPU, memory, disk, network throughput, and ping widgets.
> - **Media & Controls:** Now Playing artwork, transport controls, volume, and customizable shortcut buttons.
> - **AI & Developer Workflows:** Live session status, quotas, and webhook/automation widgets hosted by your desktop agent.
> - **Private Local Pairing:** Scan a one-time QR code (or paste a `phonebox://pair` link) with certificate-fingerprint verification and Keychain token storage. Once paired over Wi-Fi or Tailscale, USB connections automatically reuse the same pinned TLS session.
>
> **macOS Companion App:** Provides a native window and menu bar item for the free open-source PhoneBox desktop agent (`127.0.0.1:8765`), with one-click QR pairing, settings access, and read-only log inspection.

### Keywords (100 chars max)

> `desk panel,system monitor,mac companion,media controller,shortcuts,dashboard,local network,widgets`

---

## Export Compliance & App Privacy

- **Export Compliance:** Answer **No** to using non-exempt encryption (`ITSAppUsesNonExemptEncryption = false` is set in both iOS and macOS `Info.plist`).
- **App Privacy (`PrivacyInfo.xcprivacy` & `PRIVACY.md`):**
  - **Data Collection:** **No, we do not collect data from this app** (`NSPrivacyTracking = false`, `NSPrivacyCollectedDataTypes = []`).
  - **Required Reason API (`PrivacyInfo.xcprivacy`):** `NSPrivacyAccessedAPICategoryUserDefaults` — Reason **`CA92.1`** (app-only preferences, such as saved log-bookmark / panel state).

---

## Permissions & Entitlements Rationale

- **iOS Camera (`NSCameraUsageDescription`):** Used solely to scan the one-time pairing QR code shown by the PhoneBox desktop agent.
- **iOS Local Network (`NSLocalNetworkUsageDescription`):** Used to connect directly over HTTPS (certificate-pinned) to the user's paired computer on the local LAN or Tailscale.
- **macOS App Sandbox (`macos/PhoneBox/Support/PhoneBox.entitlements`):**
  - `com.apple.security.app-sandbox = true`
  - `com.apple.security.network.client = true` — Connects to the locally running PhoneBox desktop agent on `127.0.0.1:8765`.
  - `com.apple.security.files.user-selected.read-only = true` & `com.apple.security.files.bookmarks.app-scope = true` — Lets the user explicitly select and view `~/Library/Application Support/PhoneBox/agent.log` read-only across launches.

---

## App Review Notes (Copy-Paste)

### iOS App Review Notes

> PhoneBox is a local-network companion app and does not use user accounts, cloud logins, or servers operated by the developer.
>
> To review pairing and live panel rendering:
> 1. Install the free open-source PhoneBox desktop agent on a Mac on the same local network (`curl -fsSL https://raw.githubusercontent.com/ersinkoc/phonebox/main/setup.sh | bash`, source at https://github.com/JolaCorp/phonebox) or launch PhoneBox on macOS alongside the desktop agent.
> 2. Open PhoneBox settings at http://127.0.0.1:8765, enable Wi-Fi & Tailscale under Settings -> General, save, and restart the agent if prompted.
> 3. Click "Pair a phone over Wi-Fi" to display the one-time QR code and 8-character check code.
> 4. In the iOS app, grant Camera and Local Network permissions when prompted, scan the QR code, confirm the check code matches, and tap Pair.

### macOS App Review Notes (Important — Companion Architecture)

> PhoneBox for macOS is a sandboxed SwiftUI companion UI (window + menu bar controller) for the open-source PhoneBox desktop agent (https://github.com/JolaCorp/phonebox), which runs as a separate user process on http://127.0.0.1:8765.
>
> Note on Mac App Review: Because the macOS app runs inside the Mac App Sandbox and communicates over loopback (`127.0.0.1:8765`) with the separately installed PhoneBox desktop agent (`setup.sh`), please ensure the desktop agent is running during review (it requires no account or login). If reviewers launch PhoneBox.app without the background agent running, the Overview tab explicitly displays instructions to start the desktop agent (`setup.sh`) on `127.0.0.1:8765`, and the Log tab prompts for a user-selected read-only file bookmark (`agent.log`).

---

## Screenshots Checklist (Manual in App Store Connect)

Reference layouts exist in `docs/screenshots/` for inspiration, but App Store Connect requires exact device-resolution screenshots captured from the live iOS and macOS apps:

- **iOS:** iPhone 6.9" (`1320×2868` or `1290×2796`) / 6.7" display screenshots (unpaired QR pairing screen + connected live panel pages).
- **macOS:** 16:10 desktop screenshots (`1280×800`, `1440×900`, `2560×1600`, or `2880×1800`) showing Overview, Pair a Phone (QR code), Settings, and Log view.
