#!/bin/bash
set -e

cat << 'EOF' > app/src/main/java/com/aivision/terminal/MainActivity.kt
package com.aivision.terminal

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.media.projection.MediaProjectionManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.widget.Button
import android.widget.TextView
import android.widget.Toast
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AppCompatActivity
import androidx.core.content.ContextCompat

class MainActivity : AppCompatActivity() {

    private lateinit var tvStatus: TextView

    private val screenCaptureLauncher =
        registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
            if (result.resultCode == Activity.RESULT_OK && result.data != null) {
                val serviceIntent = Intent(this, OverlayService::class.java).apply {
                    putExtra(OverlayService.EXTRA_RESULT_CODE, result.resultCode)
                    putExtra(OverlayService.EXTRA_RESULT_DATA, result.data)
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    startForegroundService(serviceIntent)
                } else {
                    startService(serviceIntent)
                }
                tvStatus.text = "الحالة: النافذة العائمة تعمل بدقة كاملة ✅"
            } else {
                Toast.makeText(this, "تم رفض إذن التقاط الشاشة", Toast.LENGTH_SHORT).show()
            }
        }

    private val notifPermLauncher =
        registerForActivityResult(ActivityResultContracts.RequestPermission()) { isGranted ->
            if (!isGranted) {
                Toast.makeText(this, "تم رفض إذن الإشعارات", Toast.LENGTH_SHORT).show()
            }
        }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)
        tvStatus = findViewById(R.id.tvStatus)
        requestNotificationPermissionIfNeeded()

        findViewById<Button>(R.id.btnOverlayPerm).setOnClickListener {
            if (!Settings.canDrawOverlays(this)) {
                val intent = Intent(
                    Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                    Uri.parse("package:$packageName")
                )
                startActivity(intent)
            } else {
                Toast.makeText(this, "إذن الظهور فوق التطبيقات مفعّل بالفعل ✅", Toast.LENGTH_SHORT).show()
            }
        }

        findViewById<Button>(R.id.btnStartHud).setOnClickListener {
            if (!Settings.canDrawOverlays(this)) {
                Toast.makeText(this, "فعّل إذن الظهور فوق التطبيقات أولًا", Toast.LENGTH_SHORT).show()
                return@setOnClickListener
            }
            val mgr = getSystemService(MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
            screenCaptureLauncher.launch(mgr.createScreenCaptureIntent())
        }

        findViewById<Button>(R.id.btnStopHud).setOnClickListener {
            stopService(Intent(this, OverlayService::class.java))
            tvStatus.text = "الحالة: متوقف"
        }
    }

    private fun requestNotificationPermissionIfNeeded() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            if (ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS)
                != PackageManager.PERMISSION_GRANTED
            ) {
                notifPermLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
            }
        }
    }
}
EOF

cat << 'EOF' > app/src/main/java/com/aivision/terminal/OverlayService.kt
package com.aivision.terminal

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.content.res.ColorStateList
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.PixelFormat
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.ImageReader
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.util.DisplayMetrics
import android.view.Gravity
import android.view.LayoutInflater
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import android.widget.Toast
import androidx.core.app.NotificationCompat
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.atomic.AtomicBoolean

class OverlayService : Service() {

    companion object {
        const val CHANNEL_ID = "ai_vision_channel"
        const val NOTIF_ID = 1001
        const val EXTRA_RESULT_CODE = "result_code"
        const val EXTRA_RESULT_DATA = "result_data"
    }

    private lateinit var windowManager: WindowManager
    private lateinit var hudView: View
    private lateinit var params: WindowManager.LayoutParams
    private lateinit var hudBody: LinearLayout
    private lateinit var tvSignalPill: TextView
    private lateinit var tvScore: TextView
    private lateinit var progressScore: ProgressBar
    private lateinit var tvSupport: TextView
    private lateinit var tvResistance: TextView
    private lateinit var tvCandlePixels: TextView
    private lateinit var tvRegime: TextView
    private lateinit var tvBreakdown: TextView
    private lateinit var tvConflictWarning: TextView
    private lateinit var tvTrend: TextView
    private lateinit var tvTimeframe: TextView
    private lateinit var tvUpdated: TextView
    private lateinit var viewPulse: View
    private lateinit var tvPair: TextView
    private lateinit var btnAutoScan: TextView
    private lateinit var btnTtsToggle: TextView

