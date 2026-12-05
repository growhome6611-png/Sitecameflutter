"""Generate platform scaffolding without overwriting source files. Run from any directory."""
from pathlib import Path
import shutil, subprocess, plistlib, re, sys
root = Path(__file__).resolve().parents[1]
out = root / '.build' / 'sitecam_flutter'
out.parent.mkdir(exist_ok=True)
flutter = shutil.which('flutter') or shutil.which('flutter.bat')
if not flutter: sys.exit('Install Flutter stable and add it to PATH first.')
if not out.exists():
    subprocess.run([flutter, 'create', '--no-pub', '--org', 'com.growhome', '--project-name', 'sitecam_flutter', '--platforms=android,ios,web', str(out)], check=True)
for name in ('lib', 'assets'):
    shutil.copytree(root / name, out / name, dirs_exist_ok=True)
shutil.copy2(root / 'pubspec.yaml', out / 'pubspec.yaml')
options = out / 'analysis_options.yaml'
if options.exists(): options.unlink()  # generated template references flutter_lints, not a pilot dependency
test = out / 'test' / 'widget_test.dart'
if test.exists() and 'MyApp' in test.read_text(): test.unlink()
manifest = out / 'android/app/src/main/AndroidManifest.xml'
s = manifest.read_text()
if 'xmlns:tools=' not in s:
    s = s.replace('<manifest ' , '<manifest xmlns:tools="http://schemas.android.com/tools" ', 1)
if 'android.permission.CAMERA' not in s:
    s = s.replace('<application', '<uses-permission android:name="android.permission.CAMERA" />\n    <uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="29" tools:replace="android:maxSdkVersion" />\n    <uses-feature android:name="android.hardware.camera" android:required="false" />\n    <application', 1)
s = s.replace('android:maxSdkVersion="29" />', 'android:maxSdkVersion="29" tools:replace="android:maxSdkVersion" />')
s = s.replace('android:label="sitecam_flutter"', 'android:label="Sitecam Flutter"')
if 'android:name=".LegacyCameraActivity"' not in s:
    s = s.replace('</application>', '<activity android:name=".LegacyCameraActivity" android:exported="false" android:screenOrientation="portrait" />\n    </application>', 1)
manifest.write_text(s)
gradle = out / 'android/app/build.gradle.kts'
if gradle.exists():
    s = gradle.read_text(); s = re.sub(r'minSdk\s*=\s*flutter\.minSdkVersion', 'minSdk = 24', s); gradle.write_text(s)
plist = out / 'ios/Runner/Info.plist'
with plist.open('rb') as f: p = plistlib.load(f)
p.update({'CFBundleDisplayName': 'Sitecam Flutter', 'NSCameraUsageDescription': 'Chup anh cong truong.', 'NSMicrophoneUsageDescription': 'Quyen micro cho camera (khong dung trong ban thu nghiem).', 'NSPhotoLibraryAddUsageDescription': 'Luu anh cong truong vao thu vien.', 'NSPhotoLibraryUsageDescription': 'Luu anh cong truong vao thu vien.'})
with plist.open('wb') as f: plistlib.dump(p, f)
activity = out / 'android/app/src/main/kotlin/com/growhome/sitecam_flutter/MainActivity.kt'
if not activity.exists():
    raise RuntimeError(f'Expected generated Kotlin activity: {activity}')
shutil.copy2(root / 'scripts/MainActivity.kt', activity)
shutil.copy2(root / 'scripts/LegacyCameraActivity.kt', activity.parent / 'LegacyCameraActivity.kt')
print(out)
