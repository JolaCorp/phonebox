# PhoneBox for macOS (native shell)

A SwiftUI app around the PhoneBox desktop agent. The agent stays the engine; the app gives it a window, a menu
bar item and native pairing.

- **Overview**: agent status and version, the phones it has seen (USB or Wi-Fi), Wi-Fi & Tailscale state.
- **Pair a Phone**: asks the agent for a one-time pairing link and shows it as a QR code with the check code.
  The link is never displayed or copied, and leaving the screen withdraws the code.
- **Settings**: the agent's own settings page inside the window. Links to other sites open in the browser.
- **Log**: the tail of `~/Library/Application Support/PhoneBox/agent.log`.
- **Menu bar**: status, connected phones, pair, settings, restart, quit.

## The agent

The app attaches to an agent already answering on `127.0.0.1:8765` (for example the one `setup.sh` starts at
login). If none answers it starts the copy in `PhoneBox.app/Contents/Resources/agent` with `--no-menu-bar`, and
stops that copy with SIGTERM when the app quits. It never stops an agent it did not start.

`scripts/embed-agent.sh` copies the agent into the bundle at build time from `$PHONEBOX_AGENT_DIR`, else from
`~/Library/Application Support/PhoneBox/app`. The agent is not built here (that needs the .NET 10 SDK).

## Build

Requires Xcode 15+ and XcodeGen. Bundle ID `io.binteca.phonebox`, macOS 14+.

```sh
cd macos/PhoneBox
xcodegen generate
xcodebuild -project PhoneBox.xcodeproj -scheme PhoneBox -configuration Debug \
  -derivedDataPath build.noindex CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= build
open build.noindex/Build/Products/Debug/PhoneBox.app
```

## Not done yet

- No Developer ID signing, notarization or installer. A release build must sign the embedded agent with
  `Support/Agent.entitlements` under the hardened runtime; that path is untested.
- No start-at-login switch in the app. The launchd agent from `setup.sh` still does that job.
- The agent's own updater replaces the installed copy, not the copy inside the app bundle.
- Settings is the agent's web page, not native controls.
