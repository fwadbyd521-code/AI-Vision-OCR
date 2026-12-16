#!/bin/bash
set -e

cat << 'EOF' > app/src/main/java/com/aivision/terminal/PriceAxisCalibrator.kt
package com.aivision.terminal

import android.graphics.Bitmap
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.Text
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.TextRecognizer
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import java.util.Locale
import java.util.concurrent.TimeUnit
import kotlin.math.abs

data class PriceTick(
    val y: Float,
    val value: Double,
    val isCurrent: Boolean = false
)

data class AxisCalibration(
    val slope: Double,
    val intercept: Double,
    val minPrice: Double,
    val maxPrice: Double,
    val decimals: Int,
    val currentPrice: Double?,
    val inlierCount: Int
) {
    fun yToPrice(y: Float): Double = slope * y.toDouble() + intercept
    fun formatPrice(price: Double): String = String.format(Locale.US, "%.${decimals}f", price)
}

data class OcrChartMetadata(
    val pair: String?,
    val timeframe: String?,
    val calibration: AxisCalibration?
)

object PriceAxisCalibrator {

    private val PAIR_REGEX = Regex(
        "BRENT\\s+OIL(?:\\s+OTC)?|WTI(?:\\s+OTC)?|CRUDE(?:\\s+OIL)?(?:\\s+OTC)?|GOLD(?:\\s+OTC)?|SILVER(?:\\s+OTC)?|([A-Z]{3}/[A-Z]{3}(?:[\\s_-]?OTC)?)|[A-Z]{6}(?:[\\s_-]?OTC)?|XAUUSD|XAGUSD|BTCUSD|ETHUSD|US30|NAS100|SPX500"
    )
    private val TF_REGEX = Regex("\\b(M1|M5|M15|M30|H1|H4|D1|1M|5M|15M|30M|1H)\\b")
    private val PRICE_REGEX = Regex("\\d{1,6}(?:\\.\\d{1,5})?")
    private val UI_NOISE = setOf(
        "POCKET", "POCKETOPTION", "VISION", "TERMINAL", "ANDROID", "CHROME",
        "BROWSER", "DYNAMIC", "CLASSIC", "SOCIAL", "TRADING", "CABINET", "OPTION"
    )

