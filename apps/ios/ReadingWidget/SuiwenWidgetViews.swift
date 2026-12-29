import SwiftUI
import WidgetKit

/// 小组件时间线条目：恪守「不疑不占，占了才有」。
/// - 未占态（`activeCase == nil`）：浑天星盘 + 二十八宿环绕北斗 + 当下天时与一句静语；
/// - 已占态（`activeCase != nil`）：同一套高定星穹构图内，静静呈上用户在卦台亲手起出的那一卦。
struct SuiwenWidgetEntry: TimelineEntry {
    let date: Date
    let clock: ShichenClock
    let latestCase: WidgetCaseSnapshot?
    let skinKey: String
    let quietOnly: Bool
    let hideQuestion: Bool
    var lockDialStyle: String = "astrolabe"
    var lockTapToAsk: Bool = true

    var palette: WidgetPalette {
        WidgetPalette.of(skinKey)
    }

    var activeCase: WidgetCaseSnapshot? {
        quietOnly ? nil : latestCase
    }

    var linkURL: URL {
        if let rec = activeCase {
            return WidgetDeepLink.url(for: .recent(id: rec.id))
        }
        return WidgetDeepLink.url(for: .now)
    }

    var lockLinkURL: URL {
        if lockTapToAsk {
            return WidgetDeepLink.url(for: .ask)
        }
        return linkURL
    }
}

// MARK: - 主屏根视图（配合 .contentMarginsDisabled() 让天文星弧通铺至玻璃圆角边）

@available(iOS 17.0, *)
struct SuiwenHomeWidgetView: View {
    let entry: SuiwenWidgetEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                SmallCelestialView(entry: entry)
            case .systemMedium:
                MediumCelestialView(entry: entry)
            case .systemLarge:
                LargeCelestialView(entry: entry)
            default:
                SmallCelestialView(entry: entry)
            }
        }
        .dynamicTypeSize(.xSmall ... .large)
        .xlrWidgetBackground(entry.palette)
        .widgetURL(entry.linkURL)
    }
}

// MARK: - 极简交互组件：微缩换肤印点 + 底部问事磨砂胶囊（含「问一事…」直达与「此刻起卦」原地解卦）

@available(iOS 17.0, *)
private struct SkinCycleDotButton: View {
    let palette: WidgetPalette
    let isFullColor: Bool

    var body: some View {
        Button(intent: WidgetCycleSkinIntent()) {
            ZStack {
                Circle()
                    .strokeBorder(
                        (isFullColor ? palette.ink : Color.primary).opacity(palette.dark ? 0.28 : 0.24),
                        lineWidth: 0.75
                    )
                    .frame(width: 13, height: 13)
                Circle()
                    .fill(isFullColor ? palette.starGlow : Color.primary)
                    .frame(width: 5.5, height: 5.5)
            }
            .frame(width: 22, height: 22)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("切换皮肤")
    }
}

private struct WidgetAskActionBar: View {
    let entry: SuiwenWidgetEntry
    let compact: Bool
    let isFullColor: Bool

    private var pal: WidgetPalette { entry.palette }

    private var promptText: String {
        if entry.activeCase != nil {
            return compact ? "再问一事…" : "再问一事，落六宫…"
        }
        return compact ? "问一事…" : "问一事，落六宫…"
    }

    private var barFill: Color {
        if !isFullColor { return Color.primary.opacity(0.08) }
        return pal.dark ? Color.white.opacity(0.075) : Color.white.opacity(0.56)
    }

    private var barStroke: Color {
        if !isFullColor { return Color.primary.opacity(0.16) }
        return pal.dark ? Color.white.opacity(0.14) : pal.ink.opacity(0.11)
    }

