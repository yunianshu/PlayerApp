"""Exercise all six appearance choices in a running Android emulator."""

import argparse
from pathlib import Path
import re
import subprocess
import time
import xml.etree.ElementTree as ET


THEMES = {
    "light": ("Clear glass", "清透玻璃"), "dark": ("Night run", "高燃运动"),
    "editorial": ("Editorial", "编辑风"), "readout": ("Readout", "起跑读数"),
    "rhythm": ("Rhythm", "周节奏"), "journal": ("Journal", "训练手账"),
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("serial")
    parser.add_argument("output", type=Path)
    parser.add_argument("--adb", default="adb")
    args = parser.parse_args()

    def adb(*cmd):
        return subprocess.check_output([args.adb, "-s", args.serial, *cmd], timeout=90)

    def shell(*cmd):
        return adb("shell", *cmd).decode("utf-8", errors="replace").strip()

    def tap(*labels):
        xml = "/sdcard/runtrail-qa-hierarchy.xml"
        for _ in range(10):
            if "dumped to" not in shell("uiautomator", "dump", xml):
                time.sleep(.5)
                continue
            tree = ET.fromstring(shell("cat", xml))
            matches = []
            for node in tree.iter("node"):
                lines = node.get("content-desc", "").splitlines()
                if not any(label in lines for label in labels):
                    continue
                x1, y1, x2, y2 = map(int, re.findall(r"\d+", node.get("bounds")))
                matches.append(((x1 + x2) // 2, (y1 + y2) // 2))
            if matches:
                x, y = max(matches, key=lambda pt: pt[1])
                shell("input", "tap", str(x), str(y))
                time.sleep(.6)
                return
            time.sleep(.5)
        raise RuntimeError(f"Missing expected item: {labels}")

    if shell("getprop", "ro.kernel.qemu") != "1" or "780x1688" not in shell("wm", "size"):
        parser.error("First run android_sample.py on the dedicated test AVD.")
    args.output.mkdir(parents=True, exist_ok=True)
    shell("am", "start", "-W", "-n", "com.runtrail.runtrail/.MainActivity")
    for name, labels in [*THEMES.items(), ("auto", ("Follow time of day", "跟随时间自动"))]:
        tap("Me", "我的")
        # The old page exposes this icon through a long-press tooltip. Both
        # builds place it in the profile header at the fixed test viewport.
        shell("input", "tap", "700", "125")
        time.sleep(.6)
        tap(*labels)
        tap("Home", "首页")
        if name != "auto":
            (args.output / f"{name}.png").write_bytes(adb("exec-out", "screencap", "-p"))
        print(name, flush=True)


if __name__ == "__main__":
    main()
