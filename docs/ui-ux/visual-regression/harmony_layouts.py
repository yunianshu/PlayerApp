"""Exercise the ten collection home-to-task routes on RunTrail's dedicated API 22 HVD.

Install the signed x86_64 debug HAP, start EntryAbility, and open the Chinese
home tab before running. Requires Python, Pillow, and the DevEco SDK's hdc.
"""

import argparse
import json
from pathlib import Path
import re
from tempfile import TemporaryDirectory
import time

from PIL import Image

from harmony_catalog import APP_ID, ROOT, HarmonyFixture, catalog, center


DEFAULT_OUTPUT = ROOT / "app/build/harmony-layouts"
# Each tuple identifies the landing screen, the real touch target and the
# destination. The capture helper checks all requested native labels.
WORKFLOWS = {
    "alpine": ("累计里程阶梯", "里程节点", ("里程节点", "累计里程阶梯")),
    "harbor": ("出门前", "比较两门课程", ("比较两门课程", "跑后拉伸")),
    "clay": ("本周进度", "周里程目标", ("每周目标（公里）", "取消")),
    "blueprint": ("训练参数", "展开逐次数据比较", ("参数比较", "按距离")),
    "stopwatch": ("跑前准备", "查看分段用时", ("分段用时", "原地慢跑")),
    "dusk": ("早跑与晚跑", "早跑", ("分时段记录", "00:00 – 11:59")),
    "press": ("跑迹周报", "阅读本周跑记", ("训练纪事", "记录版")),
    "citrus": ("点亮周目标", "查看每次贡献", ("目标分解",)),
    "metro": ("训练导航", "训练日历", ("周计划",)),
    "plum": ("翻开今日手记", "翻开今日手记", ("今日手记",)),
}


def find_control(fixture, name):
    for _ in range(6):
        tree = fixture.layout()
        if name in tree:
            x, y = center(tree[name])
            if 120 <= y <= 2520:
                return tree, [x, y]
        fixture.input("swipe", 660, 2280, 660, 1200, 800)
    raise RuntimeError(f"Cannot reach {name!r}; visible labels: {list(tree)}")


def check_demo_week(entries):
    """Prove the fixture arrived in the UI, as well as in local storage."""
    if "alpine" in entries:
        home = entries["alpine"]["home"]["labels"]
        detail = entries["alpine"]["destination"]["labels"]
        if not {"15 km", "90 分钟", "3 次跑步"}.issubset(home):
            raise RuntimeError(f"Unexpected weekly data on the alpine home: {home}")
        if not any("4 km" in s and "25:00" in s for s in detail):
            raise RuntimeError(f"No first run on the alpine detail: {detail}")
    if "metro" in entries:
        home = entries["metro"]["home"]["labels"]
        if not {"75%", "已跑 15 / 20 km", "3 次", "累计 90 分钟"}.issubset(home):
            raise RuntimeError(f"Unexpected weekly data on the metro home: {home}")


