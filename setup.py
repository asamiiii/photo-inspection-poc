"""Generate Flutter platform scaffolding and configure foreground permissions."""
from pathlib import Path
import plistlib
import shutil
import subprocess
import xml.etree.ElementTree as ET

root = Path(__file__).resolve().parent
flutter = shutil.which("flutter")
if flutter is None:
    raise SystemExit("Install a current stable Flutter SDK and add it to PATH.")

source_files = [root / "pubspec.yaml", root / "lib" / "main.dart"]
source_contents = {path: path.read_bytes() for path in source_files}
test = root / "test" / "widget_test.dart"
test_already_exists = test.exists()
try:
    subprocess.run(
        [flutter, "create", "--platforms=android,ios,web",
         "--project-name=photo_inspection_poc", "--no-pub", "."],
        cwd=root,
        check=True,
    )
finally:
    for path, content in source_contents.items():
        path.write_bytes(content)
    if not test_already_exists:
        test.unlink(missing_ok=True)

android_ns = "http://schemas.android.com/apk/res/android"
ET.register_namespace("android", android_ns)
manifest = root / "android/app/src/main/AndroidManifest.xml"
tree = ET.parse(manifest)
name = f"{{{android_ns}}}name"
for permission in ("ACCESS_COARSE_LOCATION", "ACCESS_FINE_LOCATION"):
    value = f"android.permission.{permission}"
    if not any(node.get(name) == value for node in tree.findall("uses-permission")):
        tree.getroot().insert(0, ET.Element("uses-permission", {name: value}))
tree.write(manifest, encoding="utf-8")

info = root / "ios/Runner/Info.plist"
settings = plistlib.loads(info.read_bytes())
settings.update(
    NSCameraUsageDescription="Take an inspection photo.",
    NSPhotoLibraryUsageDescription="Choose an inspection photo.",
    NSLocationWhenInUseUsageDescription="Add current coordinates to the inspection photo.",
)
info.write_bytes(plistlib.dumps(settings, sort_keys=False))
