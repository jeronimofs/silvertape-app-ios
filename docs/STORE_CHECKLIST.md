# App Store Submission Checklist (§13 & §14)

Bundle ID: `br.dev.jeronimo.silvertape`  
Target Pricing: Paid (`US$ 0.99–1.00`, no ads, no IAP, no telemetry)

## 1. Privacy & Export Compliance
- [x] `PRIVACY.md` published and matches app behavior.
- [x] `Sources/SilverTape/Resources/PrivacyInfo.xcprivacy` added (`NSPrivacyTracking = false`, `NSPrivacyCollectedDataTypes = []`, `UserDefaults` `CA92.1`).
- [x] `INFOPLIST_KEY_ITSAppUsesNonExemptEncryption: NO` configured in `project.yml`.
- [x] OAuth tokens stored in Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`).
- [ ] App Store Connect Privacy Label set to **Data Not Collected**.

## 2. UGC & App Review Notes
- [x] In-app Report (`POST /api/v1/reports`), Mute, Block, and Domain Block implemented.
- [x] Moderation & UGC contact visible in Settings -> About & Compliance.
- [ ] Provide App Review notes explaining Mastodon OAuth login (demo instance/account if needed) and on-device summarization (no external AI servers).

## 3. Technical & Build Requirements
- [x] Swift 6 strict concurrency (`SWIFT_TREAT_WARNINGS_AS_ERRORS: YES`), deployment target iOS 18.0.
- [x] `./scripts/audit.sh` passing and GitHub Actions `macos-15` CI green.
- [ ] Physical device verification completed on **iPhone 15** (Instruments peak memory < 2.5 GB, ≤ 6 min for 150 posts), recorded in `docs/BENCHMARKS.md`.
- [ ] Network proxy audit (`mitmproxy` / Charles) verified: only user-chosen Fediverse instances and model download host contacted.
- [ ] Archive & upload via Xcode Organizer to App Store Connect.