    var body: some View {
        // 整条极简磨砂胶囊：点击直达 App 首页并自动弹出键盘输入所问之事
        Link(destination: WidgetDeepLink.url(for: .ask)) {
            HStack(spacing: 8) {
                Image(systemName: "pencil.line")
                    .font(.system(size: compact ? 10.5 : 11.5, weight: .regular))
                    .foregroundStyle(isFullColor ? pal.dim2 : .secondary)

                Text(promptText)
                    .font(.system(size: compact ? 11.5 : 12.5, weight: .regular, design: .serif))
                    .tracking(0.45)
                    .foregroundStyle(isFullColor ? pal.ink.opacity(0.84) : .primary)
                    .lineLimit(1)

                Spacer(minLength: 0)

                Image(systemName: "arrow.up.right")
                    .font(.system(size: compact ? 9.5 : 10.5, weight: .medium))
                    .foregroundStyle(isFullColor ? (pal.dark ? pal.starGlow.opacity(0.85) : pal.starGlow.opacity(0.82)) : .secondary)
            }
            .padding(.horizontal, compact ? 13 : 15)
            .frame(height: compact ? 31 : 36)
            .background(
                Capsule(style: .continuous)
                    .fill(barFill)
                    .overlay(Capsule(style: .continuous).strokeBorder(barStroke, lineWidth: 0.65))
            )
            .contentShape(Capsule(style: .continuous))
        }
    }
}

// MARK: - Small：「时辰月相微窗」（左留白宋体 · 右渐隐双层星弧与光学主星 · 右下微缩换肤印点）

@available(iOS 17.0, *)
private struct SmallCelestialView: View {
    let entry: SuiwenWidgetEntry
    @Environment(\.widgetRenderingMode) private var renderingMode

    private var pal: WidgetPalette { entry.palette }
    private var isFullColor: Bool { renderingMode == .fullColor }

    var body: some View {
        ZStack(alignment: .leading) {
            SmallHorologicalArcView(
                zi: entry.activeCase?.zi ?? entry.clock.zi,
                palette: pal,
                activeGrade: entry.activeCase?.jxGrade
            )

            VStack(alignment: .leading, spacing: 5) {
                Spacer(minLength: 0)

                if let rec = entry.activeCase {
                    Text(rec.g3)
                        .font(.system(size: 27, weight: .medium, design: .serif))
                        .tracking(1.2)
                        .foregroundStyle(isFullColor ? pal.ink : .primary)
                        .xlrWidgetAccentable()

                    Text("\(rec.g1) · \(rec.g2)")
                        .font(.system(size: 11, weight: .regular, design: .serif))
                        .tracking(0.5)
                        .foregroundStyle(isFullColor ? pal.dim : .secondary)
                        .lineLimit(1)
                } else {
                    Text("\(entry.clock.ziName)时")
                        .font(.system(size: 27, weight: .medium, design: .serif))
                        .tracking(1.2)
                        .foregroundStyle(isFullColor ? pal.ink : .primary)
                        .xlrWidgetAccentable()

                    Text(entry.clock.alias)
                        .font(.system(size: 12, weight: .regular, design: .serif))
                        .tracking(0.8)
                        .foregroundStyle(isFullColor ? pal.dim : .secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
            .padding(.leading, 18)
            .padding(.trailing, 54)
            .padding(.vertical, 16)

            // 右下角极隐蔽微缩换肤印点
            VStack {
                Spacer(minLength: 0)
                HStack {
                    Spacer(minLength: 0)
                    SkinCycleDotButton(palette: pal, isFullColor: isFullColor)
                }
            }
            .padding(10)
        }
    }
}

// MARK: - Medium：「天穹偏心星弧」（左上时辰/落宫 · 右上换肤印点 · 右下北斗 · 底部极简问事与起卦栏）

@available(iOS 17.0, *)
private struct MediumCelestialView: View {
    let entry: SuiwenWidgetEntry
    @Environment(\.widgetRenderingMode) private var renderingMode

    private var pal: WidgetPalette { entry.palette }
    private var isFullColor: Bool { renderingMode == .fullColor }

    var body: some View {
        ZStack {
            MediumAstrolabeArcView(
                zi: entry.activeCase?.zi ?? entry.clock.zi,
                palette: pal,
                activeGrade: entry.activeCase?.jxGrade
            )

            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 0) {
                        if let rec = entry.activeCase {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text("\(rec.g3) · \(rec.ziName)时")
                                    .font(.system(size: 24, weight: .medium, design: .serif))
                                    .tracking(1.0)
                                    .foregroundStyle(isFullColor ? pal.ink : .primary)
                                    .xlrWidgetAccentable()
                            }
                            HStack(spacing: 6) {
                                Text("\(rec.g1) · \(rec.g2) · \(rec.g3)")
                                    .font(.system(size: 11.5, weight: .regular, design: .serif))
                                    .tracking(0.5)
                                    .foregroundStyle(isFullColor ? pal.dim : .secondary)
                                if let badge = rec.statusBadge, !badge.isEmpty {
                                    Text(badge)
                                        .font(.system(size: 9.5, weight: .regular, design: .serif))
                                        .foregroundStyle(isFullColor ? pal.dim2 : .secondary)
                                }
                            }
                            .padding(.top, 4)
                        } else {
                            Text("\(entry.clock.ziName)时 · \(entry.clock.alias)")
                                .font(.system(size: 24, weight: .medium, design: .serif))
                                .tracking(1.0)
                                .foregroundStyle(isFullColor ? pal.ink : .primary)
                                .xlrWidgetAccentable()

                            Text(entry.clock.lunarShort.isEmpty ? entry.clock.hourRange : entry.clock.lunarShort)
                                .font(.system(size: 12, weight: .regular, design: .serif))
                                .tracking(0.6)
                                .foregroundStyle(isFullColor ? pal.dim : .secondary)
                                .padding(.top, 4)
                        }
                    }

                    Spacer(minLength: 0)
                    SkinCycleDotButton(palette: pal, isFullColor: isFullColor)
                        .offset(x: 4, y: -3)
                }

                Spacer(minLength: 0)

                WidgetAskActionBar(entry: entry, compact: true, isFullColor: isFullColor)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
        }
    }
}

// MARK: - Large：「浑天北斗全图」（左上天时眉栏 · 右上铭文与换肤印点 · 中央宋代二十八宿北斗 · 底部问事与起卦胶囊）

@available(iOS 17.0, *)
private struct LargeCelestialView: View {
    let entry: SuiwenWidgetEntry
    @Environment(\.widgetRenderingMode) private var renderingMode

