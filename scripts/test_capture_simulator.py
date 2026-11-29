#!/usr/bin/env python3
"""Run production capture/update controllers in an isolated iOS simulator."""
import json
import os
from pathlib import Path
import platform
import plistlib
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
BUNDLE = "io.github.airskotex.capturetests"


def run(*args, **kwargs):
    return subprocess.run(args, check=True, **kwargs)


def main():
    if platform.system() != "Darwin":
        raise SystemExit("An Apple simulator runtime is required")
    device_id = None
    with tempfile.TemporaryDirectory(prefix="haru-capture-tests-") as temporary:
        try:
            runtimes = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "runtimes", "-j"]))["runtimes"]
            usable = [r for r in runtimes if r["isAvailable"] and ".iOS-" in r["identifier"]]
            selected_version = os.environ.get("HARU_SIMULATOR_VERSION")
            if selected_version:
                usable = [r for r in usable if r["version"] == selected_version]
            if not usable:
                raise SystemExit(f"No available iOS simulator runtime matching {selected_version or 'any version'}")
            runtime = sorted(usable, key=lambda r: tuple(map(int, r["version"].split("."))))[-1]
            print(f"Selected runtime: {runtime['name']}", flush=True)
            devices = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devicetypes", "-j"]))["devicetypes"]
            types = [d for d in devices if d.get("productFamily") == "iPhone"]
            # Try installed device types newest first; simctl verifies whether
            # the selected runtime actually supports the hardware model.
            for candidate in reversed(types):
                result = subprocess.run(["xcrun", "simctl", "create", "HaruCaptureTests", candidate["identifier"], runtime["identifier"]],
                                        capture_output=True, text=True)
                if result.returncode == 0:
                    device_id = result.stdout.strip()
                    break
            if not device_id:
                raise SystemExit("No device type supported by the installed runtime")
            app = Path(temporary) / "CaptureTests.app"
            app.mkdir()
            sdk = subprocess.check_output(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-path"], text=True).strip()
            arch = "arm64" if platform.machine() == "arm64" else "x86_64"
            run("xcrun", "clang", "-target", f"{arch}-apple-ios15.0-simulator", "-isysroot", sdk,
                "-fobjc-arc", "-fblocks", "-Wall", "-Wextra", "-Werror", "-Wno-deprecated-declarations",
                "-framework", "Foundation", "-framework", "UIKit", "-framework", "QuartzCore", "-framework", "CoreGraphics",
                str(ROOT / "Tests/floating_capture_uikit_test.m"),
                str(ROOT / "Tests/update_controller_uikit_test.m"),
                str(ROOT / "Sources/UI/MWUpdateController.m"),
                str(ROOT / "Sources/Platform/MWAppUpdate.m"),
                str(ROOT / "Sources/Platform/MWTrollStoreHandoff.m"),
                str(ROOT / "Sources/Core/MWUpdatePolicy.c"),
                str(ROOT / "Sources/Platform/MWFloatingCapturePrivacy.m"),
                str(ROOT / "Sources/Platform/OpusCaptureProtection.m"),
                str(ROOT / "Sources/Platform/MWRootWindowAdapter.m"),
                str(ROOT / "Sources/Core/MWRuntimeTypes.c"),
                str(ROOT / "Sources/Core/MWFloatingCapturePolicy.c"),
                str(ROOT / "Sources/UI/MWPreferences.m"),
                str(ROOT / "Sources/Core/MWWindowModel.c"), "-o", str(app / "CaptureTests"))
            (app / "Info.plist").write_bytes(plistlib.dumps({
                "CFBundleIdentifier": BUNDLE, "CFBundleName": "CaptureTests", "CFBundleExecutable": "CaptureTests",
                "CFBundleVersion": "1", "CFBundleShortVersionString": "1.0", "CFBundlePackageType": "APPL",
                "MinimumOSVersion": "15.0", "UIDeviceFamily": [1, 2], "UILaunchScreen": {},
            }))
            run("codesign", "--force", "--sign", "-", str(app))
            run("xcrun", "simctl", "boot", device_id)
            run("xcrun", "simctl", "bootstatus", device_id, "-b", timeout=300)
            run("xcrun", "simctl", "install", device_id, str(app))
            log = Path(temporary) / "harness.log"
            try:
                with log.open("w") as output:
                    result = subprocess.run(["xcrun", "simctl", "launch", "--terminate-running-process", "--console",
                                             device_id, BUNDLE], stdout=output, stderr=subprocess.STDOUT, timeout=150)
            finally:
                # Preserve app progress/assertions even if cold simulator launch
                # or the harness times out; the outer finally removes the device.
                print(log.read_text(), flush=True)
            if result.returncode:
                raise SystemExit(f"Simulator harness exited {result.returncode}")
            container = Path(subprocess.check_output(["xcrun", "simctl", "get_app_container", device_id, BUNDLE, "data"], text=True).strip())
            marker = container / "Documents/capture-tests-passed.txt"
            if not marker.is_file() or not marker.read_text().startswith("PASS:"):
                raise SystemExit("Capture harness did not write its success marker")
            print(marker.read_text().strip())
            print(f"Runtime: {runtime['name']}; pixel exclusion NOT asserted")
        finally:
            if device_id:
                subprocess.run(["xcrun", "simctl", "shutdown", device_id], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                subprocess.run(["xcrun", "simctl", "delete", device_id], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


if __name__ == "__main__":
    main()
