# PhoneBox — Roadmap & Release Plan

## Phase 1 — Native Apple Shells & TestFlight (`0.1.0`) [Complete]

- [x] Build native SwiftUI macOS shell (`macos/PhoneBox`) around `PhoneBoxAgent`.
- [x] Configure iOS companion (`ios/PhoneBox`) under Team `7H64C3G53A` and Bundle ID `io.binteca.phonebox`.
- [x] Archive, verify, and upload iOS and macOS `0.1.0 (2)` (`8cf5485`) to App Store Connect TestFlight (`adamId` `6842184618`).
- [x] Verify TestFlight macOS install on `MacBook-Pro` (`Mac17,9`) and live iPhone Wi-Fi pairing (`iOS 27.2.1 iPhone`).
- [x] Fast-forward `main` to `native-shell`, clean up merged branches, onboard into JCDS (`native_app`), complete `PREGOLIVE.md`, and sync GitLab mirror `jolacorp/phonebox` (ID `131`).
- [x] Archive, verify local export (`--verify-export`), and upload iOS and macOS `0.1.0 (3)` from `8e919ff` to App Store Connect TestFlight.

## Phase 2 — TestFlight Build 3 Install & App Store Connect Public Release (`0.1.0`) [Next]

- [ ] Install `0.1.0 (3)` from TestFlight on Mac & iPhone once Ready to Test (Rule #69).
- [ ] Capture and upload platform App Store screenshots (iPhone 6.7"/6.9" and macOS desktop sizes).
- [ ] Populate App Privacy, Export Compliance, URLs, and App Review Notes from [docs/APP-STORE-RELEASE.md](docs/APP-STORE-RELEASE.md) in App Store Connect (`https://appstoreconnect.apple.com/apps/6842184618`).
- [ ] Submit iOS and macOS `0.1.0` for App Review.

## Phase 3 — Upstream Sync & Next Build (`0.1.1` / `1.0.0`, `build 4+`)

- [ ] Review and merge upstream `ersinkoc/phonebox` updates (`0.10.9+`) cleanly onto `JolaCorp/phonebox` `main`.
- [ ] Bump marketing/build version (`--build-number 4` or higher) and validate via `cd /Users/mziwamadoda/Projects/JolaCorp/phonebox && python3 scripts/testflight-apple.py --platform both --build-number 4 --verify-export --upload`.
- [ ] Keep GitLab mirror `jolacorp/phonebox` synchronized with `JolaCorp/phonebox` `main`.
