# 0.3.20: system rotation, recent applications and updating

**Baseline:** Imported the exact0.3.19(29) compatibility source from the user-referenced session01a1ef1b-49df-71f2-aba1-6d13b88e51a0. Main previously stopped at0.3.17 and the public latest release was0.3.18. Preserve the delivered presenter backdrop, video area and assistant capture-protection changes. No other interview-project files are imported.

**Behavior:** Follow the system's interface direction, respecting portrait lock. Physical sensor input must not override it. Update the native floating scene as well as the workspace canvas so modal settings/search and guest content follow the same direction. If system observation is unavailable, retain the host scene's direction. Keep per-guest supported-direction handling.

Recent entries support a trailing swipe action that removes only the persisted recent bundle ID. The app remains in All Apps; removing the last recent removes that section; reopening records it again. Use a captured bundle ID, not a potentially shifted index path.

Settings → About → Check for updates opens a dedicated screen. Read only the fixed public GitHub repository's latest stable release. Compare numeric versions; never downgrade a compatibility build. Display release notes and asset size. Download only that release's exact TIPA asset, verify GitHub's SHA256 digest and length, retain the validated file, and present UIKit's document Open In menu for TrollStore. TrollStore's pinned source accepts local IPA/TIPA URL contexts; the installer owns its final install confirmation. Do not invent a trollstore:// local-file scheme. Support cancellation, retry, progress, no-network/rate-limit/no-TrollStore outcomes and iPad popover anchoring.

**Implementation and verification**

- [x] Portable orientation regressions: system portrait remains portrait under conflicting device/gravity updates; unlocked system changes rotate; resume discards old callbacks; unavailable observer uses host. Update floating scene settings and its UIWindow frame on geometry changes.
- [x] Preferences removal and app-picker swipe action; exercise empty/repeated/unknown removal and section behavior where possible.
- [x] Version parser and update state/network code. Verify stable numeric comparison, malformed release/asset/checksum/redirect/oversize/cancel handling. Persist file only after length/hash checks.
- [x] Build0.3.20(30), update README/CHANGELOG and record baseline provenance. No user diagnostic data in source or release.
- [ ] Run portable tests, native build/package verification, static analysis and independent review. Verify source archive and CI, then publish a normal new release and compare public downloads.

**Evidence limits:** Linux cross-compiler only. Tests do not establish actual device rotation lock, UIKit guest rendering, or TrollStore installation. Report those limits without claiming device confirmation.

Independent review found no blocker; old download retention was corrected with7-day cache cleanup. Native package,54-unit static analysis,18 portable C suites and19 Python tests passed. The production Foundation network suite passed on macOS15 (Actions46256907335); the cancelled macOS14 attempt and harness compile error are not counted as passes. Final source/archive/publication identities are recorded in dist reports.