    fun extractMetadataAndCalibrate(fullBmp: Bitmap): OcrChartMetadata {
        return try {
            val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)

            val topStart = (fullBmp.height * 0.04).toInt()
            val headerH = (fullBmp.height * 0.20).toInt().coerceAtLeast(1)
            val headerBmp = Bitmap.createBitmap(fullBmp, 0, topStart, fullBmp.width, headerH)
            val headerRes = Tasks.await(
                recognizer.process(InputImage.fromBitmap(headerBmp, 0)),
                1300,
                TimeUnit.MILLISECONDS
            )
            headerBmp.recycle()

            val headerText = headerRes?.text.orEmpty()
                .replace("\n", " ")
                .uppercase(Locale.US)
            val pairRaw = PAIR_REGEX.find(headerText)?.value
                ?.replace(Regex("\\s+"), " ")?.trim()
            val pair = pairRaw?.takeIf { it.uppercase(Locale.US) !in UI_NOISE }

            val tfLeft = (fullBmp.width * 0.60).toInt()
            val tfTop = (fullBmp.height * 0.15).toInt()
            val tfWidth = (fullBmp.width * 0.30).toInt().coerceAtLeast(1)
            val tfHeight = (fullBmp.height * 0.65).toInt().coerceAtLeast(1)
            val tfBmp = Bitmap.createBitmap(fullBmp, tfLeft, tfTop, tfWidth, tfHeight)
            val tfRes = Tasks.await(
                recognizer.process(InputImage.fromBitmap(tfBmp, 0)),
                800,
                TimeUnit.MILLISECONDS
            )
            tfBmp.recycle()
            val combinedTf = headerText + " " + tfRes?.text.orEmpty().uppercase(Locale.US)
            val timeframe = TF_REGEX.find(combinedTf)?.value

            val calibration = detectPriceAxis(recognizer, fullBmp)
            OcrChartMetadata(pair = pair, timeframe = timeframe, calibration = calibration)
        } catch (_: Exception) {
            OcrChartMetadata(null, null, null)
        }
    }

    private data class AxisRegion(
        val startFrac: Double,
        val endFrac: Double,
        val topFrac: Double,
        val bottomFrac: Double
    )

    private fun detectPriceAxis(recognizer: TextRecognizer, fullBmp: Bitmap): AxisCalibration? {
        val regions = listOf(
            AxisRegion(0.62, 0.78, 0.10, 0.85),
            AxisRegion(0.72, 0.88, 0.10, 0.85),
            AxisRegion(0.85, 1.00, 0.10, 0.85),
            AxisRegion(0.55, 0.80, 0.15, 0.80)
        )
        var bestCal: AxisCalibration? = null
        var bestScore = 0
        for (region in regions) {
            val cal = tryScanRegion(recognizer, fullBmp, region) ?: continue
            val score = cal.inlierCount * 10
            if (score > bestScore) {
                bestScore = score
                bestCal = cal
            }
        }
        return if (bestScore >= 20) bestCal else null
    }

    private fun tryScanRegion(
        recognizer: TextRecognizer,
        fullBmp: Bitmap,
        region: AxisRegion
    ): AxisCalibration? {
        return try {
            val axisLeft = (fullBmp.width * region.startFrac).toInt()
            val axisRight = (fullBmp.width * region.endFrac).toInt().coerceAtMost(fullBmp.width)
            val axisW = (axisRight - axisLeft).coerceAtLeast(1)
            val axisTop = (fullBmp.height * region.topFrac).toInt()
            val axisBottom = (fullBmp.height * region.bottomFrac).toInt()
            val axisH = (axisBottom - axisTop).coerceAtLeast(1)

            val axisBmp = Bitmap.createBitmap(fullBmp, axisLeft, axisTop, axisW, axisH)
            val res = Tasks.await(
                recognizer.process(InputImage.fromBitmap(axisBmp, 0)),
                1100,
                TimeUnit.MILLISECONDS
            )
            axisBmp.recycle()

            val ticks = extractTicks(res, axisTop)
            if (ticks.size < 2) return null
            fitMonotonicCalibration(ticks)
        } catch (_: Exception) {
            null
        }
    }

    private fun extractTicks(res: Text?, axisTop: Int): List<PriceTick> {
        val ticks = mutableListOf<PriceTick>()
        res?.textBlocks?.forEach { block ->
            block.lines.forEach { line ->
                val box = line.boundingBox ?: return@forEach
                val raw = line.text.trim()
                val clean = raw.replace(",", ".")
                if (clean.contains(":")) return@forEach
                if (raw.contains("%") || raw.contains("YR")) return@forEach
                val match = PRICE_REGEX.find(clean) ?: return@forEach
                val value = match.value.toDoubleOrNull() ?: return@forEach
                if (value <= 0.0001) return@forEach
                val globalY = axisTop + box.exactCenterY()
                ticks.add(PriceTick(y = globalY, value = value))
            }
        }
        return ticks
    }

    fun fitMonotonicCalibration(rawTicks: List<PriceTick>): AxisCalibration? {
        val sorted = rawTicks.sortedBy { it.y }
        if (sorted.size < 2) return null

        var bestCluster = emptyList<PriceTick>()
        for (anchor in sorted) {
            val cluster = sorted.filter {
                it.value >= anchor.value * 0.78 && it.value <= anchor.value * 1.25
            }
            if (cluster.size > bestCluster.size) bestCluster = cluster
        }
        if (bestCluster.size < 2) return null

        val slopes = mutableListOf<Double>()
        for (i in bestCluster.indices) {
            for (j in i + 1 until bestCluster.size) {
                val dy = (bestCluster[j].y - bestCluster[i].y).toDouble()
                val dp = bestCluster[j].value - bestCluster[i].value
                if (dy > 14.0 && dp < -1e-6) slopes.add(dp / dy)
            }
        }
        if (slopes.isEmpty()) return null
        slopes.sort()
        val medianSlope = slopes[slopes.size / 2]

        val inliers = linkedSetOf<PriceTick>()
        for (i in bestCluster.indices) {
            for (j in i + 1 until bestCluster.size) {
                val dy = (bestCluster[j].y - bestCluster[i].y).toDouble()
                val dp = bestCluster[j].value - bestCluster[i].value
                if (dy > 14.0 && dp < -1e-6) {
                    val s = dp / dy
                    if (abs(s - medianSlope) <= abs(medianSlope) * 0.35) {
                        inliers.add(bestCluster[i])
                        inliers.add(bestCluster[j])
                    }
                }
            }
        }
        val clean = inliers.sortedBy { it.y }
        if (clean.size < 2) return null

        val prices = clean.map { it.value }
        val minP = prices.minOrNull() ?: return null
        val maxP = prices.maxOrNull() ?: return null
        if (minP <= 0.0) return null
        val spread = (maxP - minP) / minP
        if (spread < 0.0001 || spread > 0.20) return null

        val n = clean.size.toDouble()
        var sumY = 0.0
        var sumP = 0.0
        var sumYY = 0.0
        var sumYP = 0.0
        for (t in clean) {
            val y = t.y.toDouble()
            sumY += y
            sumP += t.value
            sumYY += y * y
            sumYP += y * t.value
        }
        val denom = n * sumYY - sumY * sumY
        if (abs(denom) < 1e-9) return null

        val slope = (n * sumYP - sumY * sumP) / denom
        if (slope >= 0.0) return null
        val intercept = (sumP - slope * sumY) / n

        val decimals = when {
            maxP < 5.0 -> 5
            maxP < 200.0 -> 3
            else -> 2
        }

        return AxisCalibration(
            slope = slope,
            intercept = intercept,
            minPrice = minP,
            maxPrice = maxP,
            decimals = decimals,
            currentPrice = null,
            inlierCount = clean.size
        )
    }
}
EOF

sed -i 's/versionCode = 3/versionCode = 4/' app/build.gradle.kts
sed -i 's/versionName = "3.0"/versionName = "3.1"/' app/build.gradle.kts
echo "patch_v31a done"
