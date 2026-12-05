"""Patch a private build-local copy of pinned camera_android for still photography.
Never alter the shared pub cache. Upstream BSD license stays in copied package.
"""
from pathlib import Path
from urllib.parse import urlparse, unquote
import json, shutil, subprocess

MARK = 'SITECAM_STILL_FOV_V77'

def insert_once(path, anchor, replacement):
    s = path.read_text()
    if s.count(anchor) != 1:
        raise RuntimeError(f'Unexpected pinned camera source: {path.name}: {anchor}')
    path.write_text(s.replace(anchor, replacement, 1))

def patch_package(package):
    src = package / 'android/src/main/java/io/flutter/plugins/camera'
    props = src / 'CameraPropertiesImpl.java'
    feature = src / 'features/resolution/ResolutionFeature.java'
    insert_once(props, '  private final String cameraName;', '''  private final String cameraName;
  public android.hardware.camera2.params.StreamConfigurationMap sitecamStreamMap() {
    return cameraCharacteristics.get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP);
  }''')
    insert_once(feature, '    previewSize = computeBestPreviewSize(cameraId, resolutionPreset);', '''    previewSize = computeBestPreviewSize(cameraId, resolutionPreset);
    // SITECAM_STILL_FOV_V77: use still JPEG sizes rather than video profiles.
    // This app does not record video. Keep recording profiles intact.
    if (cameraProperties instanceof io.flutter.plugins.camera.CameraPropertiesImpl) {
      android.hardware.camera2.params.StreamConfigurationMap streams =
          ((io.flutter.plugins.camera.CameraPropertiesImpl) cameraProperties).sitecamStreamMap();
      if (streams != null) {
        int target = resolutionPreset.ordinal() <= ResolutionPreset.high.ordinal() ? 1280
            : resolutionPreset == ResolutionPreset.veryHigh ? 1920 : 3840;
        Size jpeg = sitecamPick(streams.getOutputSizes(android.graphics.ImageFormat.JPEG), 4.0 / 3.0, target, false);
        if (jpeg != null) {
          double ratio = (double) Math.max(jpeg.getWidth(), jpeg.getHeight()) / Math.min(jpeg.getWidth(), jpeg.getHeight());
          Size preview = sitecamPick(streams.getOutputSizes(android.graphics.SurfaceTexture.class), ratio, 1280, true);
          if (preview != null) {
            captureSize = jpeg;
            previewSize = preview;
            android.util.Log.i("SitecamFOV", "JPEG=" + jpeg + " preview=" + preview);
          }
        }
      }
    }''')
    insert_once(feature, '  private void configureResolution(ResolutionPreset resolutionPreset, int cameraId)', '''  // Prefer matching aspect ratio, then a size close to the requested long edge.
  // Preview stays within 1080p bandwidth where supported. No upscaling here.
  static Size sitecamPick(Size[] sizes, double ratio, int target, boolean preview) {
    if (sizes == null) return null;
    Size best = null;
    double bestScore = Double.POSITIVE_INFINITY;
    for (Size s : sizes) {
      int w = Math.max(s.getWidth(), s.getHeight()), h = Math.min(s.getWidth(), s.getHeight());
      if (h <= 0 || w <= 0) continue;
      if (preview && (w > 1920 || h > 1080)) continue;
      double aspectError = Math.abs(Math.log(((double) w / h) / ratio));
      double sizeError = Math.abs(Math.log((double) w / target));
      double score = (aspectError > 0.015 ? 100 + 100 * aspectError : 0) + sizeError;
      if (score < bestScore) { best = s; bestScore = score; }
    }
    return best;
  }

  private void configureResolution(ResolutionPreset resolutionPreset, int cameraId)''')

def prepare(out, flutter):
    # Resolve the pinned upstream dependency, then copy it into the build directory.
    subprocess.run([flutter, 'pub', 'get'], cwd=out, check=True)
    config = out / '.dart_tool/package_config.json'
    p = next(x for x in json.loads(config.read_text())['packages'] if x['name']=='camera_android')
    uri = urlparse(p['rootUri'])
    upstream = Path(unquote(uri.path)) if uri.scheme=='file' else (config.parent / unquote(p['rootUri'])).resolve()
    import re
    if not re.search(r'^version:\s*0\.10\.11\+1\s*$', (upstream/'pubspec.yaml').read_text(), re.M):
        raise RuntimeError('Unexpected camera_android version; refusing to patch')
    dest = out / 'sitecam_camera_android'
    # If a previous build resolved the patched package, use it as-is (no cache edit).
    if upstream.resolve() != dest.resolve():
        if dest.exists(): shutil.rmtree(dest)
        shutil.copytree(upstream, dest)
        patch_package(dest)
    elif MARK not in (dest/'android/src/main/java/io/flutter/plugins/camera/features/resolution/ResolutionFeature.java').read_text():
        raise RuntimeError('Local camera patch missing')
    # Handle local rebuilds as well as fresh GitHub runners.
    from patch_shutter import patch_shutter
    patch_shutter(dest)
    with (out/'pubspec.yaml').open('a') as f:
        f.write('\ndependency_overrides:\n  camera_android:\n    path: sitecam_camera_android\n')
    subprocess.run([flutter, 'pub', 'get'], cwd=out, check=True)
