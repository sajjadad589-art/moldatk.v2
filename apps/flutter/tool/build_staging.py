"""Build an isolated staging debug APK; never enable financial writes."""
import argparse
import base64
import binascii
import json
import os
from pathlib import Path
import re
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]
PRODUCTION_REF = "adluynhkikoodjljoxeu"


def public_key(key, allow_legacy=False):
    if re.fullmatch(r"sb_publishable_[A-Za-z0-9_-]+", key):
        return True
    if not allow_legacy or len(key) > 4096 or not re.fullmatch(
        r"[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+", key
    ):
        return False
    try:
        payload = key.split(".")[1]
        decoded = json.loads(base64.urlsafe_b64decode(payload + "=" * (-len(payload) % 4)))
        return isinstance(decoded, dict) and decoded.get("role") == "anon"
    except (ValueError, UnicodeError, binascii.Error):
        return False


def build_defines():
    host = os.environ.get("STAGING_API_HOST", "").strip()
    project = os.environ.get("STAGING_PROJECT_REF", "").strip()
    key = os.environ.get("SUPABASE_PUBLISHABLE_KEY", "").strip()
    if host:
        if project or not re.fullmatch(
            r"moldatk-(stage|staging)(-[a-z0-9]+)*\.codunia\.com", host
        ):
            raise SystemExit("Set a dedicated Codunia staging host; clear the hosted project ref.")
        if not public_key(key, allow_legacy=True):
            raise SystemExit("Use only a staging anon or publishable client key.")
        target = [
            "--dart-define=ENABLE_SELF_HOSTED_STAGING=true",
            f"--dart-define=STAGING_API_HOST={host}",
            f"--dart-define=SUPABASE_URL=https://{host}",
        ]
    else:
        if not re.fullmatch(r"[a-z0-9]{20}", project) or project == PRODUCTION_REF:
            raise SystemExit("A separate non-production staging project is required.")
        if not public_key(key):
            raise SystemExit("Use a staging publishable key, never an admin key.")
        target = [
            f"--dart-define=STAGING_PROJECT_REF={project}",
            f"--dart-define=SUPABASE_URL=https://{project}.supabase.co",
        ]
    return [
        "--dart-define=APP_ENV=staging",
        *target,
        f"--dart-define=SUPABASE_PUBLISHABLE_KEY={key}",
        "--dart-define=ENABLE_STAGING_LOCAL_CACHE=true",
    ]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--validate-only", action="store_true")
    args = parser.parse_args()
    defines = build_defines()
    if args.validate_only:
        print("Isolated staging configuration validated.")
        return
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
        [flutter, "build", "apk", "--debug", *defines],
    ]:
        if subprocess.run(command, cwd=ROOT).returncode:
            raise SystemExit("Staging build step failed.")
    print("Read-only staging debug APK: build/app/outputs/flutter-apk/app-debug.apk")
    print("No release, production connection or financial writes enabled.")


if __name__ == "__main__":
    main()
