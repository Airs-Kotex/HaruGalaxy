# 0.3.20 / build30 device checks

Confirm Settings displays0.3.20(30). Preserve the0.3.19 transparent/capture-protected behavior already observed by the user; no new device result is claimed.

1. Enable portrait lock. Rotate the phone physically while the floating workspace, settings, picker and guest windows are open: they must retain system portrait. Disable the lock and let the system rotate: all should follow. Repeat both landscape directions and iPad upside-down.
2. Open settings/picker before a system rotation, not only after it. Check their buttons and the window edge handles at the rotated locations; verify canvas/native host direction in diagnostics. Background/return and lock/unlock must reject stale callbacks.
3. Swipe a recent app and remove its record. Confirm All Apps still includes it and any open guest stays open. Remove the final recent, refresh, restart the app, and reopen an app to add it again.
4. Settings → About → Check for updates: current and older public releases must not offer downgrade; a newer release must show notes and size. Cancel check/download, retry, disconnect network, and retry again.
5. After a verified download, choose TrollStore in Open In. The overlay must not cover its installation prompt. Confirm install there; return and check the installed version. Declining/missing TrollStore is not reported as successful installation.

The existing package has no future release to install yet; test latest-equal behavior now and a real upgrade when a newer stable release exists. Mock-network checks cover the newer-version path independently, without publishing a fake version.
