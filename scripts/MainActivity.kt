package com.growhome.sitecam_flutter

import android.content.Context
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sitecam/camera_diagnostics")
            .setMethodCallHandler { call, result ->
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
                        return "ID $id | $side | focal mm: $f | sensor mm: $size | logical: $logical | zoom ratio: $zoom"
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
