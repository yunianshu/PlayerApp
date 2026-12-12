"""Render installed Flutter production widgets for the sixteen-theme review."""

import argparse
import json
import os
from pathlib import Path
import subprocess

from android_catalog import THEMES
from capture_pages import SCENES


CASES = {
    "pages": (390, 844, 1, sorted(SCENES)),
    "tasks-320": (320, 640, 2, ["courses", "course", "running", "weight-editor"]),
    "landscape-calendar": (640, 320, 2, ["marathon"]),
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("flutter")
    parser.add_argument("app", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--themes", choices=list(THEMES)[:-1], nargs="+", default=list(THEMES)[:-1])
    parser.add_argument("--configs", choices=CASES, nargs="+", default=list(CASES))
    parser.add_argument("--scenes", choices=sorted({name for _, _, _, scenes in CASES.values() for name in scenes}),
                        nargs="+", help="Limit each configuration to these production scenes.")
    args = parser.parse_args()
    failed = False
    for theme in args.themes:
        for config in args.configs:
            width, height, scale, cases = CASES[config]
            if args.scenes:
                cases = [name for name in cases if name in args.scenes]
                if not cases:
                    continue
            out = args.output.resolve() / config / theme
            out.mkdir(parents=True, exist_ok=True)
            if any(out.iterdir()):
                raise FileExistsError(f"Choose fresh output; files already exist in {out}")
            env = dict(os.environ, RUNTRAIL_CAPTURE_DIR=str(out), RUNTRAIL_AUDIT_THEME=theme,
                       RUNTRAIL_AUDIT_WIDTH=str(width), RUNTRAIL_AUDIT_HEIGHT=str(height),
                       RUNTRAIL_AUDIT_LANGUAGE="zh", RUNTRAIL_AUDIT_SCALE=str(scale),
                       RUNTRAIL_AUDIT_CASES=",".join(cases))
            if config == "landscape-calendar":
                env["RUNTRAIL_AUDIT_FOCUS_CALENDAR"] = "1"
            run = subprocess.run(
                [args.flutter, "test", "--no-pub", "--reporter", "expanded",
                 "design_preview/page_audit_test.dart"],
                cwd=args.app.resolve(), env=env, stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT, encoding="utf-8", errors="replace",
            )
            actual = sorted(p.stem for p in out.glob("*.png"))
            missing = sorted(set(cases) - set(actual))
            result = {"theme": theme, "size": [width, height], "scale": scale,
                      "language": "zh", "exitCode": run.returncode, "scenes": actual, "missing": missing}
            (out / "result.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n",
                                             encoding="utf-8")
            if missing or run.returncode:
                (out / "failure.txt").write_text(run.stdout, encoding="utf-8")
                failed = True
            print(f"{theme} {config}: {len(actual)}/{len(cases)}, exit {run.returncode}", flush=True)
    raise SystemExit(1 if failed else 0)


if __name__ == "__main__":
    main()
