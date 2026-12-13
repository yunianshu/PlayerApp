"""Bind a clean Git checkout, its platform builds and fresh pre-upload QA evidence."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time
import zipfile

APP = Path(__file__).resolve().parents[1]
ROOT = APP.parent
QA = ROOT / "docs/ui-ux/visual-regression"
OUTPUT = APP / "build/release-check"
BASELINE = OUTPUT / "source.json"
BUNDLE = "com.runtrail.runtrail"
TESTS = (
    "test/harmony_bottom_dock_test.dart", "test/record_layouts_test.dart",
    "test/task_layouts_test.dart", "test/tool_layouts_test.dart",
    "test/pacing_goal_widget_test.dart", "test/live_pacing_coach_test.dart",
    "test/splits_test.dart", "test/tracking_regression_test.dart",
    "test/theme_readouts_test.dart", "test/version_sync_test.dart",
    "test/ui_regression_test.dart",
    "design_preview/design_contract_test.dart",
)


def sha256(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def write_json(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def git(*args):
    return subprocess.check_output(["git", "-c", "core.quotepath=false", *args],
                                   cwd=ROOT, encoding="utf-8").strip()


def dart_files(app):
    return {p.relative_to(app).as_posix(): sha256(p)
            for p in sorted((app / "lib").rglob("*.dart"))}


def source():
    if Path(git("rev-parse", "--show-toplevel")).resolve() != ROOT:
        raise RuntimeError("请在独立的跑迹 Git 发布目录中执行检查")
    paths = ["app", "docs/ui-ux/design/pencil.json", "docs/ui-ux/visual-regression/*.py"]
    changes = git("status", "--porcelain", "-uall", "--", *paths)
    # Flutter bundles whole asset directories, including Git-ignored reference images.
    extras = git("ls-files", "--others", "--", "app/lib", "app/assets")
    if changes or extras:
        raise RuntimeError(f"发布目录与 Git 基准不一致，请使用干净检出。\n{changes}\n{extras}")
    versions = []
    for filename in ("pubspec.yaml", "pubspec_ohos.yaml"):
        match = re.search(r"^version:\s*([\w.-]+)\+(\d+)\s*$",
                          (APP / filename).read_text(encoding="utf-8"), re.M)
        if not match:
            raise RuntimeError(f"无法识别 {filename} 版本")
        versions.append(match.groups())
    if versions[0] != versions[1]:
        raise RuntimeError("两套 pubspec 的版本不一致")
    return {"commit": git("rev-parse", "HEAD"), "tree": git("rev-parse", "HEAD^{tree}"),
            "version": versions[0][0], "code": versions[0][1], "dart": dart_files(APP)}


def prepare():
    baseline = source()
    OUTPUT.mkdir(parents=True, exist_ok=True)
    write_json(BASELINE, {"source": baseline, "prepared_ns": time.time_ns()})
    print(baseline["commit"], len(baseline["dart"]), BASELINE)


def apk_identity(path):
    sdk = os.environ.get("ANDROID_HOME") or os.environ.get("ANDROID_SDK_ROOT")
    aapt = shutil.which("aapt")
    if not aapt and sdk:
        name = "aapt.exe" if os.name == "nt" else "aapt"
        aapt = next(iter(sorted((Path(sdk) / "build-tools").glob("*/" + name), reverse=True)), None)
    if not aapt:
        raise RuntimeError("请将 Android build-tools 的 aapt 加入 PATH 或配置 ANDROID_HOME")
    output = subprocess.check_output([aapt, "dump", "badging", path], encoding="utf-8", errors="replace")
    fields = dict(re.findall(r"(\w+)='([^']*)'", output.splitlines()[0]))
    return fields["name"], fields["versionName"], fields["versionCode"]


def check_package(kind, path, baseline):
    if not path.is_file() or path.suffix.lower() != "." + kind:
        raise RuntimeError(f"缺少有效的 {kind} 文件")
    if path.stat().st_mtime_ns <= baseline["prepared_ns"]:
        raise RuntimeError("安装包早于本次源码基准，请重新构建")
    expected = baseline["source"]
    if kind == "hap":
        with zipfile.ZipFile(path) as archive:
            app = json.loads(archive.read("module.json"))["app"]
        identity = app["bundleName"], app["versionName"], str(app["versionCode"])
        stage = APP / os.environ.get("RUNTRAIL_OHOS_STAGE", "build/ohos-workspace")
        if dart_files(stage) != expected["dart"]:
            raise RuntimeError("鸿蒙构建目录与发布基准的 Dart 源码不一致")
    else:
        identity = apk_identity(path)
    if identity != (BUNDLE, expected["version"], expected["code"]):
        raise RuntimeError(f"候选包标识或版本与源码不一致 {identity}")
    return sha256(path)


def verify(kind, path):
    if not BASELINE.is_file():
        raise RuntimeError("缺少源码基准，请在构建前执行 python tool/release_check.py prepare")
    baseline = json.loads(BASELINE.read_text(encoding="utf-8"))
    expected = baseline["source"]
    if source() != expected:
        raise RuntimeError("构建后源码发生变化，请重新准备并构建")
    digest = check_package(kind, path, baseline)
    flutter = shutil.which("flutter")
    if not flutter:
        raise RuntimeError("需要将标准 Flutter SDK 的 bin 目录加入 PATH")
    if kind == "hap":
        hdc = os.environ.get("RUNTRAIL_HDC") or shutil.which("hdc")
        serial = os.environ.get("RUNTRAIL_HVD")
        if not hdc or not serial:
            raise RuntimeError("需指定 RUNTRAIL_HDC 和专用模拟器 RUNTRAIL_HVD")
    run = Path(tempfile.mkdtemp(prefix=f"{kind}-{digest[:12]}-", dir=OUTPUT))
    # 与鸿蒙模拟器共享主机内存，限制同时启动的 Flutter 测试进程。
    subprocess.run([flutter, "test", "--no-pub", "--concurrency=2", "--reporter", "expanded", *TESTS],
                   cwd=APP, check=True)
    if kind == "hap":
        subprocess.run([sys.executable, "-X", "utf8", "-B", QA / "harmony_layouts.py",
                        "--hdc", hdc, "--serial", serial, "--output", run / "harmony",
                        "--expected-code", expected["code"], "--expected-version", expected["version"],
                        "--release-check"], cwd=ROOT, check=True)
    if source() != expected or sha256(path) != digest:
        raise RuntimeError("验证期间源码或安装包发生变化，已停止上传")
    write_json(run / "verified.json", {**baseline, "kind": kind, "sha256": digest,
               "flutter": TESTS, "nativeHarmony": kind == "hap", "verified_ns": time.time_ns()})
    print("验证通过", digest, run)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("prepare")
    check = commands.add_parser("verify")
    check.add_argument("kind", choices=("apk", "hap"))
    check.add_argument("file", type=Path)
    args = parser.parse_args()
    if args.command == "prepare":
        prepare()
    else:
        verify(args.kind, args.file.resolve())


if __name__ == "__main__":
    try:
        main()
    except (RuntimeError, OSError, subprocess.CalledProcessError, ValueError, KeyError,
            zipfile.BadZipFile) as error:
        sys.exit(f"发布检查失败：{error}")
