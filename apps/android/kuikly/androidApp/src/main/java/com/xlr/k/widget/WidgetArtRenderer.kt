package com.xlr.k.widget

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.DashPathEffect
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

internal enum class WidgetSizeClass {
    SMALL,
    MEDIUM,
    LARGE,
}

/**
 * 原生 Canvas 离屏渲染小组件底图：
 * 1) 三维光学琉璃渐变底面 + 双层折射玻璃厚边；
 * 2) 三档专属星穹分镜（Small 月相微窗 / Medium 偏心北斗扇盘 / Large 宋代二十八宿浑天全图）。
 * 零第三方依赖，从 Android 7 (API 24) 到 Android 16 全版本一致。
 */
internal object WidgetArtRenderer {

    private val cardinalMansions = setOf("角宿", "斗宿", "奎宿", "井宿")
    private val majorDipperHips = setOf(62956, 54061, 67301, 65378)

    private val mediumDipperNorm: Array<Pair<Float, Float>> = arrayOf(
        0.48f to 0.61f, // 摇光
        0.56f to 0.51f, // 开阳
        0.64f to 0.43f, // 玉衡
        0.71f to 0.35f, // 天权
        0.78f to 0.19f, // 天枢
        0.87f to 0.29f, // 天璇
        0.79f to 0.42f, // 天玑
    )
    private val mediumDipperEdges: Array<Pair<Int, Int>> = arrayOf(
        0 to 1, 1 to 2, 2 to 3, 3 to 4, 4 to 5, 5 to 6, 6 to 3,
    )

    fun render(
        ctx: Context,
        sizeClass: WidgetSizeClass,
        widthDp: Int,
        heightDp: Int,
        zi: Int,
        palette: WidgetPalette,
    ): Bitmap {
        val rawW = widthDp.coerceIn(120, 460).toFloat()
        val rawH = heightDp.coerceIn(120, 460).toFloat()
        val density = ctx.resources.displayMetrics.density.coerceIn(1f, 2.5f)
        // 控制总像素数 <= 130,000（配合玻璃唇边图层合计 ~720KB，远离 RemoteViews Binder 1MB 上限）
        val maxPixels = 130_000f
        val idealScale = density
        val areaScale = sqrt(maxPixels / (rawW * rawH))
        val scale = min(idealScale, areaScale).coerceAtLeast(1f)

        val pxW = (rawW * scale).toInt().coerceAtLeast(120)
        val pxH = (rawH * scale).toInt().coerceAtLeast(120)
        val bmp = Bitmap.createBitmap(pxW, pxH, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bmp)
        // 统一等比缩放（scaleX == scaleY），配合 ImageView centerCrop 彻底杜绝星盘压扁变形
        canvas.scale(pxW / rawW, pxH / rawH)

        // 先按圆角裁切画布，防止任何柔光漫射溢出到左上角形成尖直角
        val clipPath = Path().apply {
            addRoundRect(RectF(0f, 0f, rawW, rawH), 24f, 24f, Path.Direction.CW)
        }
        canvas.save()
        canvas.clipPath(clipPath)

        drawFrostHighlights(canvas, rawW, rawH, palette)

        when (sizeClass) {
            WidgetSizeClass.SMALL -> drawSmallHorologicalArc(canvas, rawW, rawH, zi, palette)
            WidgetSizeClass.MEDIUM -> drawMediumAstrolabe(canvas, rawW, rawH, palette)
            WidgetSizeClass.LARGE -> drawLargeArmillary(canvas, ctx, rawW, rawH, zi, palette)
        }
        canvas.restore()
        return bmp
    }