def status_contrast(file):
    # Pixel coordinates are from the fixed 1320 × 2856 native display. The
    # center has neither glyphs nor system icons. The side crops include the
    # clock and battery glyphs plus the matching status-bar background.
    def linear(channel):
        v = channel / 255
        return v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4

    lookup = [linear(n) for n in range(256)]

    def luminances(image, box):
        crop = image.crop(box)
        samples = crop.load()
        rgb = (samples[x, y] for y in range(crop.height) for x in range(crop.width))
        return sorted(.2126 * lookup[r] + .7152 * lookup[g] + .0722 * lookup[b] for r, g, b in rgb)

    with Image.open(file) as source:
        if source.size != (1320, 2856):
            raise ValueError(f"Unexpected native resolution for {file}")
        image = source.convert("RGB")
        paper = luminances(image, (455, 45, 855, 106))
        bg = paper[len(paper) // 2]
        result = {}
        for name, region in {"clock": (48, 40, 230, 111), "systemIcons": (1090, 40, 1267, 110)}.items():
            pixels = luminances(image, region)
            low, high = (pixels[round((len(pixels) - 1) * q)] for q in (.05, .95))
            darker = (bg + .05) / (low + .05)
            lighter = (high + .05) / (bg + .05)
            result[name] = {"contrast": round(max(darker, lighter), 2),
                            "foreground": "dark" if darker >= lighter else "light"}
        return result


def check_status_bars(before_dir, after_dir, *, include_dusk=False):
    results = {}
    keys = ["alpine", "press", "citrus", "blueprint"]
    if include_dusk:
        keys.append("dusk")
    for key in keys:
        filename = key + "-detail.webp"
        new = status_contrast(after_dir / filename)
        expected = "light" if key in ("blueprint", "dusk") else "dark"
        for part in new.values():
            if part["foreground"] != expected or part["contrast"] < 4.5:
                raise RuntimeError(f"Unexpected {key} system bar: {new}")
        results[key] = {"after": new}
        if before_dir is not None:
            results[key]["before"] = status_contrast(before_dir / filename)
    return results


def check_navigation(tree):
    nav = {label: center(tree[label]) for label in ("首页", "课程", "我的")}
    # These bounds are specific to the 1320 × 2856 portrait QA emulator.
    if not (nav["首页"][0] < nav["课程"][0] < nav["我的"][0]
            and nav["我的"][0] > 1040
            and all(2570 <= y <= 2710 for x, y in nav.values())):
        raise RuntimeError(f"Unexpected native display geometry: {nav}")
    return nav


def check_device(fixture):
    software = fixture.call("shell", "param", "get", "const.product.software.version").strip()
    abi = fixture.call("shell", "param", "get", "const.product.cpu.abilist").strip()
    if "emulator" not in software.lower() or "x86_64" not in abi:
        raise RuntimeError(f"Expected the x86_64 QA HVD, got {software}, {abi}")
    package = fixture.call("shell", "bm", "dump", "-n", APP_ID)
    version_codes = sorted(set(re.findall(r'"versionCode"\s*:\s*([1-9]\d*)', package)))
    versions = sorted(set(re.findall(r'"versionName"\s*:\s*"([^"]+)"', package)))
    # The first launch after adding the demo runs can award ordinary run badges.
    for _ in range(25):
        tree = fixture.layout()
        if "收下勋章" in tree:
            fixture.tap("收下勋章", tree)
        elif all(x in tree for x in ("首页", "课程", "我的")):
            break
        time.sleep(.35)
    else:
        raise RuntimeError(f"Expected the app home tab; visible labels: {list(tree)}")
    fixture.nav = check_navigation(tree)
    return {"system": software, "abi": abi, "versionCode": version_codes, "versionName": versions}


def wait_for_goal_dialog(fixture):
    # The first keyboard launch can expose only the system clock for a frame.
    # Never grant keyboard consent or tap the underlying goal form's Cancel.
    stable = 0
    for _ in range(12):
        time.sleep(.5)
        tree = fixture.layout()
        if "小艺输入法" in tree:
            stable = 0
            if "退出应用" in tree:
                fixture.tap("退出应用", tree)
            elif "取消" in tree and "同意" in tree and "每周目标（公里）" not in tree:
                fixture.tap("取消", tree)
        elif "每周目标（公里）" in tree and "取消" in tree:
            stable += 1
            if stable == 2:
                return
        else:
            stable = 0
    raise RuntimeError("The weekly goal dialog did not settle after opening the keyboard")


def exercise(fixture, key, label, color):
    heading, action, detail = WORKFLOWS[key]
    swipes = fixture.select_theme(label)
    home = fixture.capture(key + "-home", heading, color=color)
    _, point = find_control(fixture, action)
    fixture.input("click", *point)
    if key == "clay":
        wait_for_goal_dialog(fixture)
    page = fixture.capture(key + "-detail", *detail)
    if "我的" in page and key != "clay":
        raise RuntimeError(f"{key}: the destination still exposes the underlying tab bar")
    today = None
    if key == "metro":
        fixture.tap("今日训练", page)
        for _ in range(15):
            tree = fixture.layout()
            marker = next((s for s in tree if "训练计划完成进度" in s or "已完成" in s), None)
            if marker and "每周训练" not in tree:
                break
            time.sleep(.3)
        else:
            raise RuntimeError(f"The metro calendar did not open the current plan: {list(tree)}")
        today = fixture.capture("metro-today", marker, "今日训练")
    if key == "clay":
        fixture.tap("取消", page)
    else:
        fixture.input("keyEvent", "Back")
    returned = fixture.wait("首页", "我的")
    # Navigator preserves scroll position on the home tab. The marker may be
    # just above the viewport if entering the task required a scroll.
    if heading not in returned:
        fixture.input("swipe", 660, 820, 660, 2280, 1050)
        returned = fixture.wait(heading, "首页", "我的")
    fixture.nav = check_navigation(returned)
    result = {
        "theme": key,
        "navigation": fixture.nav,
        "name": label,
        "pickerSwipes": swipes,
        "home": {"file": key + "-home.webp", "labels": list(home)},
        "action": {"label": action, "tap": point},
        "destination": {"file": key + "-detail.webp", "labels": list(page)},
        "returnedHome": heading in returned,
    }
    if today:
        result["todayPlan"] = {"file": "metro-today.webp", "labels": list(today)}
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--hdc", required=True, type=Path)
    parser.add_argument("--serial", required=True)
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    parser.add_argument("--themes", nargs="+", choices=WORKFLOWS, default=list(WORKFLOWS))
    parser.add_argument("--expected-code", required=True)
    parser.add_argument("--expected-version")
    parser.add_argument("--release-check", action="store_true",
                        help="Require fresh evidence for all ten routes and native status bars")
    parser.add_argument("--demo-week", action="store_true",
                        help="Require the 4/5/6 km, 25/29/36 min test records on screen")
    parser.add_argument("--compare-status-with", type=Path,
                        help="Compare three light detail screens and one dark screen to an earlier capture")
    opts = parser.parse_args()
    opts.output.mkdir(parents=True, exist_ok=True)
    results_file = opts.output / "routes.json"
    if opts.release_check and (any(opts.output.iterdir()) or opts.themes != list(WORKFLOWS)):
        parser.error("Release verification requires a new empty directory and all ten themes")
    accumulated = json.loads(results_file.read_text(encoding="utf-8")) if results_file.exists() else {}
    entries = {row["theme"]: row for row in accumulated.get("routes", [])}
    themes = {key: (name, color) for key, name, color in catalog()}
    with TemporaryDirectory(prefix="runtrail-layout-hvd-") as tmp:
        fixture = HarmonyFixture(opts.hdc, opts.serial, opts.output, tmp)
        device = check_device(fixture)
        if device["versionCode"] != [opts.expected_code] or (
                opts.expected_version and device["versionName"] != [opts.expected_version]):
            raise RuntimeError(f"Unexpected installed version: {device}")
        if accumulated and accumulated.get("device") != device:
            raise RuntimeError("Choose a new output directory for a different installed version")
        for key in opts.themes:
            entries[key] = exercise(fixture, key, *themes[key])
            if opts.demo_week:
                check_demo_week(entries)
            document = {"device": device, "routes": [entries[k] for k in WORKFLOWS if k in entries]}
            results_file.write_text(json.dumps(document, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
            print("verified", key, time.strftime("%H:%M:%S"), flush=True)
        fixture.select_theme("跟随时间自动")
        fixture.wait("本月汇总")
        if opts.release_check or opts.compare_status_with:
            status = check_status_bars(opts.compare_status_with, opts.output,
                                       include_dusk=opts.release_check)
            (opts.output / "status-contrast.json").write_text(
                json.dumps(status, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
