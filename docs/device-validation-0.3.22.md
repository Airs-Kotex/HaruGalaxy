# 0.3.22 / build32 direct update handoff

The update controller automatically sends a size/SHA-256-verified local package to the exact registered `com.opa334.TrollStore` application. This uses UIKit document copying/access rather than asking TrollStore to download a remote URL again.

TrollStore settings: **Settings → Show Install Confirmation Alert → Only on Remote URL Installs**. Official commit `88424f683b2a08f34a3f88985f790f97d84ce1df` uses configuration1 to skip the alert for local files. Default0 (Always) still asks; configuration2 (Never) skips both kinds. The updater does not write TrollStore's preferences.

Sources:

- https://github.com/opa334/TrollStore/blob/88424f683b2a08f34a3f88985f790f97d84ce1df/TrollStore/TSSceneDelegate.m
- https://github.com/opa334/TrollStore/blob/88424f683b2a08f34a3f88985f790f97d84ce1df/TrollStore/TSInstallationController.m
- https://github.com/opa334/TrollStore/blob/88424f683b2a08f34a3f88985f790f97d84ce1df/TrollStore/TSSettingsListController.m

Native tests use the production runtime adapter with fake LaunchServices proxies, and the production UIKit controller with a fake updater/document destination. They cover target identity/ABI/local-file restrictions, duplicate dispatch, cancellation, stale callbacks, timeout, return and manual fallback. These checks do not install an app or prove private API behavior on every iOS version.

Device acceptance:

1. An upgrade started from0.3.21 still uses0.3.21's chooser. The new path can be exercised when a newer real stable release is available to an installed0.3.22; do not fabricate a release or weaken numeric/version/digest checks.
2. After verification, TrollStore should open directly with the local package. Default Always should show its confirmation; Only on Remote URL Installs should start installation without another Install tap.
3. Returning without installation should restore the floating workspace and allow an explicit retry. A failed target or timeout must offer manual export and must not report installation success.
4. Check the installed version after reopening; a `update.install.sent` event means document transfer only.

Diagnostics: `update.install.dispatch`, `.sending`, `.sent`, `.timeout` and `.returned`. Fields identify the phase, requested destination category and error code, without file paths, package contents or preference changes.
