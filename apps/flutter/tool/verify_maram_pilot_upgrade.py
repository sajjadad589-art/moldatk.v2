"""Check whether a replacement APK is suitable for the *isolated* Maram pilot.

This is an offline preflight, not proof of device installation/session retention.
It never installs/uninstalls an app, uses a keystore, or accesses a server.
"""
from argparse import ArgumentParser
from dataclasses import dataclass
from pathlib import Path
import re
import subprocess
from zipfile import ZipFile, BadZipFile

PILOT_ID = "com.mwaldatk.app.maramnext"


@dataclass(frozen=True)
class Apk:
    package: str
    code: int
    signers: frozenset[str]
    arm64: bool


def output(executable: Path, *args: str) -> str:
    return subprocess.run(
        [str(executable), *args], check=True, capture_output=True, text=True
    ).stdout


def inspect(path: Path, tools: Path) -> Apk:
    # Never infer app identity or ABI from the filename.
    badging = output(tools / "aapt2", "dump", "badging", str(path))
    meta = re.search(r"^package: name='([^']+)' versionCode='([0-9]+)'", badging, re.M)
    if meta is None:
        raise ValueError("No package ID/version code in APK manifest")
    signatures = output(tools / "apksigner", "verify", "--print-certs", str(path))
    signers = frozenset(re.findall(
        r"^Signer #[0-9]+ certificate SHA-256 digest: ([0-9a-fA-F]{64})$",
        signatures,
        re.M | re.I,
    ))
    if len(signers) != 1:
        raise ValueError("Expected exactly one verified APK signer")
    with ZipFile(path) as package:
        arm64 = "lib/arm64-v8a/libflutter.so" in package.namelist()
    return Apk(meta[1], int(meta[2]), frozenset(x.lower() for x in signers), arm64)


def require_compatible(old: Apk, candidate: Apk) -> None:
    if old.package != PILOT_ID or candidate.package != PILOT_ID:
        raise ValueError("Not the same isolated Maram pilot package; do not uninstall anything")
    if not old.signers or candidate.signers != old.signers:
        raise ValueError("APK signing certificate does not match")
    if candidate.code <= old.code:
        raise ValueError("Candidate version code must be greater than the installed pilot")
    if not candidate.arm64:
        raise ValueError("Candidate is missing arm64-v8a")


def main() -> int:
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("--build-tools", type=Path, required=True)
    parser.add_argument("baseline", type=Path)
    parser.add_argument("candidate", type=Path)
    args = parser.parse_args()
    try:
        old = inspect(args.baseline, args.build_tools.resolve())
        candidate = inspect(args.candidate, args.build_tools.resolve())
        require_compatible(old, candidate)
    except (OSError, ValueError, BadZipFile, subprocess.CalledProcessError) as exc:
        print(f"Preflight refused: {exc}")
        return 1
    print(f"Offline preflight passed: {PILOT_ID}, {old.code} -> {candidate.code}.")
    print("Still verify an actual upgrade and saved QR session on the test phone.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