    private var pal: WidgetPalette { entry.palette }
    private var isFullColor: Bool { renderingMode == .fullColor }

    var body: some View {
        ZStack {
            LargeArmillaryChartView(
                zi: entry.activeCase?.zi ?? entry.clock.zi,
                palette: pal,
                activeGrade: entry.activeCase?.jxGrade
            )

            // 前景无框悬浮排版 + 底部极简问事/起卦胶囊
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 0) {
                        if let rec = entry.activeCase {
                            HStack(alignment: .center, spacing: 10) {
                                Text(rec.g3)
                                    .font(.system(size: 36, weight: .medium, design: .serif))
                                    .tracking(1.5)
                                    .foregroundStyle(isFullColor ? pal.ink : .primary)
                                    .xlrWidgetAccentable()

                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(rec.ziName)时\(rec.cat.isEmpty ? "" : " · \(rec.cat)")")
                                        .font(.system(size: 12, weight: .regular, design: .serif))
                                        .foregroundStyle(isFullColor ? pal.ink.opacity(0.88) : .primary)
                                    Text("\(rec.g1) · \(rec.g2)")
                                        .font(.system(size: 11.5, weight: .regular, design: .serif))
                                        .foregroundStyle(isFullColor ? pal.dim : .secondary)
                                }
                            }

                            HStack(spacing: 6) {
                                if !rec.stamp.isEmpty {
                                    Text(rec.stamp)
                                        .font(.system(size: 10.5, weight: .regular))
                                        .monospacedDigit()
                                        .tracking(0.3)
                                        .foregroundStyle(isFullColor ? pal.dim2 : .secondary)
                                }
                                if let badge = rec.statusBadge, !badge.isEmpty {
                                    Text("· \(badge)")
                                        .font(.system(size: 10.5, weight: .regular, design: .serif))
                                        .foregroundStyle(isFullColor ? (pal.dark ? pal.starGlow : pal.starGlow) : .secondary)
                                }
                            }
                            .padding(.top, 4)
                        } else {
                            HStack(alignment: .center, spacing: 10) {
                                Text("\(entry.clock.ziName)时")
                                    .font(.system(size: 36, weight: .medium, design: .serif))
                                    .tracking(1.5)
                                    .foregroundStyle(isFullColor ? pal.ink : .primary)
                                    .xlrWidgetAccentable()

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.clock.alias)
                                        .font(.system(size: 12.5, weight: .regular, design: .serif))
                                        .foregroundStyle(isFullColor ? pal.ink.opacity(0.90) : .primary)
                                    if !entry.clock.lunarShort.isEmpty {
                                        Text(entry.clock.lunarShort)
                                            .font(.system(size: 12, weight: .regular, design: .serif))
                                            .foregroundStyle(isFullColor ? pal.dim : .secondary)
                                    }
                                }
                            }

