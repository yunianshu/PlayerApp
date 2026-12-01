"""Render production Flutter widgets and keep each configuration's test result."""

import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys


THEMES = ("light", "dark", "editorial", "readout", "rhythm", "journal")
SCENES = {
    "home", "courses", "stats", "profile", "theme-picker", "history", "manual",
    "detail", "summary", "countdown", "running", "course", "weight", "marathon",
    "ai-settings", "ai-create", "ai-request", "ai-review", "schedule",
    "schedule-week", "plan-share",
}
CONFIGS = {theme: (theme, 390, 844, 1, "zh") for theme in THEMES}
STATES = {
    "weekly-goal", "voice-settings", "pace-reminder", "language-menu",
    "diagnostic-log", "weight-editor", "record-editor", "delete-confirmation",
    "poster-preview", "invalid-manual-entry", "empty-month", "screen-lock",
    "warmup-confirmation",
}
CONFIGS.update({
    "narrow": ("light", 320, 844, 1.5, "zh"),
    "tablet": ("light", 768, 844, 1, "zh"),
    "english": ("dark", 320, 700, 2, "en"),
    "landscape": ("journal", 844, 390, 1, "zh"),
})


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", type=Path, help="Flutter application root")
    parser.add_argument("output", type=Path, help="New screenshot directory")
    parser.add_argument("--flutter", default=shutil.which("flutter"))
    parser.add_argument("--configs", nargs="+", choices=CONFIGS, default=list(CONFIGS))
    parser.add_argument("--states", action="store_true", help="Capture the secondary actions and error states")
    args = parser.parse_args()
    if not args.flutter:
        parser.error("Specify the Flutter executable with --flutter.")
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    results = {}
    for name in args.configs:
        theme, width, height, scale, language = CONFIGS[name]
        target = output / name
        if target.exists() and any(target.iterdir()):
            parser.error(f"Use a new output directory. {target} already contains captures.")
        env = dict(os.environ,
                   RUNTRAIL_CAPTURE_DIR=str(target),
                   RUNTRAIL_AUDIT_THEME=theme, RUNTRAIL_AUDIT_WIDTH=str(width),
                   RUNTRAIL_AUDIT_HEIGHT=str(height), RUNTRAIL_AUDIT_SCALE=str(scale),
                   RUNTRAIL_AUDIT_LANGUAGE=language,
                   RUNTRAIL_AUDIT_STATES="1" if args.states else "0")
        result = subprocess.run(
            [args.flutter, "test", "--no-pub", "--reporter", "expanded",
             "design_preview/page_audit_test.dart"],
            cwd=args.app.resolve(), env=env, stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT, encoding="utf-8", errors="replace",
        )
        (output / f"{name}.log").write_text(result.stdout, encoding="utf-8")
        images = sorted(path.name for path in target.glob("*.png"))
        expected = STATES if args.states else SCENES
        missing = sorted(expected - {Path(name).stem for name in images})
        results[name] = {"theme": theme, "size": [width, height], "textScale": scale,
                         "language": language, "exitCode": result.returncode, "screens": images,
                         "missing": missing}
        print(f"{name}: {len(images)} renders, exit {result.returncode}", flush=True)
    (output / "results.json").write_text(
        json.dumps(results, ensure_ascii=False, indent=2) + "\n", encoding="utf-8",
    )
    return int(any(result["exitCode"] or result["missing"] for result in results.values()))


if __name__ == "__main__":
    sys.exit(main())
