"""Sitecam 7.11 optional native fast shutter on pinned camera_android 0.10.11+1.
Patch only the private build-local plugin. If anchors differ, stop the build.
"""
from pathlib import Path
import shutil

MARK = 'SITECAM_ADAPTIVE_SHUTTER_V711'


def replace_one(text, anchor, replacement, label):
    if text.count(anchor) != 1:
        raise RuntimeError(f'Unexpected camera_android source: {label} ({text.count(anchor)} matches)')
    return text.replace(anchor, replacement, 1)


def patch_shutter(package):
    src = package / 'android/src/main/java/io/flutter/plugins/camera'
    cam = src / 'Camera.java'
    cb = src / 'CameraCaptureCallback.java'
    c, b = cam.read_text(), cb.read_text()
    if MARK in c or MARK in b:
        if MARK in c and MARK in b and (src/'SitecamCapturePolicy.java').is_file():
            return
        raise RuntimeError('Incomplete adaptive shutter patch')
    b = replace_one(b, '  private CameraState cameraState;', '''  private volatile CameraState cameraState;
  // SITECAM_ADAPTIVE_SHUTTER_V711: fresh, settled preview metadata only.
  private final SitecamCapturePolicy sitecamGate = new SitecamCapturePolicy();

  void sitecamRegister(CameraCaptureSession session, CaptureRequest request) {
    sitecamGate.register(session, request);
  }

  boolean sitecamCanCapture(CameraCaptureSession session, CaptureRequest request) {
    return sitecamGate.consume(session, request, android.os.SystemClock.elapsedRealtime());
  }

  private void sitecamObserve(CameraCaptureSession session, CaptureRequest request, TotalCaptureResult result) {
    if (!SitecamCapturePolicy.isEnabled()) return;
    Integer af = result.get(CaptureResult.CONTROL_AF_STATE);
    Integer ae = result.get(CaptureResult.CONTROL_AE_STATE);
    Integer awb = result.get(CaptureResult.CONTROL_AWB_STATE);
    Integer lens = result.get(CaptureResult.LENS_STATE);
    boolean settled = cameraState == CameraState.STATE_PREVIEW
        && java.util.Objects.equals(request.get(CaptureRequest.CONTROL_AF_MODE), CaptureRequest.CONTROL_AF_MODE_CONTINUOUS_PICTURE)
        && java.util.Objects.equals(request.get(CaptureRequest.CONTROL_AE_MODE), CaptureRequest.CONTROL_AE_MODE_ON)
        && java.util.Objects.equals(request.get(CaptureRequest.FLASH_MODE), CaptureRequest.FLASH_MODE_OFF)
        && (request.get(CaptureRequest.CONTROL_AF_TRIGGER) == null
            || request.get(CaptureRequest.CONTROL_AF_TRIGGER) == CaptureRequest.CONTROL_AF_TRIGGER_IDLE)
        && (request.get(CaptureRequest.CONTROL_AE_PRECAPTURE_TRIGGER) == null
            || request.get(CaptureRequest.CONTROL_AE_PRECAPTURE_TRIGGER) == CaptureRequest.CONTROL_AE_PRECAPTURE_TRIGGER_IDLE)
        && java.util.Objects.equals(af, CaptureResult.CONTROL_AF_STATE_PASSIVE_FOCUSED)
        && java.util.Objects.equals(ae, CaptureResult.CONTROL_AE_STATE_CONVERGED)
        && (awb == null || awb == CaptureResult.CONTROL_AWB_STATE_CONVERGED || awb == CaptureResult.CONTROL_AWB_STATE_LOCKED)
        && (lens == null || lens == CaptureResult.LENS_STATE_STATIONARY);
    sitecamGate.observe(session, request, settled, android.os.SystemClock.elapsedRealtime());
  }''', 'callback state')
    b = replace_one(b, '    process(result);', '''    sitecamObserve(session, request, result);
    process(result);''', 'total result callback')
    c = replace_one(c, '''        captureSession.setRepeatingRequest(
            previewRequestBuilder.build(), cameraCaptureCallback, backgroundHandler);''', '''        CaptureRequest sitecamPreviewRequest = previewRequestBuilder.build();
        cameraCaptureCallback.sitecamRegister(captureSession, sitecamPreviewRequest);
        captureSession.setRepeatingRequest(
            sitecamPreviewRequest, cameraCaptureCallback, backgroundHandler);''', 'repeating request')
    c = replace_one(c, '    if (isAutoFocusSupported && autoFocusFeature.getValue() == FocusMode.auto) {', '''    // SITECAM_ADAPTIVE_SHUTTER_V711: opt-in, fast profile only. If any condition fails,
    // retain the complete upstream AF/AE sequence. Never reuse a preview image.
    boolean sitecamTrial = SitecamCapturePolicy.isEnabled()
        && videoCaptureSettings.resolutionPreset == ResolutionPreset.high;
    boolean sitecamDirect = sitecamTrial && !recordingVideo && !pausedPreview
        && captureSession != null && previewRequestBuilder != null
        && isAutoFocusSupported && autoFocusFeature.getValue() == FocusMode.auto
        && cameraCaptureCallback.sitecamCanCapture(captureSession, previewRequestBuilder.build());
    if (sitecamTrial) SitecamCapturePolicy.record(sitecamDirect);
    if (sitecamDirect) {
      takePictureAfterPrecapture();
      return;
    }
    if (isAutoFocusSupported && autoFocusFeature.getValue() == FocusMode.auto) {''', 'still capture entry')
    # Explicitly preserve normal capture completion/unlock logic. No retry after submission.
    # Write only after all anchors validated to prevent partially patched source.
    cam.write_text(c)
    cb.write_text(b)
    shutil.copy2(Path(__file__).with_name('SitecamCapturePolicy.java'), src/'SitecamCapturePolicy.java')