                            Text(entry.clock.hourRange)
                                .font(.system(size: 11, weight: .regular))
                                .monospacedDigit()
                                .tracking(0.4)
                                .foregroundStyle(isFullColor ? pal.dim2 : .secondary)
                                .padding(.top, 4)
                        }
                    }

                    Spacer(minLength: 0)

                    SkinCycleDotButton(palette: pal, isFullColor: isFullColor)
                        .offset(x: 4, y: -2)
                }

                Spacer(minLength: 0)

                // 已占态在底栏上方轻浮一句模型断辞；未占态直接保留通透留白
                if let rec = entry.activeCase, !rec.quickBrief.isEmpty {
                    Text(rec.quickBrief)
                        .font(.system(size: 12, weight: .regular, design: .serif))
                        .tracking(0.4)
                        .foregroundStyle(isFullColor ? pal.ink.opacity(0.86) : .primary)
                        .lineLimit(1)
                        .padding(.horizontal, 4)
                        .padding(.bottom, 8)
                }

                WidgetAskActionBar(entry: entry, compact: false, isFullColor: isFullColor)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.vertical, 18)
        }
    }
}

// MARK: - 锁屏 & StandBy 高定天文微组件（浑天星盘圆盘 / 极简印章圆盘 / 北斗星签矩形 / 星符单行）

@available(iOS 17.0, *)
struct SuiwenLockWidgetView: View {
    let entry: SuiwenWidgetEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let rec = entry.activeCase
        Group {
            switch family {
            case .accessoryCircular:
                if entry.lockDialStyle == "seal" {
                    LockCircularSealView(entry: entry)
                } else {
                    LockCircularAstrolabeView(entry: entry)
                }

            case .accessoryRectangular:
                LockRectangularDipperView(entry: entry)

            case .accessoryInline:
                if let rec {
                    Label {
                        Text("\(rec.g3) · \(rec.g1) \(rec.g2)")
                    } icon: {
                        Image(systemName: "sparkle")
                    }
                } else {
                    Label {
                        let tail = entry.clock.lunarShort.isEmpty ? "" : " · \(entry.clock.lunarShort)"
                        Text("\(entry.clock.ziName)时·\(entry.clock.alias)\(tail)")
                    } icon: {
                        Image(systemName: "sparkle")
                    }
                }

            default:
                Text("\(entry.clock.ziName)时")
            }
        }
        .containerBackground(for: .widget) { Color.clear }
        .widgetURL(entry.lockLinkURL)
    }
}

/// 锁屏圆形样式 A：「微型浑天星盘」（12 辰精密刻线 + 内细环 + 巡行十字星芒主星 + 居中衬线宋体）
private struct LockCircularAstrolabeView: View {
    let entry: SuiwenWidgetEntry

