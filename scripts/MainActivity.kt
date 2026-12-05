package com.growhome.sitecam_flutter

import android.content.Context
import android.content.Intent
import android.app.Activity
import android.hardware.Camera
import android.hardware.camera2.CameraDevice
import android.os.Handler
import android.os.HandlerThread
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicReference
import java.util.concurrent.atomic.AtomicBoolean
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

@Suppress("DEPRECATION")
class MainActivity : FlutterActivity() {
    private var shutterPool: android.media.SoundPool? = null
    private var shutterSample = 0
    private var shutterLoaded = false
    private fun prepareShutter() {
        try {
            val pool = android.media.SoundPool.Builder().setMaxStreams(2).setAudioAttributes(android.media.AudioAttributes.Builder().setUsage(android.media.AudioAttributes.USAGE_MEDIA).setContentType(android.media.AudioAttributes.CONTENT_TYPE_SONIFICATION).build()).build()
            shutterPool = pool
            pool.setOnLoadCompleteListener { _, id, code -> if(id==shutterSample)shutterLoaded=code==0 }
            shutterSample=pool.load(this,R.raw.sitecam_shutter831,1)
        } catch(_:Exception) { shutterPool?.release();shutterPool=null }
    }
    override fun onDestroy(){shutterPool?.release();shutterPool=null;super.onDestroy()}
    private var captureResult: MethodChannel.Result? = null
    private val requestLegacy = 731
    private val requestDrawing = 732
    private val requestLogo = 733
    private val requestBackup = 734
    private var backupResult: MethodChannel.Result? = null
    private var backupAction = ""
    private var backupWorkspaceSha: String? = null
    private val backups by lazy { BackupFiles.get(applicationContext) }
    private var logoResult: MethodChannel.Result? = null
    private var drawingResult: MethodChannel.Result? = null
    private val workspace by lazy { WorkspaceFiles(applicationContext) }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if(requestCode==requestBackup){
            val pending=backupResult;backupResult=null;val action=backupAction;backupAction="";val sha=backupWorkspaceSha;backupWorkspaceSha=null
            val uri=data?.data
            if(pending!=null){if(resultCode==Activity.RESULT_OK&&uri!=null)backups.run(action,uri,pending,expectedWorkspaceSha=sha,ready={FastPhotos.get(applicationContext).backupReady()})else pending.success(null)}
        }
        if (requestCode == requestDrawing) {
            val pending = drawingResult; drawingResult = null
            val uri = data?.data
            if (pending != null) { if(resultCode == Activity.RESULT_OK && uri != null) workspace.importUri(uri,pending) else pending.success(null) }
        }
        if (requestCode == requestLogo) {
            val pending=logoResult; logoResult=null
            val uri=data?.data
            if(pending!=null){if(resultCode==Activity.RESULT_OK&&uri!=null)FastPhotos.get(applicationContext).importLogo(uri,pending) else pending.success(null)}
        }
        if (requestCode == requestLegacy) {
            val pending = captureResult
            captureResult = null
            if (resultCode == Activity.RESULT_OK) pending?.success(data?.getStringExtra("path"))
            else if (data?.hasExtra("error") == true) pending?.error("LEGACY", data.getStringExtra("error"), null)
            else pending?.success(null)
        }
    }

    private fun probeCamera2(manager: CameraManager, id: String): String {
        val thread = HandlerThread("sitecam-probe").apply { start() }
        val handler = Handler(thread.looper)
        val latch = CountDownLatch(1)
        val outcome = AtomicReference("timeout")
        val finished = AtomicBoolean(false)
        val callback = object : CameraDevice.StateCallback() {
            override fun onOpened(camera: CameraDevice) {
                camera.close()
                if (!finished.get()) outcome.set("OPEN OK")
                latch.countDown()
                thread.quitSafely()
            }
            override fun onDisconnected(camera: CameraDevice) {
                camera.close(); outcome.set("disconnected"); latch.countDown(); thread.quitSafely()
            }
            override fun onError(camera: CameraDevice, error: Int) {
                camera.close(); outcome.set("error $error"); latch.countDown(); thread.quitSafely()
            }
        }
        return try {
            manager.openCamera(id, callback, handler)
            val completed = latch.await(4, TimeUnit.SECONDS)
            finished.set(true)
            // A late callback still closes the camera. Do not quit its handler early.
            if (!completed) handler.postDelayed({ thread.quitSafely() }, 15000)
            if (completed) outcome.get() else "timeout; stop scan"
        } catch (e: Exception) { thread.quitSafely(); "${e.javaClass.simpleName}: ${e.message}" }
    }

    private fun deepScan(): Map<String, Any> {
        val lines = mutableListOf("Native open test (Camera permission required)")
        val legacy = mutableListOf<Map<String, Any>>()
        val manager = getSystemService(Context.CAMERA_SERVICE) as CameraManager
        // Only IDs exposed by Android's public APIs. No permission bypass.
        for (id in manager.cameraIdList) {
            val outcome = probeCamera2(manager, id)
            lines.add("Camera2 ID $id: $outcome")
            if (outcome.startsWith("timeout")) return mapOf("report" to lines.joinToString("\n"), "legacy" to legacy)
            Thread.sleep(250)
        }
        val count = Camera.getNumberOfCameras()
        lines.add("Camera1 count: $count")
        for (id in 0 until count) {
            var camera: Camera? = null
            try {
                val info = Camera.CameraInfo()
                Camera.getCameraInfo(id, info)
                camera = Camera.open(id)
                val p = camera.parameters
                val side = if (info.facing == Camera.CameraInfo.CAMERA_FACING_BACK) "back" else "front"
                val fov = p.horizontalViewAngle
                val vfov = p.verticalViewAngle
                val focal = p.focalLength
                lines.add("Camera1 ID $id | $side | OPEN OK | focal mm: $focal | HFOV: $fov | VFOV: $vfov | rotation: ${info.orientation}")
                legacy.add(mapOf("id" to id, "side" to side, "fov" to fov.toDouble(), "focal" to focal.toDouble()))
            } catch (e: Exception) { lines.add("Camera1 ID $id: ${e.javaClass.simpleName}: ${e.message}") }
            finally { try { camera?.release() } catch (_: Exception) {} }
            Thread.sleep(250)
        }
        return mapOf("report" to lines.joinToString("\n"), "legacy" to legacy)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        if(shutterPool==null)prepareShutter()
        val fastPhotos = FastPhotos.get(applicationContext)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sitecam/fast_photos").setMethodCallHandler { call, result ->
            if(call.method=="pickStampLogo"){
                if(logoResult!=null){result.error("BUSY","Logo picker active",null);return@setMethodCallHandler}
                logoResult=result
                try{startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).apply{addCategory(Intent.CATEGORY_OPENABLE);type="image/*"},requestLogo)}catch(e:Exception){logoResult=null;result.error("LOGO",e.message,null)}
            }else fastPhotos.handle(call,result)
        }
        // Restore staged data before starting the photo index or Dart preferences.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger,"sitecam/backup").setMethodCallHandler{call,result->
            when(call.method){
                "startup"->backups.run("startup",null,result){fastPhotos.resume()}
                "stats","clearThumbs"->backups.run(call.method,null,result)
                "export","verify","restore"->{
                    if(backupResult!=null){result.error("BUSY","Backup picker active",null);return@setMethodCallHandler}
                    backupResult=result;backupAction=call.method;backupWorkspaceSha=call.argument<String>("workspaceSha")
                    try{val intent=if(call.method=="export")Intent(Intent.ACTION_CREATE_DOCUMENT).apply{type="application/zip";putExtra(Intent.EXTRA_TITLE,"Sitecam_backup_${java.text.SimpleDateFormat("yyyyMMdd_HHmmss",java.util.Locale.US).format(java.util.Date())}.zip")}else Intent(Intent.ACTION_OPEN_DOCUMENT).apply{type="*/*"};intent.addCategory(Intent.CATEGORY_OPENABLE);startActivityForResult(intent,requestBackup)}catch(e:Exception){backupResult=null;backupAction="";backupWorkspaceSha=null;result.error("BACKUP",e.message,null)}
                }
                else->result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sitecam/workspace").setMethodCallHandler { call, result ->
            if(call.method == "pick") {
                if(drawingResult != null){result.error("BUSY","File picker active",null);return@setMethodCallHandler}
                drawingResult=result
                try{startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).apply{addCategory(Intent.CATEGORY_OPENABLE);type="*/*";putExtra(Intent.EXTRA_MIME_TYPES,arrayOf("application/pdf","image/*","application/dxf","image/vnd.dxf","application/octet-stream","text/plain"))},requestDrawing)}catch(e:Exception){drawingResult=null;result.error("PICK",e.message,null)}
            }else if(call.method=="openDriveFolder"){try{val id=call.argument<String>("id")?:error("Missing ID");val key=call.argument<String>("key")?:"";require(id.matches(Regex("[A-Za-z0-9_-]{10,160}"))&&key.matches(Regex("[A-Za-z0-9_-]{0,160}")));val uri=android.net.Uri.parse("https://drive.google.com/drive/folders/$id").buildUpon().apply{if(key.isNotBlank())appendQueryParameter("resourcekey",key)}.build();startActivity(Intent(Intent.ACTION_VIEW,uri));result.success(null)}catch(e:Exception){result.error("DRIVE_FOLDER",e.message,null)}}else if(call.method=="print"){try{SitecamReports(this,workspace).print(this,call.argument<String>("project")?:"",call.argument<List<Map<String,Any?>>>("items")?:emptyList(),call.argument<Map<String,Any?>>("options")?:emptyMap());result.success(null)}catch(e:Exception){result.error("PRINT",e.message,null)}}else workspace.handle(call,result)
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sitecam/camera_diagnostics")
            .setMethodCallHandler { call, result ->
                if(call.method=="playShutter831"){
                    try{val audio=getSystemService(Context.AUDIO_SERVICE) as android.media.AudioManager;if(shutterLoaded&&audio.ringerMode==android.media.AudioManager.RINGER_MODE_NORMAL)shutterPool?.play(shutterSample,1f,1f,1,0,1f)}catch(_:Exception){}
                    result.success(null);return@setMethodCallHandler
                }
                if (call.method == "setFastShutter" || call.method == "fastShutterStats") {
                    try {
                        // The policy lives in the private Camera2 plugin. Keep native fallback
                        // usable if this optional experimental component is unavailable.
                        val policy = Class.forName("io.flutter.plugins.camera.SitecamCapturePolicy")
                        if (call.method == "setFastShutter") {
                            policy.getMethod("setEnabled", java.lang.Boolean.TYPE).invoke(null, call.argument<Boolean>("enabled") == true)
                        }
                        result.success(policy.getMethod("stats").invoke(null))
                    } catch (e: Exception) { result.error("FAST_SHUTTER", e.message, null) }
                    return@setMethodCallHandler
                }
                if (call.method == "deepScan") {
                    Thread {
                        try {
                            val report = deepScan()
                            runOnUiThread { result.success(report) }
                        } catch (e: Exception) { runOnUiThread { result.error("DEEP_SCAN", e.message, null) } }
                    }.start()
                    return@setMethodCallHandler
                }
                if (call.method == "captureLegacy") {
                    val id = call.argument<Int>("id")
                    if (id == null || id !in 0 until Camera.getNumberOfCameras()) {
                        result.error("ID", "Camera1 ID unavailable", null); return@setMethodCallHandler
                    }
                    if (captureResult != null) { result.error("BUSY", "Capture already running", null); return@setMethodCallHandler }
                    captureResult = result
                    try { startActivityForResult(Intent(this, LegacyCameraActivity::class.java).putExtra("id", id), requestLegacy) }
                    catch (e: Exception) { captureResult = null; result.error("LEGACY", e.message, null) }
                    return@setMethodCallHandler
                }
                if (call.method != "scan") { result.notImplemented(); return@setMethodCallHandler }
                try {
                    val manager = getSystemService(Context.CAMERA_SERVICE) as CameraManager
                    val ids = manager.cameraIdList.toSet()
                    val lines = mutableListOf("Device: ${Build.MANUFACTURER} ${Build.MODEL}; Android ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})")
                    fun describe(id: String): String {
                        val c = manager.getCameraCharacteristics(id)
                        val side = when (c.get(CameraCharacteristics.LENS_FACING)) {
                            CameraCharacteristics.LENS_FACING_BACK -> "back"
                            CameraCharacteristics.LENS_FACING_FRONT -> "front"
                            else -> "external/unknown"
                        }
                        val f = c.get(CameraCharacteristics.LENS_INFO_AVAILABLE_FOCAL_LENGTHS)?.joinToString() ?: "?"
                        val size = c.get(CameraCharacteristics.SENSOR_INFO_PHYSICAL_SIZE)
                        val caps = c.get(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES)
                        val logical = Build.VERSION.SDK_INT >= 28 && caps?.contains(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES_LOGICAL_MULTI_CAMERA) == true
                        val zoom = if (Build.VERSION.SDK_INT >= 30) c.get(CameraCharacteristics.CONTROL_ZOOM_RATIO_RANGE)?.toString() ?: "?" else "API <30"
                        val active=c.get(CameraCharacteristics.SENSOR_INFO_ACTIVE_ARRAY_SIZE)
                        val streams=c.get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP)
                        val jpeg=streams?.getOutputSizes(android.graphics.ImageFormat.JPEG)?.joinToString() ?: "?"
                        return "ID $id | $side | focal mm: $f | sensor mm: $size | logical: $logical | zoom ratio: $zoom | active: $active | JPEG sizes: $jpeg"
                    }
                    for (id in ids) {
                        try {
                            lines.add("Public " + describe(id))
                            if (Build.VERSION.SDK_INT >= 28) {
                                val physical = manager.getCameraCharacteristics(id).physicalCameraIds
                                for (p in physical) {
                                    val access = if (p in ids) "public" else "physical-only"
                                    try { lines.add("  $access under $id: " + describe(p)) }
                                    catch (e: Exception) { lines.add("  $access ID $p under $id: ${e.message}") }
                                }
                            }
                        } catch (e: Exception) { lines.add("ID $id: ${e.message}") }
                    }
                    result.success(lines.joinToString("\n"))
                } catch (e: Exception) { result.error("SCAN", e.message, null) }
            }
    }
}
