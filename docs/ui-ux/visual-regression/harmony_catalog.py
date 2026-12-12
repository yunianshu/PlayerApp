"""Capture RunTrail 1.4 home screens and course flows on the 1320×2856 QA HVD.

Install the x86_64 HAP and open its Chinese home screen before running this tool.
The app must be the foreground window of the explicitly named emulator.
"""

import argparse
import json
from pathlib import Path
import re
import subprocess
import tempfile
import time

from PIL import Image, ImageChops, ImageStat


ROOT = Path(__file__).resolve().parents[3]
APP_ID = "com.runtrail.runtrail"
DEFAULT_OUTPUT = ROOT / "docs/ui-ux/screenshots/themes-16/harmony"


def catalog():
    core = ROOT / "app/lib/core"
    text = (core / "theme_controller.dart").read_text(encoding="utf-8")
    enum = text.split("enum AppThemeStyle {", 1)[1].split("const AppThemeStyle", 1)[0]
    styles = re.findall(r"^  (\w+)\(\s*'([^']+)'", enum, re.M)
    original = (core / "theme.dart").read_text(encoding="utf-8")
    colors = dict(re.findall(
        r"style: AppThemeStyle\.(\w+),\s*(?:trainingLayout: [^,]+,\s*)?bg: Color\(0xFF([0-9A-F]{6})\)",
        original,
    ))
    collection = (core / "theme_collection.dart").read_text(encoding="utf-8")
    colors.update(re.findall(
        r"style: AppThemeStyle\.(\w+),\s*canvas: const Color\(0xFF([0-9A-F]{6})\)",
        collection,
    ))
    if len(styles) != 16 or set(colors) != {key for key, _ in styles}:
        raise RuntimeError("The installed 16-theme fixture must match the source catalog")
    return [(key, label, colors[key]) for key, label in styles]


def center(bounds):
    left, top, right, bottom = map(int, re.findall(r"-?\d+", bounds))
    return (left + right) // 2, (top + bottom) // 2