    /**
     * 单独绘制「方向性液态玻璃双层折射唇边」（左上亮 → 中段淡 → 右下柔光），内部 100% 透明。
     * 与 iOS WidgetPalette.swift 的 ContainerRelativeShape 双层折射边逐档对齐，替代 XML 均匀描边。
     */
    fun renderGlassRim(
        ctx: Context,
        widthDp: Int,
        heightDp: Int,
        palette: WidgetPalette,
    ): Bitmap {
        val rawW = widthDp.coerceIn(110, 460).toFloat()
        val rawH = heightDp.coerceIn(110, 460).toFloat()
        val density = ctx.resources.displayMetrics.density.coerceIn(1f, 2f)
        // 控制像素总量 <= 55,000（ARGB_8888 <= 220KB），与主画布叠加仍稳居 Binder 1MB 安全线内
        val maxPixels = 55_000f
        val areaScale = sqrt(maxPixels / (rawW * rawH))
        val scale = min(density, areaScale).coerceAtLeast(1f)

        val pxW = (rawW * scale).toInt().coerceAtLeast(110)
        val pxH = (rawH * scale).toInt().coerceAtLeast(110)
        val bmp = Bitmap.createBitmap(pxW, pxH, Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        c.scale(pxW / rawW, pxH / rawH)

        val r = 24f
        val stroke = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE }

        // 1) 内层模压玻璃柔光厚唇（inset 2.2dp, width 2.0dp）
        val innerInset = 2.2f
        stroke.strokeWidth = 2.0f
        stroke.shader = LinearGradient(
            0f, 0f, rawW, rawH,
            intArrayOf(
                WidgetPalette.alpha(Color.WHITE, if (palette.dark) 0.16f else 0.56f),
                WidgetPalette.alpha(Color.WHITE, if (palette.dark) 0.02f else 0.08f),
                WidgetPalette.alpha(Color.WHITE, if (palette.dark) 0.10f else 0.34f),
            ),
            floatArrayOf(0f, 0.48f, 1f),
            Shader.TileMode.CLAMP,
        )
        c.drawRoundRect(
            RectF(innerInset, innerInset, rawW - innerInset, rawH - innerInset),
            (r - innerInset).coerceAtLeast(4f),
            (r - innerInset).coerceAtLeast(4f),
            stroke,
        )

        // 2) 外层锐利镜面高光唇线（inset 0.5dp, width 0.9dp）
        val outerInset = 0.5f
        stroke.strokeWidth = 0.9f
        stroke.shader = LinearGradient(
            0f, 0f, rawW, rawH,
            intArrayOf(
                WidgetPalette.alpha(Color.WHITE, if (palette.dark) 0.46f else 0.94f),
                WidgetPalette.alpha(Color.WHITE, if (palette.dark) 0.08f else 0.24f),
                WidgetPalette.alpha(Color.WHITE, if (palette.dark) 0.26f else 0.62f),
            ),
            floatArrayOf(0f, 0.45f, 1f),
            Shader.TileMode.CLAMP,
        )
        c.drawRoundRect(
            RectF(outerInset, outerInset, rawW - outerInset, rawH - outerInset),
            (r - outerInset).coerceAtLeast(4f),
            (r - outerInset).coerceAtLeast(4f),
            stroke,
        )
        return bmp
    }

    private fun drawFrostHighlights(
        c: Canvas,
        w: Float,
        h: Float,
        pal: WidgetPalette,
    ) {
        val p = Paint(Paint.ANTI_ALIAS_FLAG)
        // 右下极柔和尾韵漫射（主体透光与左上高光由 XML layer-list 负责，不重洗底色）
        val rBR = maxOf(w, h) * 0.72f
        p.shader = RadialGradient(
            w * 0.92f, h * 0.92f, rBR.coerceAtLeast(16f),
            WidgetPalette.withAlpha(pal.frostBottomRight, 0.78f),
            Color.TRANSPARENT,
            Shader.TileMode.CLAMP,
        )
        c.drawRect(0f, 0f, w, h, p)
    }

    // MARK: - 光学星芒与双层发光连线

