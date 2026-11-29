"""Build a debug-only Flutter staging APK without modifying production.

Requires a separately provisioned Supabase staging project. Never creates one,
deploys SQL, enables financial writes, signs a release or publishes to a store.
"""
from pathlib import Path
import os
import re
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]
PRODUCTION_REF = "adluynhkikoodjljoxeu"


def main():
    project = os.environ.get("STAGING_PROJECT_REF", "").strip()
    publishable = os.environ.get("SUPABASE_PUBLISHABLE_KEY", "").strip()
    if not re.fullmatch(r"[a-z0-9]{20}", project) or project == PRODUCTION_REF:
        raise SystemExit("A separate non-production staging project is required.")
    if not re.fullmatch(r"sb_publishable_[A-Za-z0-9_-]+", publishable):
        raise SystemExit("Use a staging publishable key, never an admin key.")
    flutter = shutil.which("flutter")
    if not flutter:
        raise SystemExit("Install pinned Flutter 3.38.5 first.")
    if not (ROOT / "android").is_dir():
        subprocess.run(
            ["python3", str(ROOT / "tool" / "bootstrap_android.py")],
            cwd=ROOT, check=True,
        )
    for command in [
        [flutter, "pub", "get"],
        [flutter, "analyze"],
        [flutter, "test"],
        [
            flutter, "build", "apk", "--debug",
            "--dart-define=APP_ENV=staging",
            f"--dart-define=STAGING_PROJECT_REF={project}",
            f"--dart-define=SUPABASE_URL=https://{project}.supabase.co",
            f"--dart-define=SUPABASE_PUBLISHABLE_KEY={publishable}",
            "--dart-define=ENABLE_STAGING_LOCAL_CACHE=true",
        ],
    ]:
        subprocess.run(command, cwd=ROOT, check=True)
    print("Read-only staging debug APK: build/app/outputs/flutter-apk/app-debug.apk")
    print("No release, production connection or financial writes enabled.")


if __name__ == "__main__":
    main()
