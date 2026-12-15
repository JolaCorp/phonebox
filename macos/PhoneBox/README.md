# PhoneBox for macOS (native shell)

A SwiftUI app around the PhoneBox desktop agent. The agent stays the engine; the app gives it a window, a menu
bar item and native pairing.

- **Overview**: agent status and version, connected Wi-Fi / VPN panels with their device IDs, Wi-Fi & VPN listener status.
- **Pair a Phone**: asks the agent for a one-time pairing link and shows it as a QR code with the check code.
  Use a new code for each phone. The link is never displayed or copied, and leaving the screen withdraws the code.
- **Settings**: the agent's own settings page inside the window. Links to other sites open in the browser.
- **Log**: the tail of `~/Library/Application Support/PhoneBox/agent.log`.
- **Menu bar**: status, connected phones, pair, settings, restart, quit.

## The agent

The app attaches to an agent already answering on `127.0.0.1:8765` (for example the one `setup.sh` starts at
login via `net.oxog.phonebox.agent.plist`).

- **TestFlight / Mac App Store builds (default):** signed with the Mac App Sandbox (`Support/PhoneBox.entitlements`,
  network client + user-selected read-only log file bookmark). `scripts/embed-agent.sh` skips embedding the
  unsandboxable `.NET` `PhoneBoxAgent` binary so App Store Connect accepts the package; start the desktop agent
  separately with `setup.sh`.
- **Non-sandboxed local builds:** set `PHONEBOX_EMBED_AGENT=1`, clear `CODE_SIGN_ENTITLEMENTS`, and set
  `ENABLE_APP_SANDBOX=NO` to copy the agent into `PhoneBox.app/Contents/Resources/agent` from
  `$PHONEBOX_AGENT_DIR`, else `~/Library/Application Support/PhoneBox/app`. If none answers on `127.0.0.1:8765`, a
  non-sandboxed build starts the bundled copy with `--no-menu-bar` and stops it with SIGTERM when quitting.

## Build & TestFlight

Requires Xcode 15+ and XcodeGen. Bundle ID `io.binteca.phonebox`, Team `7H64C3G53A`, macOS 14+.

```sh
python3 ../../scripts/testflight-apple.py --platform macos --verify-export                 # test + archive + local .pkg signing check
python3 ../../scripts/testflight-apple.py --platform both --build-number 2 --upload        # test + archive + upload iOS & macOS build 2
```

## Notes

- TestFlight builds require the App Store Connect app record for `io.binteca.phonebox` (with iOS and macOS enabled)
  under team `7H64C3G53A`.
- Inside the Mac App Sandbox, the Log view prompts once with **Select agent.log…** to grant read-only access to
  `~/Library/Application Support/PhoneBox/agent.log` and stores a security-scoped bookmark for subsequent launches.
- Start-at-login for the desktop engine remains managed by the LaunchAgent from `setup.sh`.
- Settings is the agent's web page, not native controls.
