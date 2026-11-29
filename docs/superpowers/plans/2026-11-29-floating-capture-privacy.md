# Floating-only capture privacy, 0.3.21/build31

**Goal:** Default-on setting to exclude the app's floating workspace (entry, panel, hosted small windows and its presentations) from screen captures, with immediate reversible changes. Ordinary application windows and underlying apps are outside this new policy.

**Design:** Reuse the existing secure-text-derived layer-mask lease, but own separate leases for the precise floating UIWindow and the binder-owned native root UIWindow. Attach before transferring live content. Do not alter every UIWindow or walk unrelated app trees. The policy controller only owns these leases and computes fallback state. The floating host owns visibility so capture fallback, screen lock, search/update handoff and startup readiness cannot undo one another.

Apply screenshot exclusion continuously while enabled, including before capture begins. UIApplication's screenshot notification is after the image and cannot redact it. If either required layer cannot accept protection and UIScreen reports capture, hide only this floating workspace locally as well; stop accepting touches through its root. Stop capture/disable restores visibility subject to lock/search/readiness. Never claim missing screenshot protection works on unsupported systems. Existing independent assistant-specific protection remains.

**Setting:** Settings → Floating Workspace → “共享/截屏隐藏悬浮窗”, on when no stored value exists; persist explicit false. A capability/status explanation distinguishes applied metadata from device-verified exclusion. The main app can disable it even while unsupported fallback hides the overlay.

**Implementation:**

- [x] Add portable capture fallback/visibility policy tests, failing before implementation; cover default/disabled, supported/unavailable layer combinations, locking, search suspension and startup.
- [x] Implement exact-window/root layer controller with live preference update, capture notifications, target replacement/teardown restoration, bounded status diagnostics and no image/text collection.
- [x] Integrate fallback into all floating-host visibility paths and root hit gate. Protect before `hidden=NO`/workspace transfer, restore leases on root replacement/stop, never apply to the normal window.
- [x] Add switch/default preferences, readable runtime status and diagnostic snapshots.
- [x] Run native UIKit harness on simulator for lease ownership and controller/lifecycle behavior, including unsupported fallback and ordinary-window isolation. These tests do not prove system screenshots/meeting broadcasts exclude the layer.
- [ ] Build/test/analyze, independent review, source-archive check, release0.3.21 with limits and two-device validation instructions, then public download verification.

**Alternatives:** Capture notifications alone cannot prevent screenshots. Global layer/window changes risk hiding the conference itself. Per-meeting hooks are unnecessary and do not cover new versions. Exact owned floating root + window protection is the scoped solution; compatibility must be checked for each OS/capture path.

**Device limits:** No attached iPhone/iPad. Prior user confirmed the assistant-specific mechanism on a device, not this expanded floating scope or every meeting app. Require local screenshot and remote participant checks of entry/panel/guest/rotated/parked modes.

**Validation:**19 C suites,19 Python tests, native arm64 package and56 production translation units with zero analyzer diagnostics passed. CI46263808341 passed all jobs, including6 UIKit groups on iOS26.2 simulator. Mask18 was observed by calibration; no external screenshot/remote-pixel assertion was made. Follow-up review reports no remaining blockers. Final publication identities belong to dist verification reports.