    private var mediaProjection: MediaProjection? = null
    private var virtualDisplay: VirtualDisplay? = null
    private var imageReader: ImageReader? = null
    private var screenW = 0
    private var screenH = 0
    private var screenDpi = 0

    private val mainHandler = Handler(Looper.getMainLooper())
    private lateinit var workerThread: HandlerThread
    private lateinit var workerHandler: Handler
    private val isScanning = AtomicBoolean(false)
    private val timeFormat = SimpleDateFormat("HH:mm:ss", Locale.US)

    private var tts: TextToSpeech? = null
    private var ttsEnabled = true
    private var autoScanEnabled = false
    private var signalLockUntil = 0L
    private var lastLockedSignal = "WAIT"

    private val autoScanRunnable = object : Runnable {
        override fun run() {
            if (autoScanEnabled) {
                triggerScan(fullScreen = false)
                mainHandler.postDelayed(this, 4000L)
            }
        }
    }

    private val projectionCallback = object : MediaProjection.Callback() {
        override fun onStop() {
            mainHandler.post {
                autoScanEnabled = false
                mainHandler.removeCallbacks(autoScanRunnable)
                releaseCaptureResources()
                toast("توقفت جلسة التقاط الشاشة")
            }
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        workerThread = HandlerThread("ChartVisionWorker").apply { start() }
        workerHandler = Handler(workerThread.looper)
        createNotificationChannel()
        val notif = buildNotification()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(NOTIF_ID, notif, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION)
        } else {
            startForeground(NOTIF_ID, notif)
        }
        tts = TextToSpeech(this) { status ->
            if (status == TextToSpeech.SUCCESS) {
                tts?.setLanguage(Locale("ar"))
            }
        }
        initWindow()
        initViews()
        attachDrag()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent != null) {
            val code = intent.getIntExtra(EXTRA_RESULT_CODE, 0)
            val data = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                intent.getParcelableExtra(EXTRA_RESULT_DATA, Intent::class.java)
            } else {
                @Suppress("DEPRECATION")
                intent.getParcelableExtra(EXTRA_RESULT_DATA)
            }
            if (code != 0 && data != null) {
                setupProjection(code, data)
            }
        }
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        autoScanEnabled = false
        mainHandler.removeCallbacks(autoScanRunnable)
        releaseCaptureResources()
        workerThread.quitSafely()
        if (::hudView.isInitialized) {
            runCatching { windowManager.removeView(hudView) }
        }
        tts?.stop()
        tts?.shutdown()
        super.onDestroy()
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val ch = NotificationChannel(CHANNEL_ID, "AI Vision Terminal", NotificationManager.IMPORTANCE_LOW)
            getSystemService(NotificationManager::class.java).createNotificationChannel(ch)
        }
    }

    private fun buildNotification(): Notification {
        val pi = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("AI Vision Terminal")
            .setContentText("النافذة العائمة نشطة")
            .setSmallIcon(android.R.drawable.ic_menu_view)
            .setContentIntent(pi)
            .setOngoing(true)
            .build()
    }

    private fun initWindow() {
        windowManager = getSystemService(WINDOW_SERVICE) as WindowManager
        val inflater = getSystemService(LAYOUT_INFLATER_SERVICE) as LayoutInflater
        hudView = inflater.inflate(R.layout.overlay_hud, null)
        val type = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        else WindowManager.LayoutParams.TYPE_PHONE
        params = WindowManager.LayoutParams(
            dpToPx(336),
            WindowManager.LayoutParams.WRAP_CONTENT,
            type,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = 24
            y = 140
        }
        windowManager.addView(hudView, params)
    }

    private fun dpToPx(dp: Int): Int = (dp * resources.displayMetrics.density).toInt()

    @SuppressLint("ClickableViewAccessibility")
    private fun attachDrag() {
        var startX = 0
        var startY = 0
        var touchX = 0f
        var touchY = 0f
        hudView.setOnTouchListener { _, e ->
            when (e.action) {
                MotionEvent.ACTION_DOWN -> {
                    startX = params.x
                    startY = params.y
                    touchX = e.rawX
                    touchY = e.rawY
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    params.x = startX + (e.rawX - touchX).toInt()
                    params.y = startY + (e.rawY - touchY).toInt()
                    windowManager.updateViewLayout(hudView, params)
                    true
                }
                else -> false
            }
        }
    }

    private fun initViews() {
        hudBody = hudView.findViewById(R.id.hudBody)
        tvSignalPill = hudView.findViewById(R.id.tvSignalPill)
        tvScore = hudView.findViewById(R.id.tvScore)
        progressScore = hudView.findViewById(R.id.progressScore)
        tvSupport = hudView.findViewById(R.id.tvSupport)
        tvResistance = hudView.findViewById(R.id.tvResistance)
        tvCandlePixels = hudView.findViewById(R.id.tvCandlePixels)
        tvRegime = hudView.findViewById(R.id.tvRegime)
        tvBreakdown = hudView.findViewById(R.id.tvBreakdown)
        tvConflictWarning = hudView.findViewById(R.id.tvConflictWarning)
        tvTrend = hudView.findViewById(R.id.tvTrend)
        tvTimeframe = hudView.findViewById(R.id.tvTimeframe)
        tvUpdated = hudView.findViewById(R.id.tvUpdated)
        viewPulse = hudView.findViewById(R.id.viewPulse)
        tvPair = hudView.findViewById(R.id.tvPair)
        btnAutoScan = hudView.findViewById(R.id.btnAutoScan)
        btnTtsToggle = hudView.findViewById(R.id.btnTtsToggle)

        hudView.findViewById<View>(R.id.btnClose).setOnClickListener { stopSelf() }
        hudView.findViewById<View>(R.id.btnMin).setOnClickListener {
            hudBody.visibility = if (hudBody.visibility == View.VISIBLE) View.GONE else View.VISIBLE
        }
        hudView.findViewById<View>(R.id.btnScanScreen).setOnClickListener { triggerScan(fullScreen = true) }
        hudView.findViewById<View>(R.id.btnScanChart).setOnClickListener { triggerScan(fullScreen = false) }
        btnAutoScan.setOnClickListener {
            autoScanEnabled = !autoScanEnabled
            mainHandler.removeCallbacks(autoScanRunnable)
            if (autoScanEnabled) {
                btnAutoScan.text = "تلقائي: ON"
                mainHandler.post(autoScanRunnable)
            } else {
                btnAutoScan.text = "تلقائي: OFF"
            }
        }
        btnTtsToggle.setOnClickListener {
            ttsEnabled = !ttsEnabled
            btnTtsToggle.text = if (ttsEnabled) "صوت: ON" else "صوت: OFF"
        }
    }

    @SuppressLint("WrongConstant")
    private fun setupProjection(resultCode: Int, data: Intent) {
        releaseCaptureResources()
        val mgr = getSystemService(MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
        val proj = mgr.getMediaProjection(resultCode, data) ?: return
        proj.registerCallback(projectionCallback, mainHandler)
        mediaProjection = proj
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val windowMetrics = windowManager.currentWindowMetrics
            val bounds = windowMetrics.bounds
            screenW = bounds.width()
            screenH = bounds.height()
            screenDpi = resources.configuration.densityDpi
        } else {
            val metrics = DisplayMetrics()
            @Suppress("DEPRECATION")
            windowManager.defaultDisplay.getRealMetrics(metrics)
            screenW = metrics.widthPixels
            screenH = metrics.heightPixels
            screenDpi = metrics.densityDpi
        }
        imageReader = ImageReader.newInstance(screenW, screenH, PixelFormat.RGBA_8888, 2)
        virtualDisplay = proj.createVirtualDisplay(
            "ai_vision_display",
            screenW, screenH, screenDpi,
            DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR,
            imageReader!!.surface, null, workerHandler
        )
    }

    private fun releaseCaptureResources() {
        runCatching { virtualDisplay?.release() }
        virtualDisplay = null
        runCatching { imageReader?.close() }
        imageReader = null
        runCatching {
            mediaProjection?.unregisterCallback(projectionCallback)
            mediaProjection?.stop()
        }
        mediaProjection = null
    }

    private fun triggerScan(fullScreen: Boolean) {
        if (mediaProjection == null || imageReader == null) {
            toast("أعد تشغيل الخدمة من التطبيق لتفعيل التقاط الشاشة")
            return
        }
        if (!isScanning.compareAndSet(false, true)) return
        setPulse(true)
        hudView.visibility = View.INVISIBLE
        mainHandler.postDelayed({
            workerHandler.post {
                val rawBitmap = acquireScreenBitmap()
                mainHandler.post { hudView.visibility = View.VISIBLE }
                if (rawBitmap == null) {
                    isScanning.set(false)
                    setPulse(false)
                    toast("تعذر التقاط إطار جديد")
                    return@post
                }
                val cropLeft = if (fullScreen) 0 else (rawBitmap.width * 0.02).toInt()
                val cropTop = if (fullScreen) (rawBitmap.height * 0.10).toInt() else (rawBitmap.height * 0.22).toInt()
                val cropW = if (fullScreen) (rawBitmap.width * 0.82).toInt() else (rawBitmap.width * 0.78).toInt()
                val cropH = if (fullScreen) (rawBitmap.height * 0.76).toInt() else (rawBitmap.height * 0.56).toInt()
                val safeW = cropW.coerceAtMost(rawBitmap.width - cropLeft).coerceAtLeast(1)
                val safeH = cropH.coerceAtMost(rawBitmap.height - cropTop).coerceAtLeast(1)
                val targetBmp = Bitmap.createBitmap(rawBitmap, cropLeft, cropTop, safeW, safeH)
                val result = ChartAnalyzer.analyze(this, rawBitmap, targetBmp, cropLeft, cropTop)
                targetBmp.recycle()
                rawBitmap.recycle()
                mainHandler.post {
                    applyResult(result)
                    setPulse(false)
                    isScanning.set(false)
                }
            }
        }, 120)
    }

    private fun acquireScreenBitmap(): Bitmap? {
        val reader = imageReader ?: return null
        val image = reader.acquireLatestImage() ?: return null
        return try {
            val plane = image.planes[0]
            val buffer = plane.buffer
            val pixelStride = plane.pixelStride
            val rowStride = plane.rowStride
            val rowPadding = rowStride - pixelStride * screenW
            val fullBmp = Bitmap.createBitmap(screenW + rowPadding / pixelStride, screenH, Bitmap.Config.ARGB_8888)
            fullBmp.copyPixelsFromBuffer(buffer)
            if (rowPadding == 0) fullBmp else {
                val clean = Bitmap.createBitmap(fullBmp, 0, 0, screenW, screenH)
                fullBmp.recycle()
                clean
            }
        } catch (_: Exception) {
            null
        } finally {
            image.close()
        }
    }

    private fun setPulse(active: Boolean) {
        mainHandler.post {
            val color = if (active) Color.parseColor("#22C55E") else Color.GRAY
            viewPulse.backgroundTintList = ColorStateList.valueOf(color)
        }
    }

    private fun applyResult(r: ChartAnalyzer.Result) {
        val now = System.currentTimeMillis()
        if (ttsEnabled && (r.signalText.contains("BUY") || r.signalText.contains("SELL")) && now > signalLockUntil) {
            if (r.signalText != lastLockedSignal) {
                lastLockedSignal = r.signalText
                signalLockUntil = now + 15000
                val textToSpeak = if (r.signalText.contains("BUY")) "شراء مؤكد" else "بيع مؤكد"
                tts?.speak(textToSpeak, TextToSpeech.QUEUE_FLUSH, null, "SignalTTS")
            }
        } else if (r.signalText.contains("WAIT")) {
            lastLockedSignal = "WAIT"
        }
        tvSignalPill.text = r.signalText
        tvSignalPill.setBackgroundResource(r.signalBackground)
        tvScore.text = r.score.toString()
        progressScore.progress = r.score
        tvCandlePixels.text = "🟢 ${r.bullishCandles} | 🔴 ${r.bearishCandles}"
        tvSupport.text = r.supportText
        tvResistance.text = r.resistanceText
        tvRegime.text = "${r.regimeText} · ${r.patternText}"
        tvTrend.text = "الاتجاه: ${r.trendText}"
        tvTimeframe.text = r.timeframe
        tvPair.text = r.pair
        tvBreakdown.text = r.breakdown
        tvUpdated.text = "آخر مسح: ${timeFormat.format(Date())}"
        if (r.conflict != null) {
            tvConflictWarning.visibility = View.VISIBLE
            tvConflictWarning.text = "⚠ ${r.conflict}"
        } else {
            tvConflictWarning.visibility = View.GONE
        }
    }

    private fun toast(msg: String) = mainHandler.post { Toast.makeText(this, msg, Toast.LENGTH_SHORT).show() }
}
EOF

sed -i 's/versionCode = [0-9]*/versionCode = 5/' app/build.gradle.kts
sed -i 's/versionName = "[^"]*"/versionName = "3.2"/' app/build.gradle.kts

echo "patch_v32_api done"