class HarmonyFixture:
    def __init__(self, hdc, serial, output, temporary):
        self.command = [str(hdc), "-t", serial]
        self.output = output
        self.temp = Path(temporary)
        self.prefix = f"/data/local/tmp/runtrail-catalog-{time.time_ns()}"
        self.nav = {}
        self.last_frame = None

    def call(self, *args):
        result = subprocess.run(
            [*self.command, *map(str, args)],
            capture_output=True,
            timeout=45,
            check=True,
        )
        return (result.stdout + result.stderr).decode("utf-8", errors="replace")

    def input(self, *args):
        result = self.call("shell", "uitest", "uiInput", *args)
        if "No Error" not in result:
            raise RuntimeError(result)

    def layout(self):
        remote = f"{self.prefix}-layout.json"
        local = self.temp / "layout.json"
        for _ in range(5):
            self.call("shell", "uitest", "dumpLayout", "-p", remote)
            if "FileTransfer finish" in self.call("file", "recv", remote, local):
                try:
                    document = json.loads(local.read_text(encoding="utf-8"))
                    break
                except (OSError, json.JSONDecodeError):
                    pass  # UITest can return an empty file during a route transition.
            time.sleep(.4)
        else:
            raise RuntimeError("HDC could not receive a complete accessibility tree")
        pending = [document]
        labels = {}
        while pending:
            node = pending.pop()
            attributes = node.get("attributes", {})
            text = attributes.get("text") or attributes.get("description", "")
            bounds = attributes.get("bounds", "")
            if text and bounds:
                for line in text.splitlines():
                    labels.setdefault(line, bounds)
            pending.extend(reversed(node.get("children", [])))
        return labels

    def wait(self, *labels, attempts=12):
        for _ in range(attempts):
            tree = self.layout()
            if all(label in tree for label in labels):
                return tree
            time.sleep(.35)
        raise RuntimeError(f"Visible controls missing: {labels}, found {list(tree)[:24]}")

    def tap(self, label, tree=None):
        tree = tree if tree is not None and label in tree else self.wait(label)
        self.input("click", *center(tree[label]))

    def start(self):
        software = self.call("shell", "param", "get", "const.product.software.version")
        abi = self.call("shell", "param", "get", "const.product.cpu.abilist")
        if "emulator" not in software.lower() or "x86_64" not in abi:
            raise RuntimeError("Use the dedicated x86_64 HarmonyOS emulator")
        print("device", software.strip(), abi.strip(), flush=True)
        tree = self.wait("本月汇总", "首页", "课程", "我的", attempts=24)
        for label in ("首页", "课程", "我的"):
            self.nav[label] = center(tree[label])
        # The old Flutter engine exposes the profile palette icon visually. Check
        # the fixture geometry before using its measured hit target below.
        if not (2570 <= self.nav["我的"][1] <= 2710 and self.nav["我的"][0] > 1040):
            raise RuntimeError("Expected the QA HVD's 1320×2856 portrait geometry")

    def select_theme(self, label):
        self.input("click", *self.nav["我的"])
        self.wait("累计里程")
        self.input("click", 1184, 274)
        tree = self.wait("跟随时间自动")
        for swipes in range(10):
            if label in tree:
                x, y = center(tree[label])
                if 175 < y < 2690:
                    self.input("click", x, y)
                    self.wait("累计里程")
                    self.input("click", *self.nav["首页"])
                    return swipes
            self.input("swipe", 660, 2260, 660, 900, 1200)
            tree = self.layout()
        raise RuntimeError(f"Theme not reachable: {label}")

    def capture(self, name, *labels, color=None, folder=None):
        tree = self.wait(*labels)
        directory = self.output if folder is None else self.output / folder
        directory.mkdir(parents=True, exist_ok=True)
        for attempt in range(4):
            remote = f"{self.prefix}-{name}-{attempt}.jpeg"
            local = self.temp / f"{name}-{attempt}.jpeg"
            time.sleep(.5)
            result = self.call("shell", "snapshot_display", "-f", remote)
            if "success: snapshot" not in result:
                continue
            if "FileTransfer finish" not in self.call("file", "recv", remote, local):
                continue
            with Image.open(local) as screenshot:
                if screenshot.size != (1320, 2856):
                    raise RuntimeError(f"Unexpected native frame size {screenshot.size}")
                frame = screenshot.crop((30, 170, 1290, 2500)).resize((48, 80)).convert("RGB")
                if self.last_frame is not None:
                    difference = ImageStat.Stat(ImageChops.difference(frame, self.last_frame)).mean
                    if max(difference) < 1.5:
                        continue
                if color:
                    target = bytes.fromhex(color)
                    sample = screenshot.resize((66, 143)).convert("RGB")
                    pixels = [sample.getpixel((x, y)) for y in range(143) for x in range(66)]
                    share = sum(max(abs(a - b) for a, b in zip(px, target)) <= 12 for px in pixels) / len(pixels)
                    print(name, "palette pixel fraction", round(share, 3), flush=True)
                    if share < .025:
                        continue
                screenshot.save(directory / (name + ".webp"), "WEBP", quality=89, method=1)
                self.last_frame = frame
                print("checked", name, list(labels), flush=True)
                return tree
        raise RuntimeError(f"No stable native frame for {name}")

    def atlas(self, key, color):
        self.input("click", *self.nav["课程"])
        tree = self.capture(key + "-catalog", "跑步课程", "跑后拉伸", color=color, folder="course-atlas")
        self.tap("跑后拉伸", tree)
        self.tap("暂停")
        tree = self.capture(key + "-player", "俯身左腿后侧拉伸", "继续", folder="course-atlas")
        self.step("下一个动作", tree)
        tree = self.wait("俯身右腿后侧拉伸")
        if key == "plum":
            self.step("上一个动作", tree)
            self.wait("俯身左腿后侧拉伸")
            self.tap("继续")
            self.wait("暂停")
        self.input("keyEvent", "Back")
        self.tap("结束")
        self.wait("跑步课程")
        print("verified atlas", key, flush=True)

    def step(self, label, tree):
        if label in tree:
            self.tap(label, tree)
            return
        # Build 37's Flutter 3.22 bridge exposes the icon visually, while its
        # Tooltip alone is absent from UITest. The physical input and resulting
        # side-specific step name are both verified on this fixed-size HVD.
        x = 1180 if label == "下一个动作" else 688
        self.input("click", x, 2640)
        print("physical step control", label, x, 2640, flush=True)

    def verify_step_semantics(self):
        self.select_theme("山野测绘")
        self.input("click", *self.nav["课程"])
        self.tap("跑后拉伸")
        self.tap("暂停")
        tree = self.wait("俯身左腿后侧拉伸", "下一个动作", "继续")
        print("native control", "下一个动作", tree["下一个动作"], flush=True)
        self.tap("下一个动作", tree)
        tree = self.wait("俯身右腿后侧拉伸", "上一个动作")
        print("native control", "上一个动作", tree["上一个动作"], flush=True)
        self.tap("上一个动作", tree)
        self.wait("俯身左腿后侧拉伸")
        self.input("keyEvent", "Back")
        self.tap("结束")
        self.select_theme("跟随时间自动")
        print("verified native labels and actions for both step controls", flush=True)

    def final_tasks(self):
        self.call("shell", "aa", "force-stop", APP_ID)
        result = self.call("shell", "aa", "start", "-b", APP_ID, "-a", "EntryAbility")
        if "successfully" not in result:
            raise RuntimeError(result)
        self.wait("本月汇总", attempts=24)
        self.capture("17-plum-cold-launch", "开始跑步", color="F8EDEF")
        self.tap("课程")
        tree = self.capture("18-plum-courses", "跑步课程", "跑前热身", color="F8EDEF")
        self.tap("跑前热身", tree)
        self.tap("暂停")
        self.capture("19-plum-course-player", "原地慢跑", "继续")
        self.input("keyEvent", "Back")
        self.tap("结束")
        self.tap("统计")
        tree = self.capture("20-plum-stats", "记录体重", color="F8EDEF")
        self.tap("记录体重", tree)
        tree = self.capture("21-plum-weight", "选择测量日期")
        self.tap("选择测量日期", tree)
        tree = self.capture("23-plum-weight-date", "取消")
        self.tap("取消", tree)
        self.tap("取消", self.wait("选择测量日期", "取消"))
        self.input("keyEvent", "Back")
        self.tap("马拉松训练计划 · 我的赛事")
        self.capture("22-plum-training", "周计划", color="F8EDEF")
        self.input("keyEvent", "Back")
        self.select_theme("跟随时间自动")
        self.wait("本月汇总")
        print("auto restored", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--hdc", required=True, type=Path)
    parser.add_argument("--serial", required=True)
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    parser.add_argument("--start", type=int, default=1, choices=range(1, 17))
    parser.add_argument("--end", type=int, default=16, choices=range(1, 17))
    parser.add_argument("--step-semantics", action="store_true", help="Verify both native step labels and actions on build 38 or later")
    options = parser.parse_args()
    if options.start > options.end:
        parser.error("--start must not exceed --end")
    with tempfile.TemporaryDirectory(prefix="runtrail-harmony-") as temp:
        fixture = HarmonyFixture(options.hdc, options.serial, options.output, temp)
        fixture.start()
        if options.step_semantics:
            fixture.verify_step_semantics()
            return
        for index, (key, label, color) in enumerate(catalog(), 1):
            if not options.start <= index <= options.end:
                continue
            swipes = fixture.select_theme(label)
            fixture.capture(f"{index:02d}-{key}-home", "本月汇总", color=color)
            print("selected", key, label, "swipes", swipes, flush=True)
            if index > 6:
                fixture.atlas(key, color)
        if options.end == 16:
            fixture.final_tasks()


if __name__ == "__main__":
    main()
