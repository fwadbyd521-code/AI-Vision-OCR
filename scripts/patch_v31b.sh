#!/bin/bash
set -e

cat << 'EOF' > app/src/main/java/com/aivision/terminal/ChartAnalyzer.kt
package com.aivision.terminal

import android.content.Context
import android.graphics.Bitmap
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.roundToInt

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
        val patternText: String,
        val pair: String,
        val timeframe: String,
        val breakdown: String,
        val conflict: String?
    )

    fun analyze(
        ctx: Context,
        fullBmp: Bitmap,
        chartBmp: Bitmap,
        cropLeft: Int,
        cropTop: Int
    ): Result {
        val ocr = PriceAxisCalibrator.extractMetadataAndCalibrate(fullBmp)
        val candles = CandleSegmenter.extractCandles(chartBmp, cropTop, cropLeft)

        if (candles.size < 3) {
            return Result(
                signalText = "⏳ WAIT",
                signalBackground = R.drawable.bg_pill_wait,
                score = 50,
                bullishCandles = candles.count { it.isBullish },
                bearishCandles = candles.count { !it.isBullish },
                supportText = "---",
                resistanceText = "---",
                regimeText = "بيانات غير كافية",
                trendText = "—",
                patternText = "—",
                pair = ocr.pair ?: "CHART",
                timeframe = ocr.timeframe ?: "M1",
                breakdown = "MOM: -- | POS: -- | SLOPE: --",
                conflict = "لم يتم رصد عدد كافٍ من الشموع"
            )
        }

        val bullCount = candles.count { it.isBullish }
        val bearCount = candles.size - bullCount
        val overallBullRatio = bullCount.toFloat() / candles.size.toFloat()

        val recent = candles.takeLast(6)
        var bullWeight = 0.0
        var totalWeight = 0.0
        val chartH = chartBmp.height.coerceAtLeast(1)
        recent.forEachIndexed { idx, c ->
            val recency = 1.0 + idx * 0.42
            val sizeW = (c.bodyHeight.toDouble() / (chartH * 0.06)).coerceIn(0.6, 2.2)
            val w = recency * sizeW
            totalWeight += w
            if (c.isBullish) bullWeight += w
        }
        val recentBullRatio = if (totalWeight > 0.0) (bullWeight / totalWeight).toFloat() else 0.5f

        val n = candles.size.toDouble()
        var sumX = 0.0
        var sumY = 0.0
        var sumXX = 0.0
        var sumXY = 0.0
        candles.forEachIndexed { i, c ->
            val x = i.toDouble()
            val y = c.closeY.toDouble()
            sumX += x
            sumY += y
            sumXX += x * x
            sumXY += x * y
        }
        val denom = max(1e-6, n * sumXX - sumX * sumX)
        val pixelSlope = (n * sumXY - sumX * sumY) / denom
        val clampedSlope = (-pixelSlope / max(1.0, chartH * 0.035)).coerceIn(-1.0, 1.0)

        val globalTopY = candles.minOf { it.topY }
        val globalBotY = candles.maxOf { it.bottomY }
        val spanY = max(1, globalBotY - globalTopY)
        val last = candles.last()
        val prev = candles[candles.size - 2]

        val swingHighs = mutableListOf<Int>()
        val swingLows = mutableListOf<Int>()
        for (i in 1 until candles.size - 1) {
            if (candles[i].topY <= candles[i - 1].topY && candles[i].topY <= candles[i + 1].topY) {
                swingHighs.add(candles[i].topY)
            }
            if (candles[i].bottomY >= candles[i - 1].bottomY && candles[i].bottomY >= candles[i + 1].bottomY) {
                swingLows.add(candles[i].bottomY)
            }
        }
        val tol = spanY * 0.08

        val resY = clusterLevels(swingHighs, tol)
            .firstOrNull { it < last.closeY - spanY * 0.01 }
            ?: globalTopY.toDouble()
        val supY = clusterLevels(swingLows, tol)
            .firstOrNull { it > last.closeY + spanY * 0.01 }
            ?: globalBotY.toDouble()

        val pricePos = (1f - (last.closeY - globalTopY).toFloat() / spanY.toFloat()).coerceIn(0f, 1f)

        var patternPts = 0
        var patternLabel = "حركة طبيعية"
        var patternStrength = 0
        val last3 = candles.takeLast(3)
        when {
            last.isBullish && !prev.isBullish && last.bodyHeight > prev.bodyHeight * 1.15 -> {
                patternPts = 12; patternLabel = "ابتلاع شرائي"; patternStrength = 2
            }
            !last.isBullish && prev.isBullish && last.bodyHeight > prev.bodyHeight * 1.15 -> {
                patternPts = -12; patternLabel = "ابتلاع بيعي"; patternStrength = 2
            }
            last.lowerWickRatio >= 0.48f && pricePos < 0.35f -> {
                patternPts = 10; patternLabel = "رفض صاعد (Pin Bar)"; patternStrength = 2
            }
            last.upperWickRatio >= 0.48f && pricePos > 0.65f -> {
                patternPts = -10; patternLabel = "رفض هابط (Shooting Star)"; patternStrength = 2
            }
            last3.size == 3 && last3.all { it.isBullish } -> {
                patternPts = 8; patternLabel = "3 شموع صاعدة"; patternStrength = 2
            }
            last3.size == 3 && last3.all { !it.isBullish } -> {
                patternPts = -8; patternLabel = "3 شموع هابطة"; patternStrength = 2
            }
        }

        val slopePts = (clampedSlope * 22.0).roundToInt()
        val momPts = ((recentBullRatio - 0.5f) * 2f * 22f).roundToInt()
        val overallPts = ((overallBullRatio - 0.5f) * 2f * 8f).roundToInt()
        val zonePts = when {
            pricePos <= 0.20f && recentBullRatio >= 0.52f -> 6
            pricePos >= 0.80f && recentBullRatio <= 0.48f -> -6
            pricePos >= 0.90f && recentBullRatio > 0.60f -> -8
            pricePos <= 0.10f && recentBullRatio < 0.40f -> 8
            else -> 0
        }
        val score = (50 + slopePts + momPts + overallPts + patternPts + zonePts).coerceIn(0, 100)

        val trendUp = clampedSlope > 0.20f
        val trendDown = clampedSlope < -0.20f
        val isSideways = !trendUp && !trendDown
        val atSupport = pricePos <= 0.15f
        val atResistance = pricePos >= 0.85f

        val buyAllowed = when {
            trendUp && atResistance -> false
            trendUp -> true
            isSideways && patternStrength >= 2 && patternPts > 0 && pricePos < 0.40f -> true
            atSupport && patternStrength >= 2 && patternPts > 0 -> true
            trendDown && atSupport && patternStrength >= 2 && patternPts > 0 -> true
            else -> false
        }

        val sellAllowed = when {
            trendDown && atSupport -> false
            trendDown -> true
            isSideways && patternStrength >= 2 && patternPts < 0 && pricePos > 0.60f -> true
            atResistance && patternStrength >= 2 && patternPts < 0 -> true
            trendUp && atResistance && patternStrength >= 2 && patternPts < 0 -> true
            else -> false
        }

        val blockReason: String? = when {
            trendDown && atSupport -> "تحذير: هابط قوي + قرب الدعم — لا تبع في القاع"
            trendUp && atResistance -> "تحذير: صاعد قوي + قرب المقاومة — لا تشترِ في القمة"
            isSideways && abs(score - 50) < 15 -> "سوق عرضي — انتظر خروج واضح"
            else -> null
        }

        val (signalText, bg) = when {
            score >= 75 && buyAllowed -> "🚀 STRONG BUY" to R.drawable.bg_pill_buy
            score >= 62 && buyAllowed -> "✅ BUY" to R.drawable.bg_pill_buy
            score <= 25 && sellAllowed -> "🔻 STRONG SELL" to R.drawable.bg_pill_sell
            score <= 38 && sellAllowed -> "❌ SELL" to R.drawable.bg_pill_sell
            else -> "⏳ WAIT" to R.drawable.bg_pill_wait
        }

        val trend = when {
            clampedSlope > 0.20 -> "صاعد 🔼"
            clampedSlope < -0.20 -> "هابط 🔽"
            else -> "عرضي ⏸"
        }
        val regime = when {
            recentBullRatio > 0.64f && clampedSlope > 0.15 -> "صعود زخم قوي 📈"
            recentBullRatio > 0.55f -> "زخم صاعد ↗"
            recentBullRatio < 0.36f && clampedSlope < -0.15 -> "هبوط زخم قوي 📉"
            recentBullRatio < 0.45f -> "ضغط بيعي ↘"
            else -> "تذبذب عرضي ➡"
        }

        val conflict = when {
            blockReason != null -> blockReason
            clampedSlope > 0.25 && recentBullRatio < 0.38f -> "تعارض: الاتجاه صاعد لكن الشموع الأخيرة هابطة"
            clampedSlope < -0.25 && recentBullRatio > 0.62f -> "تعارض: الاتجاه هابط مع ارتداد صاعد حالي"
            pricePos > 0.86f && score >= 60 -> "تنبيه: السعر قريب جداً من المقاومة"
            pricePos < 0.14f && score <= 40 -> "تنبيه: السعر قريب جداً من الدعم"
            else -> null
        }

        val cal = ocr.calibration
        val supText = cal?.formatPrice(cal.yToPrice(supY.toFloat())) ?: "دعم مرئي"
        val resText = cal?.formatPrice(cal.yToPrice(resY.toFloat())) ?: "مقاومة مرئية"
        val breakdown = "MOM: ${(recentBullRatio * 100).toInt()}% | POS: ${(pricePos * 100).toInt()}% | SLP: ${(clampedSlope * 100).toInt()}%"

        return Result(
            signalText = signalText,
            signalBackground = bg,
            score = score,
            bullishCandles = bullCount,
            bearishCandles = bearCount,
            supportText = supText,
            resistanceText = resText,
            regimeText = regime,
            trendText = trend,
            patternText = patternLabel,
            pair = ocr.pair ?: "CHART",
            timeframe = ocr.timeframe ?: "M1",
            breakdown = breakdown,
            conflict = conflict
        )
    }

    private fun clusterLevels(ys: List<Int>, tol: Double): List<Double> {
        if (ys.isEmpty()) return emptyList()
        val sorted = ys.sorted()
        val clusters = mutableListOf(mutableListOf(sorted.first()))
        for (i in 1 until sorted.size) {
            val last = clusters.last()
            val avg = last.average()
            if (abs(sorted[i] - avg) <= tol) last.add(sorted[i])
            else clusters.add(mutableListOf(sorted[i]))
        }
        clusters.sortByDescending { it.size }
        return clusters.map { it.average() }
    }
}
EOF

echo "patch_v31b done"
