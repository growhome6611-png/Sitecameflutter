package com.growhome.sitecam_flutter

import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.hardware.Camera
import android.os.Bundle
import android.view.Gravity
import android.view.SurfaceHolder
import android.view.SurfaceView
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import java.io.File
import kotlin.math.abs

@Suppress("DEPRECATION")
class LegacyCameraActivity : Activity(), SurfaceHolder.Callback {
    private var camera: Camera? = null
    private lateinit var surface: SurfaceView
    private lateinit var shutter: Button
    private lateinit var heading: TextView
    private var id = 0
    private var rotation = 0
    private var taking = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        id = intent.getIntExtra("id", 0)
        val root = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setBackgroundColor(Color.WHITE) }
        heading = TextView(this).apply { text = "SITECAM | Camera1 #$id"; textSize = 18f; setTextColor(Color.BLACK); gravity = Gravity.CENTER; setPadding(8,16,8,16) }
        root.addView(heading)
        val frame = FrameLayout(this).apply { setBackgroundColor(Color.BLACK) }
        surface = SurfaceView(this)
        frame.addView(surface, FrameLayout.LayoutParams(-1,-1,Gravity.CENTER))
        root.addView(frame, LinearLayout.LayoutParams(-1,0,1f))
        val bar = LinearLayout(this).apply { gravity = Gravity.CENTER; setPadding(8,8,8,8) }
        val cancel = Button(this).apply { text = "Quay lại"; setOnClickListener { finish() } }
        shutter = Button(this).apply { text = "Chụp ảnh"; isEnabled = false; setOnClickListener { capture() } }
        bar.addView(cancel); bar.addView(shutter); root.addView(bar)
        setContentView(root)
        surface.holder.addCallback(this)
    }

    override fun surfaceCreated(holder: SurfaceHolder) { }
    override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) {
        if (camera != null || width <= 0 || height <= 0) return
        try {
            val info = Camera.CameraInfo(); Camera.getCameraInfo(id, info)
            val c = Camera.open(id); camera = c
            val front = info.facing == Camera.CameraInfo.CAMERA_FACING_FRONT
            val degrees = when (windowManager.defaultDisplay.rotation) { 1 -> 90; 2 -> 180; 3 -> 270; else -> 0 }
            rotation = if (front) (info.orientation - degrees + 360) % 360 else (info.orientation + degrees) % 360
            val display = if (front) (360 - (info.orientation + degrees) % 360) % 360 else (info.orientation - degrees + 360) % 360
            c.setDisplayOrientation(display)
            val p = c.parameters
            val pictures = p.supportedPictureSizes.orEmpty()
            val picture = pictures.filter { abs(it.width.toDouble()/it.height - 4.0/3) < .08 && it.width.toLong()*it.height <= 16000000L }.maxByOrNull { it.width.toLong()*it.height }
                ?: pictures.filter { it.width.toLong()*it.height <= 16000000L }.maxByOrNull { it.width.toLong()*it.height }
            if (picture != null) p.setPictureSize(picture.width,picture.height)
            val target = p.pictureSize.width.toDouble()/p.pictureSize.height
            val preview = p.supportedPreviewSizes.orEmpty().filter { it.width <= 1920 && it.height <= 1920 }.minWithOrNull(compareBy<Camera.Size> { abs(it.width.toDouble()/it.height-target) }.thenByDescending { it.width.toLong()*it.height })
            if (preview != null) p.setPreviewSize(preview.width,preview.height)
            if (p.supportedFocusModes?.contains(Camera.Parameters.FOCUS_MODE_CONTINUOUS_PICTURE) == true) p.focusMode = Camera.Parameters.FOCUS_MODE_CONTINUOUS_PICTURE
            p.setRotation(rotation); c.parameters = p
            val size = c.parameters.previewSize
            val aspect = if (display % 180 == 0) size.width.toDouble()/size.height else size.height.toDouble()/size.width
            val parent = surface.parent as FrameLayout
            val pw = parent.width; val ph = parent.height
            if (pw > 0 && ph > 0) {
                val w = minOf(pw,(ph*aspect).toInt()).coerceAtLeast(1)
                val h = minOf(ph,(pw/aspect).toInt()).coerceAtLeast(1)
                surface.layoutParams = FrameLayout.LayoutParams(w,h,Gravity.CENTER)
            }
            c.setPreviewDisplay(holder); c.startPreview()
            heading.text = "Camera1 #$id | HFOV ${p.horizontalViewAngle}°"
            shutter.isEnabled = true
        } catch (e: Exception) { fail(e) }
    }

    private fun capture() {
        val c = camera ?: return
        if (taking) return
        taking = true; shutter.isEnabled = false
        try {
            c.takePicture(null,null,Camera.PictureCallback { bytes, _ ->
                try {
                    if (bytes == null || bytes.isEmpty()) throw IllegalStateException("No JPEG returned")
                    val file = File.createTempFile("sitecam_native_", ".jpg", cacheDir)
                    file.writeBytes(bytes)
                    setResult(RESULT_OK,Intent().putExtra("path",file.absolutePath)); finish()
                } catch (e: Exception) { fail(e) }
            })
        } catch (e: Exception) { fail(e) }
    }
    private fun fail(e: Exception) { setResult(RESULT_CANCELED,Intent().putExtra("error",e.message ?: "Camera1 error")); finish() }
    private fun release() { val c = camera; camera = null; try { c?.stopPreview() } catch (_: Exception) {}; try { c?.release() } catch (_: Exception) {} }
    override fun surfaceDestroyed(holder: SurfaceHolder) { release() }
    override fun onPause() { release(); super.onPause(); if (!isFinishing) finish() }
}