    var body: some View {
        let rec = entry.activeCase
        let zi = rec?.zi ?? entry.clock.zi

        ZStack {
            AccessoryWidgetBackground()

            Canvas { ctx, size in
                let s = min(size.width, size.height)
                let cx = size.width / 2
                let cy = size.height / 2
                let outerR = s * 0.445
                let innerR = s * 0.34

                // 外圈极细天文环 + 内圈净空细环
                ctx.stroke(
                    Path(ellipseIn: CGRect(x: cx - outerR, y: cy - outerR, width: outerR * 2, height: outerR * 2)),
                    with: .color(.primary.opacity(0.32)),
                    lineWidth: 0.75
                )
                ctx.stroke(
                    Path(ellipseIn: CGRect(x: cx - innerR, y: cy - innerR, width: innerR * 2, height: innerR * 2)),
                    with: .color(.primary.opacity(0.16)),
                    lineWidth: 0.5
                )

                // 十二时辰精密表盘刻线（子午卯酉四正位略长略亮）
                for i in 0..<12 {
                    let rad = (Double(i) * 30.0 - 90.0) * .pi / 180.0
                    let isCardinal = (i % 3 == 0)
                    let r0 = outerR - (isCardinal ? 4.2 : 2.6)
                    var tick = Path()
                    tick.move(to: CGPoint(x: cx + CGFloat(cos(rad)) * r0, y: cy + CGFloat(sin(rad)) * r0))
                    tick.addLine(to: CGPoint(x: cx + CGFloat(cos(rad)) * outerR, y: cy + CGFloat(sin(rad)) * outerR))
                    ctx.stroke(
                        tick,
                        with: .color(.primary.opacity(isCardinal ? 0.58 : 0.28)),
                        lineWidth: isCardinal ? 0.95 : 0.6
                    )
                }

                // 当前时辰巡行主星（带微型十字衍射星芒）
                let starRad = (Double(max(1, min(12, zi)) - 1) * 30.0 - 90.0) * .pi / 180.0
                let sx = cx + CGFloat(cos(starRad)) * outerR
                let sy = cy + CGFloat(sin(starRad)) * outerR
                let arm: CGFloat = 5.2
                var cross = Path()
                cross.move(to: CGPoint(x: sx - arm, y: sy))
                cross.addLine(to: CGPoint(x: sx + arm, y: sy))
                cross.move(to: CGPoint(x: sx, y: sy - arm))
                cross.addLine(to: CGPoint(x: sx, y: sy + arm))
                ctx.stroke(cross, with: .color(.primary.opacity(0.85)), style: StrokeStyle(lineWidth: 0.75, lineCap: .round))
                ctx.fill(
                    Path(ellipseIn: CGRect(x: sx - 2.3, y: sy - 2.3, width: 4.6, height: 4.6)),
                    with: .color(.primary)
                )
            }

            VStack(spacing: -1) {
                Text(rec?.g3 ?? "\(entry.clock.ziName)时")
                    .font(.system(size: rec != nil ? 13.5 : 14.5, weight: .semibold, design: .serif))
                    .tracking(0.5)
                    .xlrWidgetAccentable()
                Text(rec != nil ? "\(rec!.ziName)时" : entry.clock.alias)
                    .font(.system(size: 8.5, weight: .regular, design: .serif))
                    .opacity(0.68)
            }
        }
    }
}

/// 锁屏圆形样式 B：「极简印章」（双线印环 + 方寸大字 + 单颗巡星）
private struct LockCircularSealView: View {
    let entry: SuiwenWidgetEntry

    var body: some View {
        let rec = entry.activeCase
        let zi = rec?.zi ?? entry.clock.zi

        ZStack {
            AccessoryWidgetBackground()

            Canvas { ctx, size in
                let s = min(size.width, size.height)
                let cx = size.width / 2
                let cy = size.height / 2
                let r1 = s * 0.45
                let r2 = s * 0.40

                ctx.stroke(
                    Path(ellipseIn: CGRect(x: cx - r1, y: cy - r1, width: r1 * 2, height: r1 * 2)),
                    with: .color(.primary.opacity(0.62)),
                    lineWidth: 1.15
                )
                ctx.stroke(
                    Path(ellipseIn: CGRect(x: cx - r2, y: cy - r2, width: r2 * 2, height: r2 * 2)),
                    with: .color(.primary.opacity(0.24)),
                    lineWidth: 0.45
                )

                let rad = (Double(max(1, min(12, zi)) - 1) * 30.0 - 90.0) * .pi / 180.0
                let px = cx + CGFloat(cos(rad)) * ((r1 + r2) * 0.5)
                let py = cy + CGFloat(sin(rad)) * ((r1 + r2) * 0.5)
                ctx.fill(Path(ellipseIn: CGRect(x: px - 2.2, y: py - 2.2, width: 4.4, height: 4.4)), with: .color(.primary))
            }

            if let rec {
                Text(rec.g3)
                    .font(.system(size: 16, weight: .semibold, design: .serif))
                    .tracking(0.8)
                    .xlrWidgetAccentable()
            } else {
                Text(entry.clock.ziName)
                    .font(.system(size: 23, weight: .medium, design: .serif))
                    .xlrWidgetAccentable()
            }
        }
    }
}

/// 锁屏矩形：「北斗星签」（左侧衬线天时/落宫 · 右侧高透光微缩北斗七星与天穹弧）
private struct LockRectangularDipperView: View {
    let entry: SuiwenWidgetEntry

