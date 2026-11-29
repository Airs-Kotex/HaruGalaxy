# 0.3.21 / build31 capture validation

2026-11-29 user feedback: screenshot hiding works on the user's device. No new device/OS details were supplied with that confirmation. Conference screen sharing remains untested; this is not a blanket result for every capture path.

Install and confirm0.3.21(31). The new switch is Settings → Floating Workspace → 共享/截屏隐藏悬浮窗, default on. Test both a local screenshot and a separate remote participant's shared-screen view.

1. With the switch off, verify a harmless sample label in a guest and the floating entry/panel are visible in the screenshot/remote view. This confirms the actual capture path reaches those surfaces.
2. Enable protection and repeat with entry collapsed/expanded, panel open, guest full/half/free, parked thumbnail, floating settings and picker. On a supporting device, local reading/touch remains usable while the capture excludes the floating surfaces.
3. Confirm the underlying meeting/video and ordinary main app still render normally. The independent assistant-only guard may still protect its own rows/window even when the new global switch is off.
4. Begin sharing before enabling the floating workspace; stop sharing, toggle the switch, rotate and recreate the floating scene. No permanently invisible root or invisible touch blocker should remain.
5. Lock/unlock, search handoff and update/install handoff during capture must not accidentally reveal or reactivate a blocked overlay.
6. If the settings status reports protection unavailable, active capture locally hides the workspace. Stop sharing to restore, or open the main app, return from the floating placeholder to the ordinary workbench and disable the switch. This fallback is not a screenshot guarantee.

Repeat for the actual OS version and meeting app/capture mode used. Simulator lifecycle tests and layer-mask readback cannot certify remote pixels. Record device, OS build, app version, switch/status and the visible result; export state diagnostics if needed. Do not publish personal meeting screenshots or raw diagnostic files.
