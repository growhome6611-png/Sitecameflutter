"""Local JDK check of policy and injected code against synthetic Camera2 classes.
Not a substitute for compiling the real Android plugin or device testing.
Run: python3 test/native/test_shutter_patch.py
"""
import sys, tempfile, subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'scripts'))
from patch_shutter import patch_shutter

def put(base,path,text):
    p=base/path;p.parent.mkdir(parents=True,exist_ok=True);p.write_text(text);return p

with tempfile.TemporaryDirectory() as td:
    root=Path(td); src=root/'android/src/main/java'; pkg=src/'io/flutter/plugins/camera'
    put(src,'androidx/annotation/Keep.java','package androidx.annotation; public @interface Keep {}')
    put(src,'android/os/SystemClock.java','package android.os; public class SystemClock { public static long now; public static long elapsedRealtime(){return now;} }')
    put(src,'android/hardware/camera2/CaptureRequest.java','''package android.hardware.camera2;
public class CaptureRequest {
 public static class Key<T>{}
 public static final Key<Integer> CONTROL_AF_MODE=new Key<>(),CONTROL_AE_MODE=new Key<>(),FLASH_MODE=new Key<>(),CONTROL_AF_TRIGGER=new Key<>(),CONTROL_AE_PRECAPTURE_TRIGGER=new Key<>();
 public static final int CONTROL_AF_MODE_CONTINUOUS_PICTURE=4,CONTROL_AE_MODE_ON=1,FLASH_MODE_OFF=0,CONTROL_AF_TRIGGER_IDLE=0,CONTROL_AE_PRECAPTURE_TRIGGER_IDLE=0;
 public <T> T get(Key<T> key){return (T)(Integer)(key==CONTROL_AF_MODE?4:key==CONTROL_AE_MODE?1:0);}
 public static class Builder { public CaptureRequest request=new CaptureRequest(); public CaptureRequest build(){return request;} }
}''')
    put(src,'android/hardware/camera2/CaptureResult.java','''package android.hardware.camera2;
public class CaptureResult {
 public static class Key<T>{}
 public static final Key<Integer> CONTROL_AF_STATE=new Key<>(),CONTROL_AE_STATE=new Key<>(),CONTROL_AWB_STATE=new Key<>(),LENS_STATE=new Key<>();
 public static final int CONTROL_AF_STATE_PASSIVE_FOCUSED=2,CONTROL_AE_STATE_CONVERGED=2,CONTROL_AWB_STATE_CONVERGED=2,CONTROL_AWB_STATE_LOCKED=3,LENS_STATE_STATIONARY=0;
 public boolean good=true; public <T> T get(Key<T> key){return (T)(Integer)(key==LENS_STATE?0:good?2:1);}
}''')
    put(src,'android/hardware/camera2/TotalCaptureResult.java','package android.hardware.camera2; public class TotalCaptureResult extends CaptureResult {}')
    put(src,'android/hardware/camera2/CameraCaptureSession.java','''package android.hardware.camera2;
public class CameraCaptureSession { public void setRepeatingRequest(CaptureRequest r,Object cb,Object h){} }''')
    cam=put(pkg,'Camera.java','''package io.flutter.plugins.camera;
import android.hardware.camera2.*;
class Camera {
  enum FocusMode {auto,locked}
  enum ResolutionPreset {high,veryHigh}
  static class AutoFocusFeature { FocusMode getValue(){return FocusMode.auto;} }
  static class Settings { ResolutionPreset resolutionPreset=ResolutionPreset.high; }
  Settings videoCaptureSettings=new Settings();
  boolean recordingVideo=false,pausedPreview=false;
  CameraCaptureSession captureSession=new CameraCaptureSession();
  CaptureRequest.Builder previewRequestBuilder=new CaptureRequest.Builder();
  CameraCaptureCallback cameraCaptureCallback=new CameraCaptureCallback();
  Object backgroundHandler=null;
  int direct,normal;
  void refresh(){
        captureSession.setRepeatingRequest(
            previewRequestBuilder.build(), cameraCaptureCallback, backgroundHandler);
  }
  void take(){
    AutoFocusFeature autoFocusFeature=new AutoFocusFeature();boolean isAutoFocusSupported=true;
    if (isAutoFocusSupported && autoFocusFeature.getValue() == FocusMode.auto) {
      runPictureAutoFocus();
    }
  }
  void runPictureAutoFocus(){normal++;}
  void takePictureAfterPrecapture(){direct++;}
}
''')
    cb=put(pkg,'CameraCaptureCallback.java','''package io.flutter.plugins.camera;
import android.hardware.camera2.*;
enum CameraState {STATE_PREVIEW,STATE_CAPTURING}
class CameraCaptureCallback {
  private CameraState cameraState;
  void process(CaptureResult result){}
  void preview(){cameraState=CameraState.STATE_PREVIEW;}
  public void onCaptureCompleted(CameraCaptureSession session,CaptureRequest request,TotalCaptureResult result){
    process(result);
  }
}
''')
    # Failure should not leave a half-patched package.
    original=cb.read_text();cb.write_text(original.replace('    process(result);','    process(/* changed */result);'))
    cam_before=cam.read_bytes()
    try:patch_shutter(root);raise AssertionError('missing anchor should fail')
    except RuntimeError:pass
    assert cam.read_bytes()==cam_before
    cb.write_text(original)
    patch_shutter(root);once=(cam.read_bytes(),cb.read_bytes())
    patch_shutter(root);assert once==(cam.read_bytes(),cb.read_bytes())
    put(pkg,'PatchIntegrationTest.java','''package io.flutter.plugins.camera;
import android.hardware.camera2.*;
import android.os.SystemClock;
public class PatchIntegrationTest {
 static void frames(Camera c,long t,boolean good){
   TotalCaptureResult r=new TotalCaptureResult();r.good=good;c.cameraCaptureCallback.preview();
   SystemClock.now=t;c.cameraCaptureCallback.onCaptureCompleted(c.captureSession,c.previewRequestBuilder.build(),r);
   SystemClock.now=t+30;c.cameraCaptureCallback.onCaptureCompleted(c.captureSession,c.previewRequestBuilder.build(),r);
 }
 static void check(boolean x){if(!x)throw new AssertionError();}
 public static void main(String[] a){
   Camera c=new Camera();c.refresh();frames(c,100,true);c.take();check(c.normal==1&&c.direct==0);
   SitecamCapturePolicy.setEnabled(true);frames(c,200,true);c.take();check(c.direct==1);
   c.take();check(c.normal==2);frames(c,300,false);c.take();check(c.normal==3);
   frames(c,400,true);SystemClock.now=600;c.take();check(c.normal==4);
   frames(c,700,true);c.videoCaptureSettings.resolutionPreset=Camera.ResolutionPreset.veryHigh;c.take();check(c.normal==5);
   c.videoCaptureSettings.resolutionPreset=Camera.ResolutionPreset.high;c.refresh();frames(c,800,true);
   c.previewRequestBuilder.request=new CaptureRequest();c.take();check(c.normal==6);
   System.out.println("PASS: injected capture routing, disabled/default, fresh, stale, invalid, changed request, quality guard");
 }
}''')
    files=[str(p) for p in src.rglob('*.java')]+[str(ROOT/'test/native/SitecamCapturePolicyTest.java')]
    classes=root/'classes';classes.mkdir()
    subprocess.run(['javac','-d',str(classes),*files],check=True)
    for name in ('SitecamCapturePolicyTest','PatchIntegrationTest'):
        subprocess.run(['java','-cp',str(classes),'io.flutter.plugins.camera.'+name],check=True)
    print('PASS: patch idempotence and anchor mismatch protection')
