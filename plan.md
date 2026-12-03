# PhoneBox — Roadmap & Release Plan

## Phase 1 — Native Apple Shells & TestFlight (`0.1.0 (2)`) [Complete]

- [x] Build native SwiftUI macOS shell (`macos/PhoneBox`) around `PhoneBoxAgent`.
- [x] Configure iOS companion (`ios/PhoneBox`) under Team `7H64C3G53A` and Bundle ID `io.binteca.phonebox`.
- [x] Archive, verify, and upload iOS and macOS `0.1.0 (2)` to App Store Connect TestFlight (`adamId` `6842184618`).
- [x] Verify TestFlight macOS install on `MacBook-Pro` (`Mac17,9`) and live iPhone Wi-Fi pairing (`iOS 27.2.1 iPhone`).
- [x] Fast-forward `main` to `native-shell`, clean up merged branches, onboard into JCDS (`native_app`), and complete `PREGOLIVE.md`.

## Phase 2 — App Store Connect Public Release (`0.1.0 (2)`) [Next]

- [ ] Capture and upload platform App Store screenshots (iPhone 6.7"/6.9" and macOS desktop sizes).
- [ ] Populate App Privacy, Export Compliance, URLs, and App Review Notes from [docs/APP-STORE-RELEASE.md](docs/APP-STORE-RELEASE.md) in App Store Connect (`https://appstoreconnect.apple.com/apps/6842184618`).
- [ ] Submit iOS and macOS `0.1.0 (2)` for App Review.

## Phase 3 — Upstream Sync & Next Build (`0.1.1` / `1.0.0`)

- [ ] Review and merge upstream `ersinkoc/phonebox` updates (`0.10.9+`) cleanly onto `JolaCorp/phonebox` `main`.
- [ ] Bump marketing/build version (`--build-number 3` or higher) and validate via `python3 scripts/testflight-apple.py --platform both --verify-export --upload`.
- [ ] Ensure GitLab mirror `jolacorp/phonebox` stays synchronized with `JolaCorp/phonebox` `main`.
