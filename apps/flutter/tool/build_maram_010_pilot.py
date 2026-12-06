"""Build an isolated Android or unsigned iOS pilot for the Maram staging host.

Requires Flutter 3.38.5, Android SDK and an unused generated Android directory.
Set MOLDATK_MARAM_PUBLISHABLE_KEY outside source control (public anon key only).
Use --synthetic-confirmed only after the backend is confirmed isolated.
"""
import argparse
import base64
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import urllib.error
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
ORIGIN = "https://moldatk-stage-api.codunia.com"
PACKAGE = "com.mwaldatk.app.maram010"
KEY_ENV = "MOLDATK_MARAM_PUBLISHABLE_KEY"


def is_public_key(key):
    if not key or len(key) > 4096:
        return False
    if re.fullmatch(r"sb_publishable_[A-Za-z0-9_-]+", key):
        return True
    if not re.fullmatch(r"[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+", key):
        return False
    part = key.split(".")[1]
    try:
        claims = json.loads(base64.urlsafe_b64decode(part + "=" * (-len(part) % 4)))
    except (ValueError, UnicodeError):
        return False
    return isinstance(claims, dict) and claims.get("role") == "anon"


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def require_auth_gateway(key):
    req = urllib.request.Request(
        ORIGIN + "/auth/v1/health",
        headers={"apikey": key, "Authorization": f"Bearer {key}"},
    )
    try:
        with urllib.request.build_opener(NoRedirect()).open(req, timeout=10) as rsp:
            if rsp.status != 200 or rsp.headers.get_content_type() != "application/json":
                raise SystemExit("Expected JSON from the Maram Auth health endpoint.")
            health = json.loads(rsp.read(8192))
            if not isinstance(health, dict) or health.get("name") != "GoTrue":
                raise SystemExit("The Maram endpoint did not identify the Auth service.")
    except urllib.error.HTTPError as exc:
        raise SystemExit(f"Maram Auth preflight failed (HTTP {exc.code}).") from None
    except (OSError, ValueError):
        raise SystemExit("Maram Auth preflight failed (DNS, TLS or response).") from None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--synthetic-confirmed", action="store_true")
    parser.add_argument("--preflight-only", action="store_true")
    args = parser.parse_args()
    if not args.synthetic_confirmed:
        parser.error("Confirm this host uses an isolated synthetic-only database.")
    key = os.environ.get(KEY_ENV, "")
    if not is_public_key(key):
        parser.error(f"Set {KEY_ENV} to the Maram staging public client key.")
    require_auth_gateway(key)
    if args.preflight_only:
        print("Maram Auth responds over HTTPS. This is not a sync test.")
        return
    flutter = shutil.which("flutter")
    if not flutter:
        parser.error("Install the pinned Flutter SDK and Android build tools.")
    defines = [
        "--dart-define=APP_ENV=staging",
        "--dart-define=ENABLE_SELF_HOSTED_STAGING=true",
        "--dart-define=STAGING_API_HOST=moldatk-stage-api.codunia.com",
        f"--dart-define=SUPABASE_URL={ORIGIN}",
        f"--dart-define=SUPABASE_PUBLISHABLE_KEY={key}",
        "--dart-define=ENABLE_STAGING_LOCAL_CACHE=true",
    ]
    android = ROOT / "android"
    if android.exists():
        parser.error("Use a clean checkout without an Android directory.")
    subprocess.run(["python3", "tool/bootstrap_android.py"], cwd=ROOT, check=True)
    gradle = android / "app/build.gradle.kts"
    content = gradle.read_text(encoding="utf-8")
    marker = 'applicationId = "com.mwaldatk.app.dev"'
    if content.count(marker) != 1:
        parser.error("Unexpected Android package configuration.")
    gradle.write_text(content.replace(marker, f'applicationId = "{PACKAGE}"'), encoding="utf-8")
    manifest = android / "app/src/main/AndroidManifest.xml"
    content = manifest.read_text(encoding="utf-8")
    marker = 'android:label="app"'
    if content.count(marker) != 1:
        parser.error("Unexpected Android launcher configuration.")
    content = content.replace(marker, 'android:label="مولدتك 0.1.0 | مرام"')
    manifest_end = content.index(">", content.index("<manifest")) + 1
    permissions = "".join(
        f'\n    <uses-permission android:name="{permission}"/>'
        for permission in ("android.permission.INTERNET", "android.permission.CAMERA")
        if permission not in content
    )
    manifest.write_text(
        content[:manifest_end] + permissions + content[manifest_end:],
        encoding="utf-8",
    )
    for argv in [
        [flutter, "pub", "get"],
        [flutter, "analyze"],
        [flutter, "test"],
        [
            flutter, "build", "apk", "--debug", "--target-platform=android-arm64",
            *defines,
        ],
    ]:
        result = subprocess.run(argv, cwd=ROOT, check=False)
        if result.returncode:
            raise SystemExit(f"Flutter {argv[1]} failed (exit {result.returncode}).")
    apk = ROOT / "build/app/outputs/flutter-apk/app-debug.apk"
    output = apk.with_name("Moldatk-0.1.0-Maram-Read-Pilot-arm64.apk")
    shutil.copyfile(apk, output)
    with output.open("rb") as stream:
        sha = hashlib.file_digest(stream, "sha256").hexdigest()
    output.with_suffix(".apk.sha256").write_text(f"{sha}  {output.name}\n", encoding="ascii")
    print(f"Built {output.name}. Read-only pilot: subscriber writes and payments are not enabled.")


if __name__ == "__main__":
    main()
