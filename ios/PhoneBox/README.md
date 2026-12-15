# PhoneBox for iOS (experimental)

An initial iOS companion app for PhoneBox. It pairs with the same desktop agent as the Android app and shows
the same web panel, inside a SwiftUI shell and a `WKWebView`.

There are no releases for this app; it is built from source. The panel is **not** duplicated: the Xcode build
copies `android/app/src/main/assets/www` into `PhoneBox.app/www`, so the Android app remains the single source of
the panel, its widgets and its translations.

## Requirements

- macOS with Xcode 16 or newer (iOS 15+ simulator or device; this includes iPhone 8, whose latest iOS is 16)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)
- A Wi-Fi connection to the same private network as the desktop agent, or an active Tailscale, Tacete, or WireGuard VPN tunnel to the computer.

## Build

```sh
brew install xcodegen
cd ios/PhoneBox
xcodegen generate
open PhoneBox.xcodeproj
```

Choose the **PhoneBox** scheme and an iPhone simulator, then Run. From the command line:

```sh
cd ios/PhoneBox
xcodegen generate
xcodebuild \
  -project PhoneBox.xcodeproj \
  -scheme PhoneBox \
  -configuration Debug \
  -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO \
  build
```

The app is at `build/Build/Products/Debug-iphonesimulator/PhoneBox.app`.

For a physical device, open the project in Xcode, select your team under **Signing & Capabilities**, pick the
device and Run. The generated `Info.plist` already carries the camera and local-network usage descriptions.

The Xcode project, the generated `Support/Info.plist` and the build directory are ignored by git; `project.yml`
is the checked-in definition.

### Tests without Xcode

`PhoneBoxKit` is a small Swift package with the parsing and proxy rules, so the tests need only a Swift
toolchain (the macOS workflow runs them):

```sh
swift test --package-path ios/PhoneBox/PhoneBoxKit
```

They cover both pairing-link forms (`https://ersinkoc.github.io/phonebox/pair/#…` and
`phonebox://pair?…`), the allowed private IPv4 ranges, the check code, the `/agent/*` proxy
allowlist (panel header, read-only images, methods and traversal attempts), and the USB handshake lines.

## Pairing

