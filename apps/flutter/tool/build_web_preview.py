"""Build the isolated Flutter browser preview, not the production site."""
from pathlib import Path
import json
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]
REPO = ROOT.parents[1]


def main():
    icons = ROOT / "web" / "icons"
    icons.mkdir(parents=True, exist_ok=True)
    for source, target in (
        ("moldatk-icon-192-v6.png", "icon-192.png"),
        ("moldatk-icon-512-v6.png", "icon-512.png"),
        ("moldatk-apple-touch-v6.png", "apple-touch-icon.png"),
    ):
        shutil.copyfile(REPO / "public" / "icons" / source, icons / target)
    subprocess.run(["flutter", "pub", "get"], cwd=ROOT, check=True)
    subprocess.run(
        ["flutter", "build", "web", "--release",
         "--target", "lib/main_web_preview.dart", "--pwa-strategy=none"],
        cwd=ROOT, check=True,
    )
    output = ROOT / "build" / "web"
    for name in ("index.html", "main.dart.js", "flutter_bootstrap.js",
                 "manifest.json", "icons/apple-touch-icon.png",
                 "icons/icon-192.png", "icons/icon-512.png"):
        if not (output / name).is_file():
            raise SystemExit("Missing browser asset: " + name)
    manifest = json.loads((output / "manifest.json").read_text())
    if manifest["display"] != "standalone" or manifest["scope"] != "./":
        raise SystemExit("Invalid web preview manifest")
    print("Isolated web UI built. No live backend or offline reload support.")


if __name__ == "__main__":
    main()
