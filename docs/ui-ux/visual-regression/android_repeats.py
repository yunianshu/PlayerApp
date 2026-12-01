"""Repeat identical warm Flutter tab transitions with a balanced APK order."""

import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import tempfile
import time


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("serial")
    ap.add_argument("before_apk", type=Path)
    ap.add_argument("after_apk", type=Path)
    ap.add_argument("output", type=Path)
    ap.add_argument("--adb", default="adb")
    ap.add_argument("--dart", default="dart")
    ap.add_argument("--first", choices=("before", "after"), default="after",
                    help="First and last build in the balanced four-installation sequence.")
    args = ap.parse_args()
    package = "com.runtrail.runtrail"
    runner = Path(__file__).with_name("android_frames.dart")

    def adb(*args_):
        return subprocess.check_output(
            [args.adb, "-s", args.serial, *map(str, args_)], text=True,
            encoding="utf-8", errors="replace", timeout=120,
        ).strip()

    if (adb("shell", "getprop", "ro.kernel.qemu") != "1" or
            "780x1688" not in adb("shell", "wm", "size")):
        ap.error("Run on the dedicated 780x1688 Android emulator.")
    args.output.mkdir(parents=True, exist_ok=True)
    apks = {"before": args.before_apk, "after": args.after_apk}
    hashes = {}
    for side, apk in apks.items():
        with apk.open("rb") as f:
            hashes[side] = hashlib.file_digest(f, "sha256").hexdigest()
    observations = []
    second = "before" if args.first == "after" else "after"
    with tempfile.TemporaryDirectory() as scratch:
        for sequence, side in enumerate([args.first, second, second, args.first], 1):
            name = f"{sequence}-{side}"
            install = adb("install", "-r", apks[side].resolve())
            if not install.endswith("Success"):
                raise RuntimeError(install)
            adb("shell", "am", "start", "-S", "-W", "-n", f"{package}/.MainActivity")
            time.sleep(7)
            # Both installations get the same warm-up sequence before sampling.
            for out in [Path(scratch) / "warmup.json", args.output / (name + ".json")]:
                subprocess.run([args.dart, str(runner), args.adb, args.serial, str(out)],
                               check=True, timeout=90)
            memory = adb("shell", "dumpsys", "meminfo", package)
            pss = int(re.search(r"TOTAL PSS:\s*(\d+)", memory)[1])
            observations.append({"file": name + ".json", "side": side, "pssKiB": pss})
            print(name, pss, flush=True)
    (args.output / "runs.json").write_text(
        json.dumps({"apkSha256": hashes, "runs": observations}, indent=2) + "\n",
        encoding="utf-8",
    )


if __name__ == "__main__":
    main()
