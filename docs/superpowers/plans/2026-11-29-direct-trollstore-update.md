# Direct TrollStore update handoff

**Goal:** Send a verified local update directly to TrollStore, without choosing an app.

**Design:** Keep the existing release/download/size/SHA-256 verification. Resolve the exact `com.opa334.TrollStore` LaunchServices application proxy, validate its bundle identity and runtime method signatures, then invoke the document controller's `_openDocumentWithApplication:` transfer path. UIKit handles document copying/access; retain the document through the asynchronous handoff. No remote re-download or invented URL scheme.

**Alternative considered:** TrollStore's `apple-magnifier://install?url=…` route downloads again and is treated as a remote install. It would bypass this app's verified local artifact, so it is not used. The public Open In menu remains an explicit fallback after a direct failure.

**Installation confirmation:** TrollStore owns its installation preferences. Its “Show Install Confirmation Alert” → “Only on Remote URL Installs” skips the alert for local files. Do not change TrollStore preferences or bypass its installer. A dispatched/sent file is not proof of successful installation.

**Constraints:** iOS/iPadOS 14–17 TrollStore range, arm64, existing bundle ID, normal release0.3.22/build32. Preserve floating privacy and earlier release assets. The user confirmed screenshot hiding on their device; conference sharing remains untested.

## Implementation

- [ ] Add `Sources/Platform/MWTrollStoreHandoff.{h,m}`: exact destination resolution, local regular package validation, runtime ABI checks and explicit failure reasons.
- [ ] Update `Sources/UI/MWUpdateController.m`: direct automatic handoff once per verified download; prevent duplicate actions and stale scheduled handoffs; restore floating UI on return/failure/timeout; expose manual export only after direct failure.
- [ ] Add production helper tests to the macOS updater suite: wrong/missing bundle, missing method or wrong ABI, exception, invalid URL/file, and successful exact-proxy dispatch without a chooser.
- [ ] Exercise controller lifecycle using the native UIKit harness: verified-ready gate, repeated taps, failed target, manual fallback, stale callback, timeout, return from installer, and navigation cancellation.
- [ ] Update version, English/Chinese usage, changelog and a focused validation record. Include pinned TrollStore source references and precise evidence limits.
- [ ] Run portable tests, arm64 build/package validation, production static analysis, macOS/Foundation and UIKit simulator CI, then independent review.
- [ ] Commit, merge/push, export matching source, publish a new normal release, and verify public artifact sizes/hashes/version and preservation of older releases.

## Evidence references

- TrollStore `88424f683b2a08f34a3f88985f790f97d84ce1df`: `TrollStore/TSSceneDelegate.m` handles `.ipa`/`.tipa` file URLs as local installs; `TSInstallationController.m` checks `installAlertConfiguration` before installing; `TSSettingsListController.m` supplies the preference labels.
- `nst/iOS-Runtime-Headers`, `PrivateFrameworks/UIKitCore.framework/UIDocumentInteractionController.h`: `_openDocumentWithApplication:` and document transfer/delegate interfaces. Runtime availability must be verified on each device; simulated target callbacks do not prove real TrollStore installation.
