"""Select all sixteen themes through the installed app on a disposable Android AVD."""

import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import time
from xml.etree import ElementTree


THEMES = {
    "light": "清透玻璃", "dark": "高燃运动", "editorial": "编辑风", "readout": "起跑读数",
    "rhythm": "周节奏", "journal": "训练手账", "alpine": "山野测绘", "harbor": "港湾航图",
    "clay": "红土跑道", "blueprint": "工程蓝图", "stopwatch": "琥珀秒表", "dusk": "紫暮夜跑",
    "press": "铅印晨报", "citrus": "柑橘晨光", "metro": "都市导视", "plum": "梅色花笺",
    "auto": "跟随时间自动",
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("adb")
    parser.add_argument("serial")
    parser.add_argument("apk", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--atlas", action="store_true",
                        help="Exercise the ten movement atlases and one 320dp large-text flow.")
    parser.add_argument("--installed", action="store_true",
                        help="Use the running app after verifying the installed APK hash.")
    parser.add_argument("--narrow-atlas-only", action="store_true",
                        help="Retest the 320dp English Plum Letter player, then restore automatic appearance.")
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    i18n = Path(__file__).resolve().parents[3] / "app/lib/core/i18n.dart"
    english = dict(re.findall(r"^  '([^']+)': '([^']+)',", i18n.read_text(encoding="utf-8"), re.M))

    def adb(*cmd):
        return subprocess.check_output([args.adb, "-s", args.serial, *cmd], timeout=120)

    def shell(*cmd):
        return adb("shell", *cmd).decode("utf-8", errors="replace").strip()

    host_wait_prompts = []
    def tree():
        path = "/sdcard/runtrail-theme-catalog.xml"
        if "dumped to" not in shell("uiautomator", "dump", path):
            return []
        nodes = list(ElementTree.fromstring(shell("cat", path)).iter("node"))
        if any("isn't responding" in node.get("text", "") for node in nodes):
            wait = next((node for node in nodes if node.get("text") == "Wait"), None)
            if wait is not None and len(host_wait_prompts) < 3:
                l, t, r, b = map(int, re.findall(r"\d+", wait.get("bounds")))
                shell("input", "tap", str((l + r) // 2), str((t + b) // 2))
                host_wait_prompts.append(time.time())
                time.sleep(1)
                return []
        return nodes

    def tap(x, y):
        shell("input", "tap", str(x), str(y))
        time.sleep(.45)

    def move_to(labels, *, scroll=True):
        width, height = map(int, re.findall(r"(\d+)x(\d+)", shell("wm", "size"))[-1])
        for attempt in range(8):
            for node in tree():
                words = (node.get("content-desc") or node.get("text") or "").splitlines()
                if not any(label in words for label in labels):
                    continue
                l, t, r, b = map(int, re.findall(r"\d+", node.get("bounds")))
                if r - l > 10 and b - t > 20:
                    return (l + r) // 2, (t + b) // 2
            if scroll and attempt >= 1:
                shell("input", "swipe", str(width // 2), str(int(height * .79)),
                      str(width // 2), str(int(height * .35)), "390")
            time.sleep(.3)
        raise RuntimeError(f"Visible control missing: {labels}")

    def shot(name):
        png = adb("exec-out", "screencap", "-p")
        path = args.output / (name + ".png")
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(png)
        return hashlib.sha256(png).hexdigest()

    atlas_frames = {}
    def exercise_atlas(folder, check_transport=False):
        tap(*move_to(["Courses", "课程"], scroll=False))
        move_to(["Pre-run warm-up", "Pre-run warmup", "跑前热身"], scroll=False)
        atlas_frames[folder + "/courses"] = shot(folder + "/courses")
        tap(*move_to(["Post-run stretch", "跑后拉伸"]))
        move_to(["Left side", "左侧动作"], scroll=False)
        time.sleep(.7)
        atlas_frames[folder + "/course"] = shot(folder + "/course")
        if check_transport:
            tap(*move_to(["Pause", "暂停"]))
            move_to(["Resume", "Continue", "Keep going", "继续", "继续课程"])
            atlas_frames[folder + "/paused"] = shot(folder + "/paused")
            tap(*move_to(["Next move", "下一个动作", "下一动作"]))
            # The controls can be below the media on a large-text display.
            shell("input", "swipe", "300", "410", "300", "1030", "350")
            move_to(["Right side", "右侧动作"], scroll=False)
            atlas_frames[folder + "/right"] = shot(folder + "/right")
            tap(*move_to(["Previous move", "上一个动作", "上一动作"]))
            tap(*move_to(["Resume", "Continue", "Keep going", "继续", "继续课程"]))
        shell("input", "keyevent", "KEYCODE_BACK")
        tap(*move_to(["Finish", "结束"], scroll=False))
        move_to(["Courses", "课程"], scroll=False)

    if shell("getprop", "ro.kernel.qemu") != "1":
        parser.error("Specify the dedicated test AVD.")
    apk_hash = hashlib.sha256(args.apk.read_bytes()).hexdigest()
    if args.installed:
        installed = shell("pm", "path", "com.runtrail.runtrail").splitlines()[0].removeprefix("package:")
        if shell("sha256sum", installed).split()[0] != apk_hash:
            raise ValueError("Installed base APK differs from the supplied APK.")
    else:
        adb("install", "-r", str(args.apk.resolve()))
    if not shell("wm", "size").endswith("780x1688"):
        shell("wm", "size", "780x1688")
    if not shell("wm", "density").endswith("320"):
        shell("wm", "density", "320")
    if shell("settings", "get", "system", "font_scale") != "1.0":
        shell("settings", "put", "system", "font_scale", "1.0")
    shell("input", "keyevent", "KEYCODE_WAKEUP")
    shell("wm", "dismiss-keyguard")
    if not args.installed:
        shell("am", "force-stop", "com.runtrail.runtrail")
        shell("am", "start", "-W", "-n", "com.runtrail.runtrail/.MainActivity")
    for _ in range(15):
        if any(node.get("content-desc") in ("Home", "首页") for node in tree()):
            break
        time.sleep(1)
    else:
        raise RuntimeError("The standard home navigation did not appear.")
    captures = {}
    choices = ("plum", "auto") if args.narrow_atlas_only else THEMES
    for key in choices:
        label = THEMES[key]
        tap(*move_to(["Me", "我的"], scroll=False))
        tap(*move_to(["Appearance", "外观主题"], scroll=False))
        for _ in range(15):
            for node in tree():
                labels = node.get("content-desc", "").splitlines()
                if label not in labels and english.get(label) not in labels:
                    continue
                left, top, right, bottom = map(int, re.findall(r"\d+", node.get("bounds")))
                if bottom - top > 38:
                    tap((left + right) // 2, (top + bottom) // 2)
                    break
            else:
                shell("input", "swipe", "385", "1350", "385", "555", "420")
                time.sleep(.3)
                continue
            break
        else:
            raise RuntimeError(f"Could not reach {key} via the appearance menu.")
        tap(*move_to(["Home", "首页"], scroll=False))
        if not any(node.get("content-desc") in ("Home", "首页") for node in tree()):
            raise RuntimeError(f"Home navigation missing after selecting {key}.")
        if key != "auto" and not args.narrow_atlas_only:
            captures[key] = shot(key)
        if (args.atlas or args.narrow_atlas_only) and key in list(THEMES)[6:-1]:
            if not args.narrow_atlas_only:
                exercise_atlas("atlas/" + key)
            if key == "plum":
                shell("wm", "size", "640x1280")
                shell("settings", "put", "system", "font_scale", "2.0")
                time.sleep(1)
                exercise_atlas("atlas/narrow", check_transport=True)
                shell("settings", "put", "system", "font_scale", "1.0")
                shell("wm", "size", "780x1688")
                time.sleep(1)
        print(key, flush=True)
    evidence = {"package": "com.runtrail.runtrail", "api": shell("getprop", "ro.build.version.sdk"),
                "apkSha256": apk_hash,
                "captures": captures, "restored": "auto"}
    if atlas_frames:
        evidence["atlas"] = atlas_frames
    evidence["androidWaitPrompts"] = len(host_wait_prompts)
    (args.output / "results.json").write_text(
        json.dumps(evidence, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
