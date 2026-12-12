"""Release guardrails. No uploads, real credentials or connected devices."""
import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import Mock, call, patch
import zipfile

APP = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location("release_check", APP / "tool/release_check.py")
gate = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(gate)


class ReleaseCheckTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        root = Path(tmp.name)
        self.app = root / "app"
        (self.app / "lib").mkdir(parents=True)
        (self.app / "lib/main.dart").write_text("void main() {}", encoding="utf-8")
        for name in ("pubspec.yaml", "pubspec_ohos.yaml"):
            (self.app / name).write_text("version: 1.4.1+40\n", encoding="utf-8")
        output = self.app / "build/release-check"
        self.enterContext(patch.multiple(gate, APP=self.app, ROOT=root, OUTPUT=output,
                                         BASELINE=output / "source.json"))
        def git(*args):
            return {"rev-parse": str(root) if args[1] == "--show-toplevel" else args[1],
                    "status": "", "ls-files": ""}[args[0]]
        self.git = self.enterContext(patch.object(gate, "git", side_effect=git))
        self.baseline = {"prepared_ns": 0, "source": gate.source()}
        output.mkdir(parents=True)
        gate.write_json(gate.BASELINE, self.baseline)
        self.apk = root / "candidate.apk"
        self.apk.write_bytes(b"candidate")
        self.enterContext(patch.object(gate, "apk_identity", return_value=(gate.BUNDLE, "1.4.1", "40")))
        self.enterContext(patch.object(gate.shutil, "which", return_value="flutter"))
        self.run_cmd = self.enterContext(patch.object(gate.subprocess, "run"))

    def hap(self):
        path = self.app / "candidate.hap"
        with zipfile.ZipFile(path, "w") as archive:
            archive.writestr("module.json", json.dumps({"app": {
                "bundleName": gate.BUNDLE, "versionName": "1.4.1", "versionCode": 40}}))
        return path

    def test_ignored_assets_block_prepare(self):
        self.git.side_effect = lambda *a: str(gate.ROOT) if a[0] == "rev-parse" else (
            "app/assets/exercises/tmp.png" if a[0] == "ls-files" else "")
        with self.assertRaisesRegex(RuntimeError, "tmp.png"):
            gate.prepare()

    def test_version_mismatch(self):
        (self.app / "pubspec_ohos.yaml").write_text("version: 1.4.1+39")
        with self.assertRaisesRegex(RuntimeError, "pubspec"):
            gate.prepare()

    def test_same_version_different_source(self):
        (self.app / "lib/extra.dart").write_text("// change")
        with self.assertRaisesRegex(RuntimeError, "源码发生变化"):
            gate.verify("apk", self.apk)
        self.run_cmd.assert_not_called()

    def test_stale_candidate_and_wrong_version(self):
        with self.assertRaisesRegex(RuntimeError, "早于"):
            gate.check_package("apk", self.apk, {**self.baseline, "prepared_ns": self.apk.stat().st_mtime_ns})
        gate.apk_identity.return_value = (gate.BUNDLE, "1.4.1", "39")
        with self.assertRaisesRegex(RuntimeError, "标识或版本"):
            gate.verify("apk", self.apk)

    def test_failed_tests_or_replaced_binary_leave_no_receipt(self):
        self.run_cmd.side_effect = subprocess.CalledProcessError(1, ["flutter"])
        with self.assertRaises(subprocess.CalledProcessError):
            gate.verify("apk", self.apk)
        self.run_cmd.side_effect = lambda *a, **kw: self.apk.write_bytes(b"another")
        with self.assertRaisesRegex(RuntimeError, "验证期间"):
            gate.verify("apk", self.apk)
        self.assertFalse(list(gate.OUTPUT.rglob("verified.json")))

    def test_hap_requires_matching_stage_and_live_capture(self):
        path = self.hap()
        with patch.dict(gate.os.environ, {"RUNTRAIL_OHOS_STAGE": "build/stage",
                                         "RUNTRAIL_HDC": "hdc", "RUNTRAIL_HVD": "test"}):
            with self.assertRaisesRegex(RuntimeError, "鸿蒙构建目录"):
                gate.verify("hap", path)
            gate.shutil.copytree(self.app / "lib", self.app / "build/stage/lib")
            self.run_cmd.side_effect = [None, subprocess.CalledProcessError(1, ["hdc"])]
            with self.assertRaises(subprocess.CalledProcessError):
                gate.verify("hap", path)
            self.assertFalse(list(gate.OUTPUT.rglob("verified.json")))
            self.run_cmd.side_effect = None
            gate.verify("hap", path)
        flutter, capture = [call.args[0] for call in self.run_cmd.call_args_list[-2:]]
        self.assertIn("test/harmony_bottom_dock_test.dart", flutter)
        self.assertIn("--release-check", capture)
        self.assertEqual(capture[capture.index("--expected-code") + 1], "40")
        self.assertEqual(capture[capture.index("--expected-version") + 1], "1.4.1")
        receipt, = gate.OUTPUT.rglob("verified.json")
        self.assertEqual(json.loads(receipt.read_text(encoding="utf-8"))["sha256"], gate.sha256(path))

    def test_fastlane_calls_guard_before_upload(self):
        lane = (APP / "fastlane/Fastfile").read_text(encoding="utf-8").split("private_lane :upload")[1]
        self.assertLess(lane.index('"verify", type.to_s, file'), lane.index("result = pgyer("))


class HarmonyReplayTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if importlib.util.find_spec("PIL") is None:
            raise unittest.SkipTest("Install Pillow to replay historical native captures")
        with patch.object(sys, "path", [str(gate.QA), *sys.path]):
            import harmony_layouts
        cls.layouts = harmony_layouts

    def test_39_fails_40_passes_four_captured_themes(self):
        old = APP.parent / "docs/ui-ux/screenshots/theme-layouts/harmony"
        new = old / "status-bar-40"
        with self.assertRaisesRegex(RuntimeError, "alpine"):
            self.layouts.check_status_bars(None, old)
        result = self.layouts.check_status_bars(old, new)
        self.assertEqual(result, json.loads((new / "status-contrast.json").read_text()))
        self.assertEqual(len(self.layouts.check_status_bars(None, new)), 4)

    def test_reject_bottom_controls_inside_gesture_area(self):
        nav = {"首页": "[5,2570][240,2690]", "课程": "[250,2570][480,2690]",
               "我的": "[1070,2570][1290,2690]"}
        self.layouts.check_navigation(nav)
        with self.assertRaises(RuntimeError):
            self.layouts.check_navigation({**nav, "课程": "[250,2740][480,2840]"})

    def test_delayed_keyboard_only_declines_consent(self):
        fixture = Mock()
        prompt = {"小艺输入法", "取消", "同意"}
        choice = prompt | {"退出应用", "同意基本模式"}
        goal = {"每周目标（公里）", "取消", "保存"}
        fixture.layout.side_effect = [{"11"}, goal, prompt, choice, {}, goal, goal]
        with patch.object(self.layouts.time, "sleep"):
            self.layouts.wait_for_goal_dialog(fixture)
        self.assertEqual(fixture.tap.call_args_list, [call("取消", prompt), call("退出应用", choice)])

    def test_unknown_keyboard_prompt_stops_without_tapping(self):
        fixture = Mock()
        fixture.layout.return_value = {"小艺输入法", "同意"}
        with patch.object(self.layouts.time, "sleep"), self.assertRaises(RuntimeError):
            self.layouts.wait_for_goal_dialog(fixture)
        fixture.tap.assert_not_called()