    private fun drawOpticalStar(
        c: Canvas,
        x: Float,
        y: Float,
        radius: Float,
        glow: Int,
        core: Int,
        diffraction: Boolean,
        isLight: Boolean,
    ) {
        val p = Paint(Paint.ANTI_ALIAS_FLAG)

        // 1) 外层大气柔晕：深色皮肤保留丰盈星晕；浅色皮肤大幅收紧防多星叠成黑墨团
        val outerR = radius * (if (isLight) 2.3f else 5.2f)
        p.shader = RadialGradient(
            x, y, outerR,
            intArrayOf(
                WidgetPalette.alpha(glow, if (isLight) 0.10f else 0.48f),
                WidgetPalette.alpha(glow, if (isLight) 0.03f else 0.16f),
                Color.TRANSPARENT,
            ),
            floatArrayOf(0f, 0.42f, 1f),
            Shader.TileMode.CLAMP,
        )
        c.drawCircle(x, y, outerR, p)

        // 2) 内层高亮星冕
        val coronaR = radius * (if (isLight) 1.45f else 2.25f)
        val coronaCol = if (isLight) glow else core
        p.shader = RadialGradient(
            x, y, coronaR,
            WidgetPalette.alpha(coronaCol, if (isLight) 0.28f else 0.86f),
            Color.TRANSPARENT,
            Shader.TileMode.CLAMP,
        )
        c.drawCircle(x, y, coronaR, p)

        // 3) 渐隐十字衍射星芒
        if (diffraction) {
            val rayPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.STROKE
                strokeCap = Paint.Cap.ROUND
            }
            val mainArm = radius * (if (isLight) 3.6f else 4.8f)
            val coreMid = WidgetPalette.alpha(core, if (isLight) 0.62f else 0.94f)
            rayPaint.strokeWidth = if (isLight) 0.65f else 0.75f
            rayPaint.shader = LinearGradient(
                x - mainArm, y, x + mainArm, y,
                intArrayOf(Color.TRANSPARENT, coreMid, Color.TRANSPARENT),
                null, Shader.TileMode.CLAMP,
            )
            c.drawLine(x - mainArm, y, x + mainArm, y, rayPaint)

            rayPaint.shader = LinearGradient(
                x, y - mainArm, x, y + mainArm,
                intArrayOf(Color.TRANSPARENT, coreMid, Color.TRANSPARENT),
                null, Shader.TileMode.CLAMP,
            )
            c.drawLine(x, y - mainArm, x, y + mainArm, rayPaint)

            val diagArm = radius * (if (isLight) 2.1f else 2.7f) * 0.7071f
            val glowMid = WidgetPalette.alpha(glow, if (isLight) 0.30f else 0.60f)
            rayPaint.strokeWidth = 0.45f
            rayPaint.shader = LinearGradient(
                x - diagArm, y - diagArm, x + diagArm, y + diagArm,
                intArrayOf(Color.TRANSPARENT, glowMid, Color.TRANSPARENT),
                null, Shader.TileMode.CLAMP,
            )
            c.drawLine(x - diagArm, y - diagArm, x + diagArm, y + diagArm, rayPaint)

            rayPaint.shader = LinearGradient(
                x + diagArm, y - diagArm, x - diagArm, y + diagArm,
                intArrayOf(Color.TRANSPARENT, glowMid, Color.TRANSPARENT),
                null, Shader.TileMode.CLAMP,
            )
            c.drawLine(x + diagArm, y - diagArm, x - diagArm, y + diagArm, rayPaint)
        }

