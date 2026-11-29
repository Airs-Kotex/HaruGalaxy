# 0.3.21 / build31: floating-only capture privacy

The user requested default-on hiding of the floating workspace in conference screen sharing and screenshots. The scope is the owned floating UIWindow plus the binder's exact native root UIWindow, including entry, window panel, hosted windows/parking and presentations. The ordinary application window and native underlying meeting windows are not targeted. Existing assistant-specific capture guards remain independent.

## Mechanism and limitations

Reuse the unmodified imported `OpusCaptureLayerLease`, which observes UIKit's secure-text mask transition and checks selector ABI/readback. The lease adds only missing bits and restores only owned bits. Apply before live workspace transfer and refresh on capture/activation/root-layout events. No post-screenshot callback attempts to hide an already captured image. Runtime acceptance is capability metadata, not proof of pixel exclusion.

If either required owned surface cannot accept protection and UIScreen reports active capture, hide the floating UIWindow locally, set the binder root opacity to zero and gate native-root touches. Combine visibility with startup readiness, device lock and search/install suspension. Capture end or setting-off restores only when the other conditions permit it. On unsupported systems, screenshots cannot be guaranteed hidden; the UI explicitly says so.

The global choice is `hideFloatingInCapture`, absent means YES and explicit false persists. Settings includes immediate switching and current capability/fallback text. No screenshot, pixel, input or audio collection is added; diagnostics record enabled/captured/applied/local-suppression and lease statuses.

## Lifecycle review

Independent review found and corrected suppression requested before root attachment (previous opacity must be captured only for a real layer), root replacement with identical diagnostic output (desired suppression must survive without a status-change callback), and ready-but-already-visible staging failing to become key. A dedicated opacity lease and explicit startup key policy now cover these paths.

The root-adapter UIKit harness invokes the same adoption method used after binder validation. It covers actual root opacity transfer, but bypasses real binder validation/window-server swizzling. The complete privileged floating-host lifecycle and remote guest surfaces still require device testing.

## Validation

Portable tests exercise19 C suites including the fallback/key policy and19 Python tests. The iOS simulator harness exercises persistent defaults, exact layer targeting, switch/teardown restoration, unavailable/refused capability, capture transitions and native root replacement. Its actual UIKit probe reports calibration/readback without asserting screenshot exclusion. Final CI, source/archive/digest and native build results are recorded in release verification artifacts.

The initial simulator harness link failed because CoreGraphics was missing; it was corrected and is not counted as a pass. This repository has no connected iPhone/iPad and has not tested all conference capture paths. Prior user confirmation of assistant-only protection is not automatically evidence for the expanded scope.

The corrected simulator job passed6 UIKit groups on iOS26.2 (CI46263808341). Calibration reported mask18; tests do not assert external pixel exclusion. Native arm64 build and56-unit static analysis passed with no diagnostics.
