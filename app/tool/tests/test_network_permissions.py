"""Source manifest guardrails, not merged-manifest, package or device tests."""

import json
from pathlib import Path
import unittest
import xml.etree.ElementTree as ET


APP = Path(__file__).resolve().parents[2]
ANDROID = "{http://schemas.android.com/apk/res/android}"
TOOLS = "{http://schemas.android.com/tools}"
INTERNET = "android.permission.INTERNET"


class NetworkPermissionsTest(unittest.TestCase):
    def test_android_main_declares_unrestricted_internet(self):
        # Debug/profile permissions or a dependency must not be required for
        # release networking (model discovery, AI requests and map tiles).
        manifest = ET.parse(APP / "android/app/src/main/AndroidManifest.xml")
        permissions = [
            permission for permission in manifest.getroot().findall("uses-permission")
            if permission.get(ANDROID + "name") == INTERNET
        ]
        self.assertEqual(len(permissions), 1)
        self.assertIsNone(permissions[0].get(ANDROID + "maxSdkVersion"))
        self.assertIsNone(permissions[0].get(TOOLS + "node"))

    def test_android_overlays_do_not_remove_or_limit_internet(self):
        for path in (APP / "android/app/src").rglob("AndroidManifest.xml"):
            with self.subTest(manifest=str(path.relative_to(APP))):
                for permission in ET.parse(path).getroot().findall("uses-permission"):
                    self.assertNotEqual(permission.get(TOOLS + "node"), "removeAll")
                    if permission.get(ANDROID + "name") == INTERNET:
                        self.assertNotEqual(permission.get(TOOLS + "node"), "remove")
                        self.assertIsNone(permission.get(ANDROID + "maxSdkVersion"))

    def test_ohos_entry_declares_install_time_internet(self):
        # The checked-in JSON5 manifest currently uses the strict JSON subset.
        module = json.loads(
            (APP / "ohos/entry/src/main/module.json5").read_text(encoding="utf-8")
        )["module"]
        permissions = [
            permission for permission in module["requestPermissions"]
            if permission["name"] == "ohos.permission.INTERNET"
        ]
        self.assertEqual(permissions, [{"name": "ohos.permission.INTERNET"}])


if __name__ == "__main__":
    unittest.main()