        // 4) 针尖高光星核
        p.shader = null
        p.color = core
        c.drawCircle(x, y, radius * (if (isLight) 0.80f else 0.86f), p)
        if (isLight && diffraction) {
            val ring = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.STROKE
                strokeWidth = 0.55f
                color = WidgetPalette.alpha(glow, 0.36f)
            }
            c.drawCircle(x, y, radius * 1.55f, ring)
        }
    }

    private fun strokeStarLink(
        c: Canvas,
        path: Path,
        glow: Int,
        core: Int,
        isLight: Boolean,
    ) {
        val p = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeCap = Paint.Cap.ROUND
            strokeJoin = Paint.Join.ROUND
        }
        p.strokeWidth = if (isLight) 1.5f else 2.4f
        p.color = WidgetPalette.alpha(glow, if (isLight) 0.12f else 0.28f)
        c.drawPath(path, p)

        p.strokeWidth = if (isLight) 0.80f else 0.95f
        p.color = WidgetPalette.alpha(if (isLight) glow else core, if (isLight) 0.68f else 0.84f)
        c.drawPath(path, p)
    }

    // MARK: - 1. Small：「时辰月相微窗」

    private fun drawSmallHorologicalArc(
        c: Canvas,
        w: Float,
        h: Float,
        zi: Int,
        pal: WidgetPalette,
    ) {
        val cx = w * 0.49f
        val cy = h * 0.49f
        val outerR = min(w, h) * 0.34f
        val innerR = outerR * 0.77f

        fun pt(deg: Double, r: Float): Pair<Float, Float> {
            val rad = Math.toRadians(deg)
            return (cx + cos(rad).toFloat() * r) to (cy + sin(rad).toFloat() * r)
        }

        // 右侧柔和月相环境暖晕
        val (crX, crY) = pt(-28.0, innerR * 0.88f)
        val haloPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            shader = RadialGradient(
                crX, crY, 36f,
                WidgetPalette.alpha(pal.starGlow, if (pal.dark) 0.14f else 0.10f),
                Color.TRANSPARENT,
                Shader.TileMode.CLAMP,
            )
        }
        c.drawCircle(crX, crY, 36f, haloPaint)

        // 外层渐隐圆弧 (-110° -> +86°)
        val arcPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = 0.85f
            shader = LinearGradient(
                cx, cy - outerR, cx, cy + outerR,
                intArrayOf(
                    Color.TRANSPARENT,
                    WidgetPalette.withAlpha(pal.reticle, 1.8f),
                    WidgetPalette.withAlpha(pal.reticle, 1.8f),
                    Color.TRANSPARENT,
                ),
                floatArrayOf(0f, 0.32f, 0.72f, 1f),
                Shader.TileMode.CLAMP,
            )
        }
        c.drawArc(
            RectF(cx - outerR, cy - outerR, cx + outerR, cy + outerR),
            -110f, 196f, false, arcPaint,
        )

        // 内层主月牙光弧 (-96° -> +74°)
        arcPaint.strokeWidth = 1.0f
        arcPaint.shader = LinearGradient(
            cx, cy - innerR, cx, cy + innerR,
            intArrayOf(
                Color.TRANSPARENT,
                WidgetPalette.alpha(pal.starGlow, 0.55f),
                WidgetPalette.alpha(pal.starGlow, 0.38f),
                Color.TRANSPARENT,
            ),
            floatArrayOf(0f, 0.36f, 0.70f, 1f),
            Shader.TileMode.CLAMP,
        )
        c.drawArc(
            RectF(cx - innerR, cy - innerR, cx + innerR, cy + innerR),
            -96f, 170f, false, arcPaint,
        )

        // 外围精细点状星轨
        val dotR = outerR * 1.13f
        val dashPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = 0.65f
            color = WidgetPalette.withAlpha(pal.reticle, 1.1f)
            pathEffect = DashPathEffect(floatArrayOf(1.0f, 3.6f), 0f)
        }
        c.drawArc(
            RectF(cx - dotR, cy - dotR, cx + dotR, cy + dotR),
            -96f, 158f, false, dashPaint,
        )

        // 正北(-90°)与正东(0°)微刻度
        val tickPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = 0.75f
            color = WidgetPalette.withAlpha(pal.reticle, 1.9f)
        }
        for (deg in doubleArrayOf(-90.0, 0.0)) {
            val (x0, y0) = pt(deg, outerR + 4.5f)
            val (x1, y1) = pt(deg, outerR + 9.0f)
            c.drawLine(x0, y0, x1, y1, tickPaint)
        }

        // 弧间伴星圆点
        val dotPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = pal.constellation }
        for (deg in doubleArrayOf(-86.0, 10.0)) {
            val (px, py) = pt(deg, (outerR + innerR) * 0.5f)
            c.drawCircle(px, py, 1.9f, dotPaint)
        }

        // 沿右上方月相弧巡行的璀璨主星
        val t = (zi.coerceIn(1, 12) - 1) / 11.0
        val mainDeg = -68.0 + t * 84.0
        val (mx, my) = pt(mainDeg, outerR)
        val (sx, sy) = pt(mainDeg - 16.0, innerR)
        val link = Path().apply {
            moveTo(sx, sy)
            lineTo(mx, my)
        }
        strokeStarLink(c, link, pal.starGlow, pal.starCore, pal.isLightEngraved)
        drawOpticalStar(c, sx, sy, 2.2f, pal.starGlow, pal.starCore, false, pal.isLightEngraved)
        drawOpticalStar(c, mx, my, 3.5f, pal.starGlow, pal.starCore, true, pal.isLightEngraved)
    }

    // MARK: - 2. Medium：「天穹偏心星弧 + 舒展北斗」

    private fun drawMediumAstrolabe(
        c: Canvas,
        w: Float,
        h: Float,
        pal: WidgetPalette,
    ) {
        val cx = w * 0.78f
        val cy = h * 0.90f
        val outerR = h * 0.72f
        val innerR = h * 0.42f

        val p = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE }

        p.color = WidgetPalette.withAlpha(pal.reticle, 1.5f)
        p.strokeWidth = 0.85f
        c.drawArc(RectF(cx - outerR, cy - outerR, cx + outerR, cy + outerR), 180f, 180f, false, p)

        val rimR = outerR + 4.5f
        p.color = WidgetPalette.withAlpha(pal.reticle, 0.85f)
        p.strokeWidth = 0.5f
        c.drawArc(RectF(cx - rimR, cy - rimR, cx + rimR, cy + rimR), 180f, 180f, false, p)

        p.color = WidgetPalette.withAlpha(pal.reticle, 1.25f)
        p.strokeWidth = 0.65f
        c.drawArc(RectF(cx - innerR, cy - innerR, cx + innerR, cy + innerR), 180f, 180f, false, p)

        p.color = pal.reticle
        p.strokeWidth = 0.55f
        for (step in 0..6) {
            val rad = Math.toRadians(180.0 + step * 30.0)
            c.drawLine(
                cx + cos(rad).toFloat() * innerR,
                cy + sin(rad).toFloat() * innerR,
                cx + cos(rad).toFloat() * outerR,
                cy + sin(rad).toFloat() * outerR,
                p,
            )
        }

        p.strokeWidth = 0.45f
        for (step in 0..24) {
            val rad = Math.toRadians(180.0 + step * 7.5)
            c.drawLine(
                cx + cos(rad).toFloat() * outerR,
                cy + sin(rad).toFloat() * outerR,
                cx + cos(rad).toFloat() * (outerR + 3.2f),
                cy + sin(rad).toFloat() * (outerR + 3.2f),
                p,
            )
        }

        // 背景微星点
        val starPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = WidgetPalette.withAlpha(pal.constellation, 0.55f)
        }
        var seed = 0x5EED20261227UL
        for (i in 0 until 16) {
            seed = seed * 6364136223846793005UL + 1442695040888963407UL
            val x = (0.44 + ((seed shr 40) and 0x3FFFUL).toDouble() / 16383.0 * 0.52).toFloat() * w
            seed = seed * 6364136223846793005UL + 1442695040888963407UL
            val y = (0.14 + ((seed shr 40) and 0x3FFFUL).toDouble() / 16383.0 * 0.62).toFloat() * h
            c.drawCircle(x, y, 0.85f, starPaint)
        }

        // 舒展北斗七星
        val pts = mediumDipperNorm.map { (nx, ny) -> (nx * w) to (ny * h) }
        val link = Path()
        for ((a, b) in mediumDipperEdges) {
            link.moveTo(pts[a].first, pts[a].second)
            link.lineTo(pts[b].first, pts[b].second)
        }
        strokeStarLink(c, link, pal.starGlow, pal.starCore, pal.isLightEngraved)
        pts.forEachIndexed { idx, (px, py) ->
            val major = idx == 0 || idx == 3 || idx == 4 || idx == 5
            drawOpticalStar(
                c, px, py,
                radius = if (major) 2.8f else 2.1f,
                glow = pal.starGlow,
                core = pal.starCore,
                diffraction = major,
                isLight = pal.isLightEngraved,
            )
        }
    }

    // MARK: - 3. Large：「浑天北斗全图」（宋代实测二十八宿 + 光学北斗）

    private fun drawLargeArmillary(
        c: Canvas,
        ctx: Context,
        w: Float,
        h: Float,
        zi: Int,
        pal: WidgetPalette,
    ) {
        val chart = WidgetSongAtlas.load(ctx)
        // 圆心略上提并微收半径，确保外环「井」「斗」上下都与眉栏、断辞行留出干净呼吸空白
        val cx = w * 0.51f
        val cy = h * 0.482f
        val radius = min(w, h) * 0.200f

        val rot = (zi.coerceIn(1, 12) - 9) * (Math.PI / 6.0) - 0.14
        val cosR = cos(rot)
        val sinR = sin(rot)

        fun project(sx: Double, sy: Double): Pair<Float, Float> {
            val rx = sx * cosR - sy * sinR
            val ry = sx * sinR + sy * cosR
            return (cx + rx.toFloat() * radius) to (cy + ry.toFloat() * radius)
        }

        // 1) 三环极简浑天规圈
        val ringPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE }
        ringPaint.color = WidgetPalette.withAlpha(pal.reticle, 0.85f)
        ringPaint.strokeWidth = 0.55f
        c.drawCircle(cx, cy, radius * 0.45f, ringPaint)

        ringPaint.pathEffect = DashPathEffect(floatArrayOf(2.2f, 6.2f), 0f)
        c.drawCircle(cx, cy, radius * (90f / 113f), ringPaint)

        ringPaint.pathEffect = null
        ringPaint.color = WidgetPalette.withAlpha(pal.reticle, 1.20f)
        ringPaint.strokeWidth = 0.75f
        c.drawCircle(cx, cy, radius * 1.15f, ringPaint)

        // 2) 二十八宿精确不等宽宿度表盘刻度 + 四象首宿铭文
        val tickPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE }
        val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = Typeface.SERIF
            textSize = 8.5f
            textAlign = Paint.Align.CENTER
            color = WidgetPalette.alpha(pal.dim2, if (pal.dark) 0.76f else 0.70f)
        }
        val textOffsetY = -(textPaint.descent() + textPaint.ascent()) * 0.5f

        for (m in chart.mansions) {
            val isCardinal = cardinalMansions.contains(m.name)
            val theta = Math.toRadians(m.boundaryRa - chart.thetaRaOffset) + rot
            val r0 = radius * (if (isCardinal) 1.075f else 1.105f)
            val r1 = radius * 1.15f
            tickPaint.color = WidgetPalette.withAlpha(pal.reticle, if (isCardinal) 1.55f else 0.95f)
            tickPaint.strokeWidth = if (isCardinal) 0.75f else 0.45f
            c.drawLine(
                cx + cos(theta).toFloat() * r0,
                cy + sin(theta).toFloat() * r0,
                cx + cos(theta).toFloat() * r1,
                cy + sin(theta).toFloat() * r1,
                tickPaint,
            )
            if (isCardinal && m.name.isNotEmpty()) {
                val (lx, ly) = project(m.labelX * 1.015, m.labelY * 1.015)
                if (!(lx < w * 0.36f && ly < h * 0.21f)) {
                    c.drawText(m.name.substring(0, 1), lx, ly + textOffsetY, textPaint)
                }
            }
        }

        // 3) 二十八宿实测星官连线与真星
        val manPath = Path()
        for ((a, b) in chart.mansionEdges) {
            val sa = chart.stars[a] ?: continue
            val sb = chart.stars[b] ?: continue
            val (ax, ay) = project(sa.x, sa.y)
            val (bx, by) = project(sb.x, sb.y)
            manPath.moveTo(ax, ay)
            manPath.lineTo(bx, by)
        }
        val manLinePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = 0.50f
            strokeCap = Paint.Cap.ROUND
            strokeJoin = Paint.Join.ROUND
            color = WidgetPalette.withAlpha(pal.constellation, if (pal.dark) 0.36f else 0.42f)
        }
        c.drawPath(manPath, manLinePaint)

        val dotPaint = Paint(Paint.ANTI_ALIAS_FLAG)
        val haloDotPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = WidgetPalette.withAlpha(pal.constellation, if (pal.isLightEngraved) 0.14f else 0.24f)
        }
        val baseDotAlpha = if (pal.dark) 0.78f else 0.68f
        for (hip in chart.mansionStars) {
            val s = chart.stars[hip] ?: continue
            val isAnchor = chart.anchorHips.contains(hip)
            val isFirstMag = s.mag <= 1.25
            if (s.mag > 4.3 && !isAnchor) continue
            val (px, py) = project(s.x, s.y)
            val r = when {
                isFirstMag -> 1.45f
                s.mag <= 2.6 || isAnchor -> 1.0f
                else -> 0.68f
            }
            if (isFirstMag) c.drawCircle(px, py, 3.4f, haloDotPaint)
            dotPaint.color = WidgetPalette.alpha(
                pal.starCore,
                baseDotAlpha * (if (isFirstMag || isAnchor) 0.95f else 0.62f),
            )
            c.drawCircle(px, py, r, dotPaint)
        }

        // 4) 北天极准星
        ringPaint.color = WidgetPalette.withAlpha(pal.reticle, 1.4f)
        ringPaint.strokeWidth = 0.5f
        c.drawCircle(cx, cy, 2.6f, ringPaint)

        // 5) 实测北斗七星（同比例放大 1.38x）
        val dipperScale = 1.38
        val dipperPath = Path()
        for (chain in chart.dipperLines) {
            for (i in 0 until chain.size - 1) {
                val sa = chart.stars[chain[i]] ?: continue
                val sb = chart.stars[chain[i + 1]] ?: continue
                val (ax, ay) = project(sa.x * dipperScale, sa.y * dipperScale)
                val (bx, by) = project(sb.x * dipperScale, sb.y * dipperScale)
                dipperPath.moveTo(ax, ay)
                dipperPath.lineTo(bx, by)
            }
        }
        strokeStarLink(c, dipperPath, pal.starGlow, pal.starCore, pal.isLightEngraved)

        for (hip in chart.dipperStars) {
            val s = chart.stars[hip] ?: continue
            val (px, py) = project(s.x * dipperScale, s.y * dipperScale)
            val major = majorDipperHips.contains(hip)
            drawOpticalStar(
                c, px, py,
                radius = if (major) 2.15f else 1.55f,
                glow = pal.starGlow,
                core = pal.starCore,
                diffraction = major,
                isLight = pal.isLightEngraved,
            )
        }
    }
}
