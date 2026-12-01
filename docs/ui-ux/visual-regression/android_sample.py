"""Measure an installed debug APK on a dedicated, disposable Android emulator."""

import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import time
import xml.etree.ElementTree as ET


PACKAGE = "com.runtrail.runtrail"
TABS = (("home", ("Home", "首页")), ("courses", ("Courses", "课程")),
        ("records", ("Stats", "统计", "Records", "记录")), ("profile", ("Me", "我的")))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("serial", help="Serial of a disposable test AVD")
    parser.add_argument("apk", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--adb", default="adb")
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)

    def adb(*cmd, binary=False):
        result = subprocess.check_output([args.adb, "-s", args.serial, *cmd], timeout=120)
        return result if binary else result.decode("utf-8", errors="replace").strip()

    def shell(*cmd):
        return adb("shell", *cmd)

    if shell("getprop", "ro.kernel.qemu") != "1":
        parser.error("Select a disposable Android emulator.")
    adb("install", "-r", str(args.apk.resolve()))
    shell("wm", "size", "780x1688")
    shell("wm", "density", "320")
    shell("input", "keyevent", "KEYCODE_WAKEUP")
    shell("wm", "dismiss-keyguard")
    starts = []
    sources = []
    for _ in range(4):
        started_at = float(shell("date", "+%s.%3N"))
        timings = shell("am", "start", "-S", "-W", "-n", f"{PACKAGE}/.MainActivity")
        elapsed = re.search(r"TotalTime:\s*(\d+)", timings)
        if elapsed:
            starts.append(int(elapsed[1]))
            sources.append("am start -W TotalTime")
        else:
            # Activity Manager stops waiting after ~10 seconds on older Android.
            # Its Displayed event still measures from the original cold launch.
            for attempt in range(30):
                log = adb("logcat", "-d", "-v", "epoch", "-s", "ActivityTaskManager:I")
                events = re.findall(
                    r"(?m)^\s*(\d+\.\d+).*Displayed " + re.escape(PACKAGE)
                    + r"/\.MainActivity: \+(?:(\d+)s)?(?:(\d+)ms)?", log)
                matching = [event for event in events if float(event[0]) >= started_at]
                if matching:
                    _, seconds, millis = matching[-1]
                    starts.append(int(seconds or 0) * 1000 + int(millis or 0))
                    sources.append("ActivityTaskManager Displayed after am timeout")
                    break
                time.sleep(1)
            else:
                raise RuntimeError(timings)
        time.sleep(5)

    def semantics():
        path = "/sdcard/runtrail-qa-hierarchy.xml"
        shell("uiautomator", "dump", path)
        return ET.fromstring(shell("cat", path))

    def tap_label(labels):
        matches = []
        for node in semantics().iter("node"):
            lines = node.get("content-desc", "").splitlines()
            if node.get("text") in labels or any(text in labels for text in lines):
                x1, y1, x2, y2 = map(int, re.findall(r"\d+", node.get("bounds")))
                matches.append(((x1 + x2) // 2, (y1 + y2) // 2))
        if not matches:
            raise RuntimeError(f"Missing navigation item: {labels}")
        x, y = max(matches, key=lambda pair: pair[1])
        shell("input", "tap", str(x), str(y))

    shell("dumpsys", "gfxinfo", PACKAGE, "reset")
    for name, labels in TABS:
        tap_label(labels)
        time.sleep(1)
        data = adb("exec-out", "screencap", "-p", binary=True)
        (args.output / f"{name}.png").write_bytes(data)
        shell("input", "swipe", "400", "1250", "400", "560", "320")
        time.sleep(.35)
        shell("input", "swipe", "400", "560", "400", "1250", "320")
    tap_label(TABS[0][1])
    time.sleep(1)
    memory = shell("dumpsys", "meminfo", PACKAGE)
    frame_stats = shell("dumpsys", "gfxinfo", PACKAGE)
    with args.apk.open("rb") as apk:
        digest = hashlib.file_digest(apk, "sha256").hexdigest()
    sampled = {
        "apkSha256": digest,
        "androidApi": shell("getprop", "ro.build.version.sdk"),
        "display": shell("wm", "size"), "density": shell("wm", "density"),
        "firstPrimingLaunchMs": starts[0], "processColdActivityMs": starts[1:],
        "launchSources": sources,
        "returnedHomePssKiB": int(re.search(r"TOTAL PSS:\s*(\d+)", memory)[1]),
        "nativeWindowFrames": int(re.search(r"Total frames rendered:\s*(\d+)", frame_stats)[1]),
    }
    (args.output / "android.json").write_text(
        json.dumps(sampled, indent=2) + "\n", encoding="utf-8",
    )
    print(sampled)


if __name__ == "__main__":
    main()