1. On the computer, open PhoneBox settings (tray icon, or <http://127.0.0.1:8765>) and turn on
   **General → Wi-Fi & VPN → Allow Wi-Fi & VPN panels**, then Save and restart the
   agent if asked.
2. Choose **Pair a phone over Wi-Fi or VPN**. The settings page shows a QR code, the computer's name and a short
   check code (the first 8 hex characters of the TLS certificate fingerprint, e.g. `A1B2 C3D4`).
3. In the iOS app, tap **Scan the pairing QR code** and scan it. On the Simulator (no camera) use
   **Paste a pairing link** instead.
4. Confirm the computer's name and that the app's check code matches the one on the computer, then tap
   **Pair**.

The app then verifies the computer's TLS certificate against the fingerprint from the QR code, sends the
one-time pairing code to `POST /api/pair/claim`, checks the fingerprint in the answer again, and stores the
computer's name, addresses, port, certificate fingerprint and token in the iOS Keychain. Codes work once and
expire after five minutes.

iOS asks for **Local Network** access the first time; allow it, or every request to a LAN address fails.
Private IPv4 addresses (10/8, 172.16/12, 192.168/16) and Tailscale/Tacete (100.64/10) are the only ones the app
accepts from a pairing link.

The panel's options button (top-right `⋯`) shows the paired computer, its fingerprint and check code, and offers **Forget this computer**, which deletes the Keychain item.

The pairing screens use compact-width spacing on iPhones and scroll vertically on shorter displays such as the
iPhone 8's 375 × 667 point screen.

For several phones, generate a fresh single-use code on the computer for each one. Each installation sends its own device ID. The desktop **Phones** settings let you name, configure, and disconnect each panel.

## How the panel is served

- The panel's files are served from the app bundle under the private origin `phonebox://localhost/www/…` by a
  `WKURLSchemeHandler`. A custom scheme gives the page a normal-looking origin, so its ES modules load.
- The panel's `fetch('/agent/api/…')` calls go through a document-start shim (`PanelShim.js`) to a native
  `WKScriptMessageHandlerWithReply`. WebKit refuses `fetch()` to custom schemes, which is why the shim exists.
  Only the main frame may call the handler, and only with a per-launch bridge key, so a sandboxed Custom HTML
  widget iframe cannot use the proxy.
- Images (`/agent/api/art`, icons, covers, wallpaper) are loaded through the scheme handler; they cannot carry
  the panel header, so GET requests for the same read-only image endpoints the Android shell allows are
  accepted without it.
- `AgentClient` tries only the paired Wi-Fi addresses,
  and adds `Authorization: Bearer <token>`, `X-PhoneBox-App`, `X-PhoneBox-Device` and `X-PhoneBox-Model`,
  keeps query strings and methods, and returns the agent's status, content type and body unchanged. Only
  `GET` and `POST` are forwarded; redirects are treated as errors, like on Android.
- The token and certificate pin exist only in native code. The WebView never receives either.

## Security notes

- The agent's certificate is self-signed, so identity is the SHA-256 pin from the pairing link. A connection is
  accepted only when the leaf certificate matches it; otherwise the handshake is cancelled and no pairing code
  or request body is sent. There is no fallback to the system trust store.
- No App Transport Security exception is declared. TLS is never disabled globally and no broad arbitrary-load
  exception exists.
- The answer's `fingerprint` is compared with the link's before the token is stored; a mismatch discards the
  token and shows an error.
- Pairing only happens after the user confirms the computer name and check code.
- The Keychain item uses `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` (not migrated by backups) and is
  the only storage for the token. Nothing is logged.
- The proxy refuses anything that is not `/agent/*` and rejects path traversal and percent-encoded dots/slashes.

## Current limitations

- **Several computers, one on screen.** Pair more from the panel's `⋯` → **Pair another computer**; the list there
  shows a computer when tapped (your pick) and swipes one away to forget it. When the computer on screen has answered
  nothing for 30 s, the app asks the others on their Wi-Fi addresses (backing off up to a minute while
  nobody answers) and shows the first that answers; while it shows another computer than your pick, it asks the pick
  every 15 s and goes back to it once it answers. A dual-boot PC paired once from each operating system therefore
  follows whichever one is running. A request is never resent to another computer. The Android page overview is not
  implemented.
- **Wi-Fi and VPN (Tailscale, Tacete, WireGuard) only.** Leaving Wi-Fi without an active VPN stops panel traffic until Wi-Fi or a VPN returns; bare cellular, wired Ethernet, and USB are blocked.
- **No live event stream.** The panel falls back to polling (`/agent/api/state`), so updates are slower than
  the Android stream, and features that rely on the stream (some spectrums, push events) update less often.
- **Android bridge compatibility is selective.** The iOS panel exposes the app version, system 12/24-hour preference,
  paired-computer switching, trackpad input and the phone's own battery (level and charging; iOS reports no
  temperature or charger type) through a keyed native bridge. Features without exact public iOS equivalents remain
  unavailable: light/proximity sensors, screen brightness, dictation, haptics, notification buzz, volume-key page flipping, screen pinning, home-screen role, forced orientation and
  Wake-on-LAN.
- **On iOS 15 widgets don't scale fully.** Safari 15 has no container queries or container units (they came in
  Safari 16), so, as on an Android WebView older than Chrome 105, small widgets keep details they would hide and
  some sizes don't follow the widget. The panel itself runs: keep its code free of syntax Safari 15 rejects, such
  as regex lookbehind (`(?<=`, `(?<!`, Safari 16.4), which stops `main.js` from loading at all.
- The panel does not force landscape on iPhone; every orientation is allowed and the panel lays itself out.
- The app is a foreground panel. iOS suspends it in the background; polling resumes when it is frontmost.
- A `phonebox://pair?…` link opened from another app launches PhoneBox and lands on the check-code
  confirmation, but only while the pairing screen is showing (first pairing, or **Pair another computer**).
  With a panel on screen the link is ignored; open **Pair another computer** first.
- The app icon is the desktop icon on a full-bleed square; there are no dark or tinted variants yet.
- Use TestFlight for builds of this fork.

## Layout

```
ios/PhoneBox/
├── project.yml                 XcodeGen definition
├── PhoneBoxKit/                pairing/proxy rules + tests (Swift package)
└── PhoneBox/
    ├── PhoneBoxApp.swift       app entry point
    ├── RootView.swift          panel shell and computer options
    ├── UnpairedView.swift      unpaired screen, QR and paste flows
    ├── PairConfirmationView.swift
    ├── Pairing/                claim flow, Keychain-backed store, QR scanner
    ├── Networking/             pinned URLSession, agent client, device headers
    ├── USB/                    unused legacy relay source
    ├── Panel/                  scheme handler, fetch bridge, WKWebView host
    └── Resources/PanelShim.js  routes /agent fetches to native code
```
