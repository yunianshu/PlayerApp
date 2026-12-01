"""Verify the installed Chinese RunTrail HAP on a dedicated HarmonyOS emulator."""

import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import tempfile
import time
from uuid import uuid4

from PIL import Image


PACKAGE = "com.runtrail.runtrail"
THEMES = {"清透玻璃": "light", "高燃运动": "dark", "编辑风": "editorial",
          "起跑读数": "readout", "周节奏": "rhythm", "训练手账": "journal"}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("serial")
    parser.add_argument("hap", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--hdc", default="hdc")
    args = parser.parse_args()

    def hdc(*command):
        result = subprocess.run(
            [args.hdc, "-t", args.serial, *map(str, command)],
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=100,
        )
        message = result.stdout.decode("utf-8", errors="replace").strip()
        if result.returncode or "[fail]" in message.lower():
            raise RuntimeError(f"{command[0]} failed: {message}")
        return message

    def shell(*command):
        return hdc("shell", *command)

    if shell("param", "get", "const.product.model").strip().lower() != "emulator":
        parser.error("Choose the dedicated test emulator.")
    if not args.hap.is_file():
        parser.error("Supply a signed test HAP.")
    args.output.mkdir(parents=True, exist_ok=True)
    system = shell("param", "get", "const.product.software.version")
    arch = shell("param", "get", "const.product.cpu.abilist")
    install = hdc("install", "-r", args.hap.resolve())
    if "success" not in install.lower():
        raise RuntimeError(install)
    shell("aa", "force-stop", PACKAGE)
    shell("aa", "start", "-a", "EntryAbility", "-b", PACKAGE)
    captures = {}
    remote_base = f"/data/local/tmp/runtrail-ui-{uuid4().hex}"

    with tempfile.TemporaryDirectory() as local:
        def nodes():
            path = Path(local) / "tree.json"
            shell("uitest", "dumpLayout", "-p", remote_base + ".json")
            hdc("file", "recv", remote_base + ".json", path)
            stack = [json.loads(path.read_text(encoding="utf-8"))]
            while stack:
                node = stack.pop()
                props = node.get("attributes", {})
                label = props.get("text") or props.get("description")
                if label:
                    yield label, props.get("bounds", "")
                stack.extend(reversed(node.get("children", [])))

        def find(label, *, exact=False):
            for _ in range(12):
                for text, bounds in nodes():
                    if text == label or (not exact and label in text.splitlines()):
                        return bounds
                time.sleep(.4)
            raise RuntimeError(f"Missing accessible item: {label}")

        def tap(label, *, exact=False):
            rect = find(label, exact=exact)
            x1, y1, x2, y2 = map(int, re.findall(r"-?\d+", rect))
            shell("uitest", "uiInput", "click", (x1 + x2) // 2, (y1 + y2) // 2)

        def back():
            shell("uitest", "uiInput", "keyEvent", "Back")

        def save(name, proof):
            bounds = find(proof)
            shell("snapshot_display", "-f", remote_base + ".jpeg")
            raw = Path(local) / "capture.jpeg"
            hdc("file", "recv", remote_base + ".jpeg", raw)
            with Image.open(raw) as image:
                image.save(args.output / (name + ".webp"), quality=90, method=4)
                captures[name] = {"label": proof, "bounds": bounds, "size": image.size}
            print(f"{name}: {proof} {bounds}", flush=True)

        try:
            save("home", "本月汇总")
            find("开始跑步", exact=True)
            tap("课程")
            save("courses", "跑步课程")
            tap("跑前热身")
            find("下一个动作")
            time.sleep(6)
            save("course", "下一个动作")
            back()
            tap("结束")
            find("跑步课程")
            tap("统计")
            save("stats", "数据统计")
            tap("记录体重", exact=True)
            save("weight-entry", "选择测量日期")
            tap("取消")
            find("体重记录")
            back()
            tap("手动补录")
            save("manual", "今天")
            tap("今天")
            save("calendar", "取消")
            tap("取消")
            back()
            tap("全部")
            save("history", "暂无跑步记录")
            back()
            tap("马拉松训练计划 · 我的赛事")
            save("training", "周计划")
            tap("周计划")
            save("training-week", "每周训练")
            back()
            find("周计划")
            back()
            tap("我的")
            save("profile", "累计里程")
            for label, style in THEMES.items():
                tap("外观主题", exact=True)
                tap(label)
                save("profile-" + style, "累计里程")
            tap("外观主题", exact=True)
            save("theme-picker", "外观主题")
            tap("跟随时间自动")
            find("累计里程")
        finally:
            shell("rm", "-f", remote_base + ".json", remote_base + ".jpeg")

    with args.hap.open("rb") as file:
        checksum = hashlib.file_digest(file, "sha256").hexdigest()
    report = {"hapSha256": checksum, "system": system, "arch": arch,
              "themes": list(THEMES.values()), "captures": captures}
    (args.output / "harmony.json").write_text(
        json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8",
    )


if __name__ == "__main__":
    main()
