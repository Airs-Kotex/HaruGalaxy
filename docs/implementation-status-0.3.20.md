# 0.3.20 / build30

## Baseline reconciliation

User referenced session01a1ef1b-49df-71f2-aba1-6d13b88e51a0 and installed0.3.19(29). This working directory was0.3.14; public main was0.3.17, latest release0.3.18. Imported the exact233-file companion source archive delivered with compatibility commitcbb1138f642a1f6bde9fcf830739e7de31bd8c2b; no files from the interview app itself or its private documents. The import changes24 files over public main and is a separate commit1870a3b. Existing source-provenance JSON and licenses remain.

## Rotation

Previous arbitration accepted gravity and UIDevice changes after the system reported portrait, deliberately bypassing rotation lock. It also rotated only the internal canvas; UIKit presentations belonged to the unchanged floating UIWindowScene.

Presentation now follows FBSOrientationObserver's system interface orientation. Device/gravity observations cannot choose a direction; the actual host direction is the fallback when the observer is absent. No motion manager is started. When the system changes direction, the native owned floating FBScene receives the orientation and native-axis screen frame. Its UIWindow frame updates from the new UIWindowScene coordinate space. Canvas compensation remains relative to actual host orientation, so it becomes zero once UIKit applies the update. Existing guest orientation masks and display compatibility remain.

## Recent applications

Trailing swipe removes a captured bundle ID from recentApps, then rebuilds sections. It does not uninstall/close the app. All Apps still lists it, removing the final recent hides the Recent section, and reopening records it again. Full-swipe execution is disabled to reduce accidental removal.

## Updating

Settings/About opens a dedicated update screen. An ephemeral NSURLSession fetches only the fixed repository's latest stable GitHub release. Numeric version comparison refuses downgrades; exact versioned TIPA filename/path, bounded size and SHA256 digest are required. Redirects must retain HTTPS and remain within GitHub's download hosts. Metadata is bounded to1MiB, package to64MiB.

Download completion moves the temporary file immediately to a UUID cache directory. A background stream verifies byte count and digest. Only then is the file exposed to the install UI; cancellation invalidates the generation and removes pending verification files. Old successful downloads are pruned after7 days, preserving recent files during installation handoff.

The public UIDocumentInteractionController Open In menu passes a local TIPA to TrollStore. The user selects TrollStore and confirms installation there. Official TrollStore source commit88424f683b2a08f34a3f88985f790f97d84ce1df confirms local file URL handling and both IPA/TIPA UTIs. No unsupported local-file URL scheme, embedded GitHub credential or silent install is used. The overlay is hidden during transfer so it cannot cover TrollStore; returning activates restoration. File handoff does not mean installation succeeded.

## Verification boundary

Portable rotation tests first failed against the old physical-override behavior. New tests cover system lock, unlock, stale observations, host fallback and numeric version/digest validation. Production Foundation updater tests use NSURLProtocol responses on macOS to exercise download, hashing, cancellation/retry and HTTP failures. Final test/CI/static-analysis counts and source commit are recorded in release verification artifacts.

No iOS device is connected. Actual FrontBoard rotation lock propagation, modal/guest touch behavior and TrollStore installation still require device confirmation. Independent source review found no blocker; its cache-retention finding was addressed. The initially selected macOS14 GitHub runner was rejected before running; it is not counted as a passed test.
