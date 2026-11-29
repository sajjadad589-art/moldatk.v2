"""Generate a disposable iOS simulator project, never overwrite platform sources."""
from pathlib import Path
import shutil
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
dest = root / "ios"
if dest.exists():
    raise SystemExit("Existing iOS source; refusing to overwrite.")
flutter = shutil.which("flutter")
if not flutter:
    raise SystemExit("Pinned Flutter SDK required.")

with tempfile.TemporaryDirectory() as tmp:
    generated = Path(tmp) / "preview"
    subprocess.run([
        flutter, "create", "--no-pub", "--platforms=ios",
        "--org", "com.mwaldatk", "--project-name", "preview", str(generated),
    ], check=True)
    project = generated / "ios"
    pbx = project / "Runner.xcodeproj" / "project.pbxproj"
    if "com.mwaldatk.preview" not in pbx.read_text(encoding="utf-8"):
        raise SystemExit("Unexpected iOS bundle identity.")
    shutil.copytree(project, dest)
print("Generated isolated simulator project com.mwaldatk.preview.")