    private static let miniDipper: [CGPoint] = [
        CGPoint(x: 0.62, y: 0.78), // 摇光
        CGPoint(x: 0.69, y: 0.63), // 开阳
        CGPoint(x: 0.75, y: 0.52), // 玉衡
        CGPoint(x: 0.81, y: 0.40), // 天权
        CGPoint(x: 0.87, y: 0.20), // 天枢
        CGPoint(x: 0.95, y: 0.34), // 天璇
        CGPoint(x: 0.88, y: 0.50)  // 天玑
    ]

    private static let edges: [(Int, Int)] = [
        (0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 6), (6, 3)
    ]

    var body: some View {
        let rec = entry.activeCase

        ZStack(alignment: .leading) {
            // 右侧微缩北斗七星 + 极淡天穹弧（以透明度层次在锁屏磨砂玻璃上雕出纵深星光）
            Canvas { ctx, size in
                let w = size.width
                let h = size.height

                // 右下极淡偏心星弧
                let cx = w * 0.88
                let cy = h * 1.18
                let arcR = h * 0.96
                var arc = Path()
                arc.addArc(center: CGPoint(x: cx, y: cy), radius: arcR,
                           startAngle: .degrees(185), endAngle: .degrees(285), clockwise: false)
                ctx.stroke(arc, with: .color(.primary.opacity(0.20)), lineWidth: 0.65)

                let pts = Self.miniDipper.map { CGPoint(x: $0.x * w, y: $0.y * h) }
                var link = Path()
                for (a, b) in Self.edges {
                    link.move(to: pts[a])
                    link.addLine(to: pts[b])
                }
                ctx.stroke(link, with: .color(.primary.opacity(0.42)),
                           style: StrokeStyle(lineWidth: 0.75, lineCap: .round, lineJoin: .round))

                for (idx, p) in pts.enumerated() {
                    let major = (idx == 0 || idx == 4 || idx == 5)
                    let r: CGFloat = major ? 1.85 : 1.3
                    if major {
                        let arm: CGFloat = 4.2
                        var ray = Path()
                        ray.move(to: CGPoint(x: p.x - arm, y: p.y))
                        ray.addLine(to: CGPoint(x: p.x + arm, y: p.y))
                        ray.move(to: CGPoint(x: p.x, y: p.y - arm))
                        ray.addLine(to: CGPoint(x: p.x, y: p.y + arm))
                        ctx.stroke(ray, with: .color(.primary.opacity(0.60)), lineWidth: 0.55)
                    }
                    ctx.fill(
                        Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                        with: .color(.primary.opacity(major ? 0.98 : 0.78))
                    )
                }
            }
            .allowsHitTesting(false)

            // 左侧清晰衬线文字区（留出右侧星图净空）
            VStack(alignment: .leading, spacing: 2.5) {
                if let rec {
                    Text("\(rec.g3) · \(rec.ziName)时")
                        .font(.system(size: 15, weight: .semibold, design: .serif))
                        .tracking(0.5)
                        .xlrWidgetAccentable()
                    Text("\(rec.g1) · \(rec.g2) · \(rec.g3)")
                        .font(.system(size: 11, weight: .regular, design: .serif))
                        .opacity(0.76)
                        .lineLimit(1)
                    if !rec.quickBrief.isEmpty {
                        Text(rec.quickBrief)
                            .font(.system(size: 10, weight: .regular, design: .serif))
                            .opacity(0.58)
                            .lineLimit(1)
                    }
                } else {
                    Text("\(entry.clock.ziName)时 · \(entry.clock.alias)")
                        .font(.system(size: 15, weight: .semibold, design: .serif))
                        .tracking(0.5)
                        .xlrWidgetAccentable()
                    Text(entry.clock.lunarShort.isEmpty ? entry.clock.hourRange : "\(entry.clock.lunarShort) · \(entry.clock.hourRange.prefix(5))")
                        .font(.system(size: 11, weight: .regular, design: .serif))
                        .opacity(0.76)
                        .lineLimit(1)
                    Text("静候一问")
                        .font(.system(size: 10, weight: .regular, design: .serif))
                        .opacity(0.56)
                        .lineLimit(1)
                }
            }
            .padding(.trailing, 72)
        }
    }
}
