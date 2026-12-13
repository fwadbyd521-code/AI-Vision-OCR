package com.aivision.terminal

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Bitmap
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
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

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
    private val timeFormat = SimpleDateFormat("HH:mm:ss", Locale.getDefault())

    // 🔊 متغيرات الصوت وقفل الإشارة
    private var tts: TextToSpeech? = null
    private var signalLockUntil = 0L
    private var lastLockedSignal = "WAIT"

    private val projectionCallback = object : MediaProjection.Callback() {
        override fun onStop() {
            mainHandler.post {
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

        // 🔊 تهيئة محرك الصوت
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
            @Suppress("DEPRECATION")
            val data = intent.getParcelableExtra<Intent>(EXTRA_RESULT_DATA)
            if (code != 0 && data != null) {
                setupProjection(code, data)
            }
        }
        return START_NOT_STICKY
    }

    override fun onDestroy() {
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
            val ch = NotificationChannel(
                CHANNEL_ID, "AI Vision Terminal",
                NotificationManager.IMPORTANCE_LOW
            )
            getSystemService(NotificationManager::class.java).createNotificationChannel(ch)
        }
    }

    private fun buildNotification(): Notification {
        val pi = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE
        )
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("⚡ AI Vision Terminal")
            .setContentText("النافذة العائمة نشطة — جاهزة للمسح")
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
            dpToPx(330),
            WindowManager.LayoutParams.WRAP_CONTENT,
            type,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                    WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL,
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

        hudView.findViewById<View>(R.id.btnClose).setOnClickListener { stopSelf() }
        hudView.findViewById<View>(R.id.btnMin).setOnClickListener {
            hudBody.visibility = if (hudBody.visibility == View.VISIBLE) View.GONE else View.VISIBLE
        }
        hudView.findViewById<View>(R.id.btnScanScreen).setOnClickListener { triggerScan(fullScreen = true) }
        hudView.findViewById<View>(R.id.btnScanChart).setOnClickListener { triggerScan(fullScreen = false) }
    }

    @SuppressLint("WrongConstant")
    private fun setupProjection(resultCode: Int, data: Intent) {
        releaseCaptureResources()
        val mgr = getSystemService(MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
        val proj = mgr.getMediaProjection(resultCode, data) ?: return
        proj.registerCallback(projectionCallback, mainHandler)
        mediaProjection = proj

        val metrics = DisplayMetrics()
        @Suppress("DEPRECATION")
        windowManager.defaultDisplay.getRealMetrics(metrics)
        screenW = metrics.widthPixels
        screenH = metrics.heightPixels
        screenDpi = metrics.densityDpi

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
                    toast("تعذر التقاط إطار جديد — حرّك الشارت قليلًا وحاول")
                    return@post
                }

                val targetBmp = if (fullScreen) rawBitmap else cropChartRegion(rawBitmap)
                val result = ChartAnalyzer.analyze(this, rawBitmap, targetBmp)

                if (targetBmp !== rawBitmap) targetBmp.recycle()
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
            val fullBmp = Bitmap.createBitmap(
                screenW + rowPadding / pixelStride,
                screenH,
                Bitmap.Config.ARGB_8888
            )
            fullBmp.copyPixelsFromBuffer(buffer)
            if (rowPadding == 0) {
                fullBmp
            } else {
                val clean = Bitmap.createBitmap(fullBmp, 0, 0, screenW, screenH)
                fullBmp.recycle()
                clean
            }
        } catch (e: Exception) {
            null
        } finally {
            image.close()
        }
    }

    private fun cropChartRegion(bmp: Bitmap): Bitmap {
        val left = (bmp.width * 0.04).toInt()
        val top = (bmp.height * 0.14).toInt()
        val width = (bmp.width * 0.80).toInt().coerceAtMost(bmp.width - left)
        val height = (bmp.height * 0.68).toInt().coerceAtMost(bmp.height - top)
        return Bitmap.createBitmap(bmp, left, top, width, height)
    }

    private fun setPulse(active: Boolean) {
        mainHandler.post {
            viewPulse.setBackgroundResource(
                if (active) R.drawable.bg_pulse_dot else android.R.color.darker_gray
            )
        }
    }

    private fun applyResult(r: ChartAnalyzer.Result) {
        // 🔊 إضافة النطق وقفل الإشارة
        val currentTime = System.currentTimeMillis()
        if ((r.signalText.contains("BUY") || r.signalText.contains("SELL")) && currentTime > signalLockUntil) {
            if (r.signalText != lastLockedSignal) {
                lastLockedSignal = r.signalText
                signalLockUntil = currentTime + 15000 // قفل لمدة 15 ثانية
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
        tvRegime.text = r.regimeText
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

    private fun toast(msg: String) =
        mainHandler.post { Toast.makeText(this, msg, Toast.LENGTH_SHORT).show() }
}

/* ════════════════════════════════════════════════════════════════
   محلل الشارت المطوّر (تقسيم الأعمدة + زخم الشموع الأخيرة + OCR)
   ════════════════════════════════════════════════════════════════ */
object ChartAnalyzer {

    data class Result(
        val signalText: String,
        val signalBackground: Int,
        val score: Int,
        val bullishCandles: Int,
        val bearishCandles: Int,
        val supportText: String,
        val resistanceText: String,
        val regimeText: String,
        val trendText: String,
        val pair: String,
        val timeframe: String,
        val breakdown: String,
        val conflict: String?
    )

    private fun isGreen(r: Int, g: Int, b: Int): Boolean =
        g > r + 28 && g > b + 20 && g > 95

    private fun isRed(r: Int, g: Int, b: Int): Boolean =
        r > g + 28 && r > b + 20 && r > 110

    fun analyze(ctx: Context, fullBmp: Bitmap, chartBmp: Bitmap): Result {
        val w = chartBmp.width
        val h = chartBmp.height
        val pixels = IntArray(w * h)
        chartBmp.getPixels(pixels, 0, w, 0, 0, w, h)

        var bullCols = 0
        var bearCols = 0
        var recentBullCols = 0
        var recentBearCols = 0
        val recentThresholdX = (w * 0.72).toInt()

        var minCandleY = h
        var maxCandleY = 0
        var lastCandleMidY = h / 2

        val stepX = 3
        val stepY = 2
        for (x in 0 until w step stepX) {
            var colGreen = 0
            var colRed = 0
            var colMinY = h
            var colMaxY = 0

            for (y in 0 until h step stepY) {
                val c = pixels[y * w + x]
                val r = (c shr 16) and 0xFF
                val g = (c shr 8) and 0xFF
                val b = c and 0xFF
                when {
                    isGreen(r, g, b) -> {
                        colGreen++
                        if (y < colMinY) colMinY = y
                        if (y > colMaxY) colMaxY = y
                    }
                    isRed(r, g, b) -> {
                        colRed++
                        if (y < colMinY) colMinY = y
                        if (y > colMaxY) colMaxY = y
                    }
                }
            }

            if (colGreen + colRed >= 4) {
                minCandleY = min(minCandleY, colMinY)
                maxCandleY = max(maxCandleY, colMaxY)
                lastCandleMidY = (colMinY + colMaxY) / 2

                if (colGreen > colRed * 1.2) {
                    bullCols++
                    if (x >= recentThresholdX) recentBullCols++
                } else if (colRed > colGreen * 1.2) {
                    bearCols++
                    if (x >= recentThresholdX) recentBearCols++
                }
            }
        }

        val totalCols = (bullCols + bearCols).coerceAtLeast(1)
        val recentTotal = (recentBullCols + recentBearCols).coerceAtLeast(1)

        val overallBullRatio = bullCols.toFloat() / totalCols
        val recentBullRatio = recentBullCols.toFloat() / recentTotal

        val ocrInfo = extractOcrMetadata(fullBmp)
        val (supportStr, resistanceStr) = calculateLevels(
            minCandleY, maxCandleY, h, ocrInfo.priceTop, ocrInfo.priceBottom
        )

        val spanY = (maxCandleY - minCandleY).coerceAtLeast(1)
        val pricePosition = (1f - ((lastCandleMidY - minCandleY).toFloat() / spanY)).coerceIn(0f, 1f)

        val overallPoints = ((overallBullRatio - 0.5f) * 2f * 22f).toInt()
        val recentPoints = ((recentBullRatio - 0.5f) * 2f * 20f).toInt()
        val zonePoints = when {
            pricePosition < 0.22f && recentBullRatio > 0.55f -> 8
            pricePosition > 0.78f && recentBullRatio < 0.45f -> -8
            else -> 0
        }

        val score = (50 + overallPoints + recentPoints + zonePoints).coerceIn(0, 100)

        val regime = when {
            recentBullRatio > 0.65f && overallBullRatio > 0.55f -> "صعود قوي 📈"
            recentBullRatio > 0.55f -> "زخم صاعد ↗"
            recentBullRatio < 0.35f && overallBullRatio < 0.45f -> "هبوط قوي 📉"
            recentBullRatio < 0.45f -> "زخم هابط ↘"
            else -> "تذبذب عرضي ➡"
        }

        val trend = when {
            overallBullRatio > 0.55f -> "صاعد 🔼"
            overallBullRatio < 0.45f -> "هابط 🔽"
            else -> "عرضي ⏸"
        }

        val (signalText, bg) = when {
            score >= 74 -> "🚀 STRONG BUY" to R.drawable.bg_pill_buy
            score >= 60 -> "✅ BUY" to R.drawable.bg_pill_buy
            score <= 26 -> "🔻 STRONG SELL" to R.drawable.bg_pill_sell
            score <= 40 -> "❌ SELL" to R.drawable.bg_pill_sell
            else -> "⏳ WAIT" to R.drawable.bg_pill_wait
        }

        val conflict = when {
            overallBullRatio > 0.58f && recentBullRatio < 0.40f -> "تعارض: الاتجاه العام صاعد لكن الشموع الأخيرة هابطة"
            overallBullRatio < 0.42f && recentBullRatio > 0.60f -> "تعارض: الاتجاه العام هابط مع ارتداد صاعد حالي"
            pricePosition > 0.85f && score >= 60 -> "تنبيه: السعر قريب جدًا من المقاومة"
            pricePosition < 0.15f && score <= 40 -> "تنبيه: السعر قريب جدًا من الدعم"
            else -> null
        }

        val breakdown = "MOM: ${(recentBullRatio * 100).toInt()}% | POS: ${(pricePosition * 100).toInt()}% | ALL: ${(overallBullRatio * 100).toInt()}%"

        return Result(
            signalText = signalText,
            signalBackground = bg,
            score = score,
            bullishCandles = bullCols,
            bearishCandles = bearCols,
            supportText = supportStr ?: "---",
            resistanceText = resistanceStr ?: "---",
            regimeText = regime,
            trendText = trend,
            pair = ocrInfo.pair ?: "CHART",
            timeframe = ocrInfo.timeframe ?: "M1",
            breakdown = breakdown,
            conflict = conflict
        )
    }

    private data class OcrMetadata(
        val priceTop: Double?,
        val priceBottom: Double?,
        val pair: String?,
        val timeframe: String?
    )

    private fun extractOcrMetadata(bmp: Bitmap): OcrMetadata {
        return try {
            val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)

            val labelW = (bmp.width * 0.18).toInt().coerceAtLeast(1)
            val priceBmp = Bitmap.createBitmap(bmp, bmp.width - labelW, 0, labelW, bmp.height)
            // تقليل وقت الانتظار لتجنب البطء
            val priceText = Tasks.await(
                recognizer.process(InputImage.fromBitmap(priceBmp, 0)),
                1000, TimeUnit.MILLISECONDS
            )?.text.orEmpty()
            priceBmp.recycle()

            val prices = Regex("""\d{1,6}(?:\.\d{1,5})?""")
                .findAll(priceText)
                .mapNotNull { it.value.toDoubleOrNull() }
                .filter { it > 0.0001 }
                .sorted()
                .toList()

            val topPrice = prices.lastOrNull()
            val bottomPrice = prices.firstOrNull()

            val headerH = (bmp.height * 0.16).toInt().coerceAtLeast(1)
            val headerBmp = Bitmap.createBitmap(bmp, 0, 0, bmp.width, headerH)
            val headerText = Tasks.await(
                recognizer.process(InputImage.fromBitmap(headerBmp, 0)),
                1000, TimeUnit.MILLISECONDS
            )?.text.orEmpty().uppercase(Locale.US)
            headerBmp.recycle()

            val pairMatch = Regex("""([A-Z]{3}/[A-Z]{3}|[A-Z]{6}(?:_OTC|-OTC)?|XAUUSD|BTCUSD|US30|NAS100)""").find(headerText)?.value
            val tfMatch = Regex("""(M1|M5|M15|M30|H1|H4|D1|1M|5M|15M)""").find(headerText)?.value

            OcrMetadata(topPrice, bottomPrice, pairMatch, tfMatch)
        } catch (e: Exception) {
            OcrMetadata(null, null, null, null)
        }
    }

    private fun calculateLevels(
        minCandleY: Int, maxCandleY: Int, h: Int,
        priceTop: Double?, priceBottom: Double?
    ): Pair<String?, String?> {
        if (priceTop == null || priceBottom == null || priceTop <= priceBottom || maxCandleY <= minCandleY) {
            // 👇 حل مشكلة فشل الـ OCR (بدلاً من --- سيعرض كلمات مفهومة)
            return "دعم مرئي 📉" to "مقاومة مرئية 📈"
        }
        val topRatio = 1.0 - (minCandleY.toDouble() / h.toDouble())
        val botRatio = 1.0 - (maxCandleY.toDouble() / h.toDouble())

        val resistance = priceBottom + topRatio * (priceTop - priceBottom)
        val support = priceBottom + botRatio * (priceTop - priceBottom)

        val decimals = if (priceTop < 10.0) 5 else 2
        val fmt = "%.${decimals}f"
        return fmt.format(support) to fmt.format(resistance)
    }
}
