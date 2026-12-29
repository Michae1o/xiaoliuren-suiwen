import SwiftUI
import WidgetKit

// MARK: - 光学星芒与天文刻线绘制核心

enum CelestialPainter {
    /// 绘制真实光学镜头感星芒：丰盈暖金大气柔晕 + 星冕 + 渐隐发丝衍射十字芒 + 炽热星核。
    static func drawOpticalStar(
        in ctx: inout GraphicsContext,
        at p: CGPoint,
        radius: CGFloat,
        glow: Color,
        core: Color,
        diffraction: Bool,
        isLight: Bool
    ) {
        // 1) 外层丰盈大气柔晕
        let outerR = radius * 5.6
        ctx.fill(
            Path(ellipseIn: CGRect(x: p.x - outerR, y: p.y - outerR, width: outerR * 2, height: outerR * 2)),
            with: .radialGradient(
                Gradient(stops: [
                    .init(color: glow.opacity(isLight ? 0.28 : 0.52), location: 0.0),
                    .init(color: glow.opacity(isLight ? 0.10 : 0.18), location: 0.40),
                    .init(color: .clear, location: 1.0)
                ]),
                center: p,
                startRadius: 0,
                endRadius: outerR
            )
        )

        // 2) 内层高亮星冕
        let coronaR = radius * 2.35
        ctx.fill(
            Path(ellipseIn: CGRect(x: p.x - coronaR, y: p.y - coronaR, width: coronaR * 2, height: coronaR * 2)),
            with: .radialGradient(
                Gradient(colors: [
                    (isLight ? glow : core).opacity(isLight ? 0.56 : 0.88),
                    .clear
                ]),
                center: p,
                startRadius: 0,
                endRadius: coronaR
            )
        )

        // 3) 光学渐隐衍射十字星芒（两端自然消融至透明）
        if diffraction {
            let mainArm = radius * 5.0
            var hRay = Path()
            hRay.move(to: CGPoint(x: p.x - mainArm, y: p.y))
            hRay.addLine(to: CGPoint(x: p.x + mainArm, y: p.y))
            ctx.stroke(
                hRay,
                with: .linearGradient(
                    Gradient(colors: [.clear, core.opacity(isLight ? 0.72 : 0.94), .clear]),
                    startPoint: CGPoint(x: p.x - mainArm, y: p.y),
                    endPoint: CGPoint(x: p.x + mainArm, y: p.y)
                ),
                style: StrokeStyle(lineWidth: 0.75, lineCap: .round)
            )

            var vRay = Path()
            vRay.move(to: CGPoint(x: p.x, y: p.y - mainArm))
            vRay.addLine(to: CGPoint(x: p.x, y: p.y + mainArm))
            ctx.stroke(
                vRay,
                with: .linearGradient(
                    Gradient(colors: [.clear, core.opacity(isLight ? 0.72 : 0.94), .clear]),
                    startPoint: CGPoint(x: p.x, y: p.y - mainArm),
                    endPoint: CGPoint(x: p.x, y: p.y + mainArm)
                ),
                style: StrokeStyle(lineWidth: 0.75, lineCap: .round)
            )

            // 45° 副衍射微丝
            let diagArm = radius * 2.8 * 0.7071
            var d1 = Path()
            d1.move(to: CGPoint(x: p.x - diagArm, y: p.y - diagArm))
            d1.addLine(to: CGPoint(x: p.x + diagArm, y: p.y + diagArm))
            ctx.stroke(
                d1,
                with: .linearGradient(
                    Gradient(colors: [.clear, glow.opacity(isLight ? 0.42 : 0.64), .clear]),
                    startPoint: CGPoint(x: p.x - diagArm, y: p.y - diagArm),
                    endPoint: CGPoint(x: p.x + diagArm, y: p.y + diagArm)
                ),
                style: StrokeStyle(lineWidth: 0.5, lineCap: .round)
            )

            var d2 = Path()
            d2.move(to: CGPoint(x: p.x + diagArm, y: p.y - diagArm))
            d2.addLine(to: CGPoint(x: p.x - diagArm, y: p.y + diagArm))
            ctx.stroke(
                d2,
                with: .linearGradient(
                    Gradient(colors: [.clear, glow.opacity(isLight ? 0.42 : 0.64), .clear]),
                    startPoint: CGPoint(x: p.x + diagArm, y: p.y - diagArm),
                    endPoint: CGPoint(x: p.x - diagArm, y: p.y + diagArm)
                ),
                style: StrokeStyle(lineWidth: 0.5, lineCap: .round)
            )
        }

        // 4) 针尖高光星核
        let coreR = radius * 0.86
        ctx.fill(
            Path(ellipseIn: CGRect(x: p.x - coreR, y: p.y - coreR, width: coreR * 2, height: coreR * 2)),
            with: .color(core)
        )
        if isLight && diffraction {
            let ringR = radius * 1.7
            ctx.stroke(
                Path(ellipseIn: CGRect(x: p.x - ringR, y: p.y - ringR, width: ringR * 2, height: ringR * 2)),
                with: .color(glow.opacity(0.45)),
                lineWidth: 0.6
            )
        }
    }

    /// 绘制双层发光星轨连线（柔光底线 + 锐利芯线）。
    static func strokeStarLink(
        in ctx: inout GraphicsContext,
        path: Path,
        glow: Color,
        core: Color,
        isLight: Bool
    ) {
        ctx.stroke(
            path,
            with: .color(glow.opacity(isLight ? 0.22 : 0.30)),
            style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)
        )
        ctx.stroke(
            path,
            with: .color((isLight ? glow : core).opacity(isLight ? 0.72 : 0.84)),
            style: StrokeStyle(lineWidth: 0.95, lineCap: .round, lineJoin: .round)
        )
    }
}

// MARK: - 1. Small 专属分镜：「时辰月相微窗」（右侧双层渐隐星弧 + 暖光月牙晕 + 璀璨主星）

struct SmallHorologicalArcView: View {
    let zi: Int
    let palette: WidgetPalette
    let activeGrade: WidgetJxGrade?
    @Environment(\.widgetRenderingMode) private var renderingMode

    private var isFullColor: Bool { renderingMode == .fullColor }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let cx = w * 0.49
            let cy = h * 0.49
            let outerR = min(w, h) * 0.34
            let innerR = outerR * 0.77

            let pt: (Double, CGFloat) -> CGPoint = { deg, r in
                let rad = deg * .pi / 180.0
                return CGPoint(x: cx + CGFloat(cos(rad)) * r, y: cy + CGFloat(sin(rad)) * r)
            }

            ZStack {
                Canvas { ctx, _ in
                    let reticle = isFullColor ? palette.reticle : Color.primary.opacity(0.20)
                    let glowTone = isFullColor ? palette.starGlow : Color.primary

                    // 右侧柔和月相环境暖晕
                    let crescentCenter = pt(-28, innerR * 0.88)
                    ctx.fill(
                        Path(ellipseIn: CGRect(x: crescentCenter.x - 36, y: crescentCenter.y - 36, width: 72, height: 72)),
                        with: .radialGradient(
                            Gradient(colors: [glowTone.opacity(palette.dark ? 0.14 : 0.10), .clear]),
                            center: crescentCenter, startRadius: 0, endRadius: 36
                        )
                    )

                    // 外层渐隐圆弧（-110° → +86°）
                    var outerArc = Path()
                    outerArc.addArc(center: CGPoint(x: cx, y: cy), radius: outerR,
                                    startAngle: .degrees(-110), endAngle: .degrees(86), clockwise: false)
                    ctx.stroke(
                        outerArc,
                        with: .linearGradient(
                            Gradient(stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: reticle.opacity(1.8), location: 0.32),
                                .init(color: reticle.opacity(1.8), location: 0.72),
                                .init(color: .clear, location: 1.0)
                            ]),
                            startPoint: CGPoint(x: cx, y: cy - outerR),
                            endPoint: CGPoint(x: cx, y: cy + outerR)
                        ),
                        style: StrokeStyle(lineWidth: 0.85)
                    )

                    // 内层主月牙光弧（-96° → +74°）
                    var innerArc = Path()
                    innerArc.addArc(center: CGPoint(x: cx, y: cy), radius: innerR,
                                    startAngle: .degrees(-96), endAngle: .degrees(74), clockwise: false)
                    ctx.stroke(
                        innerArc,
                        with: .linearGradient(
                            Gradient(stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: glowTone.opacity(0.55), location: 0.36),
                                .init(color: glowTone.opacity(0.38), location: 0.70),
                                .init(color: .clear, location: 1.0)
                            ]),
                            startPoint: CGPoint(x: cx, y: cy - innerR),
                            endPoint: CGPoint(x: cx, y: cy + innerR)
                        ),
                        style: StrokeStyle(lineWidth: 1.0)
                    )

                    // 外围精细点状星轨
                    var dotArc = Path()
                    dotArc.addArc(center: CGPoint(x: cx, y: cy), radius: outerR * 1.13,
                                  startAngle: .degrees(-96), endAngle: .degrees(62), clockwise: false)
                    ctx.stroke(dotArc, with: .color(reticle.opacity(1.1)), style: StrokeStyle(lineWidth: 0.65, dash: [1.0, 3.6]))

                    // 正北(-90°)与正东(0°)微刻度
                    for deg in [-90.0, 0.0] {
                        let p0 = pt(deg, outerR + 4.5)
                        let p1 = pt(deg, outerR + 9.0)
                        var tick = Path()
                        tick.move(to: p0)
                        tick.addLine(to: p1)
                        ctx.stroke(tick, with: .color(reticle.opacity(1.9)), lineWidth: 0.75)
                    }

                    // 弧间伴星圆点
                    let nodeCol = isFullColor ? palette.constellation : Color.primary.opacity(0.45)
                    for deg in [-86.0, 10.0] {
                        let p = pt(deg, (outerR + innerR) * 0.5)
                        ctx.fill(Path(ellipseIn: CGRect(x: p.x - 1.9, y: p.y - 1.9, width: 3.8, height: 3.8)), with: .color(nodeCol))
                    }
                }

                // 上层：沿右上方月相弧巡行的璀璨主星（聚焦右上黄金视觉点 -68° → +16°）
                Canvas { ctx, _ in
                    let glow = isFullColor ? palette.starGlow : Color.primary
                    let core = isFullColor ? palette.starCore : Color.primary

                    let t = Double(max(1, min(12, zi)) - 1) / 11.0
                    let mainDeg = -68.0 + t * 84.0
                    let mainPt = pt(mainDeg, outerR)
                    let subPt = pt(mainDeg - 16.0, innerR)

                    var link = Path()
                    link.move(to: subPt)
                    link.addLine(to: mainPt)
                    CelestialPainter.strokeStarLink(in: &ctx, path: link, glow: glow, core: core, isLight: palette.isLightEngraved)

                    CelestialPainter.drawOpticalStar(
                        in: &ctx, at: subPt, radius: 2.2,
                        glow: glow, core: core, diffraction: false, isLight: palette.isLightEngraved
                    )
                    CelestialPainter.drawOpticalStar(
                        in: &ctx, at: mainPt, radius: 3.5,
                        glow: glow, core: core, diffraction: true, isLight: palette.isLightEngraved
                    )
                }
                .xlrWidgetAccentable()
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - 2. Medium 专属分镜：「天穹偏心星弧」（右下浑天扇盘 + 舒展北斗七星，内环净空托字）

struct MediumAstrolabeArcView: View {
    let zi: Int
    let palette: WidgetPalette
    let activeGrade: WidgetJxGrade?
    @Environment(\.widgetRenderingMode) private var renderingMode

    private var isFullColor: Bool { renderingMode == .fullColor }

    /// Medium 右上/右中象限舒展北斗七星（整体上提，彻底避开底部问事磨砂胶囊，零压星）
    private static let dipperNorm: [CGPoint] = [
        CGPoint(x: 0.48, y: 0.61), // 摇光
        CGPoint(x: 0.56, y: 0.51), // 开阳
        CGPoint(x: 0.64, y: 0.43), // 玉衡
        CGPoint(x: 0.71, y: 0.35), // 天权
        CGPoint(x: 0.78, y: 0.19), // 天枢
        CGPoint(x: 0.87, y: 0.29), // 天璇
        CGPoint(x: 0.79, y: 0.42)  // 天玑
    ]

    private static let dipperEdges: [(Int, Int)] = [
        (0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 6), (6, 3)
    ]

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let cx = w * 0.78
            let cy = h * 0.90
            let outerR = h * 0.72
            let innerR = h * 0.42

            ZStack {
                Canvas { ctx, _ in
                    let reticle = isFullColor ? palette.reticle : Color.primary.opacity(0.18)
                    let c = CGPoint(x: cx, y: cy)

                    var arcOuter = Path()
                    arcOuter.addArc(center: c, radius: outerR, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
                    ctx.stroke(arcOuter, with: .color(reticle.opacity(1.5)), lineWidth: 0.85)

                    var arcRim = Path()
                    arcRim.addArc(center: c, radius: outerR + 4.5, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
                    ctx.stroke(arcRim, with: .color(reticle.opacity(0.85)), lineWidth: 0.5)

                    // 内静区圆环（环内完全净空，托起右下心语）
                    var arcInner = Path()
                    arcInner.addArc(center: c, radius: innerR, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
                    ctx.stroke(arcInner, with: .color(reticle.opacity(1.25)), lineWidth: 0.65)

                    for step in 0...6 {
                        let rad = (180.0 + Double(step) * 30.0) * .pi / 180.0
                        var ray = Path()
                        ray.move(to: CGPoint(x: cx + CGFloat(cos(rad)) * innerR, y: cy + CGFloat(sin(rad)) * innerR))
                        ray.addLine(to: CGPoint(x: cx + CGFloat(cos(rad)) * outerR, y: cy + CGFloat(sin(rad)) * outerR))
                        ctx.stroke(ray, with: .color(reticle), lineWidth: 0.55)
                    }

                    for step in 0...24 {
                        let rad = (180.0 + Double(step) * 7.5) * .pi / 180.0
                        var tick = Path()
                        tick.move(to: CGPoint(x: cx + CGFloat(cos(rad)) * outerR, y: cy + CGFloat(sin(rad)) * outerR))
                        tick.addLine(to: CGPoint(x: cx + CGFloat(cos(rad)) * (outerR + 3.2), y: cy + CGFloat(sin(rad)) * (outerR + 3.2)))
                        ctx.stroke(tick, with: .color(reticle), lineWidth: 0.45)
                    }

                    var seed: UInt64 = 0x5EED20261227
                    for _ in 0..<16 {
                        seed = seed &* 6364136223846793005 &+ 1442695040888963407
                        let x = (0.44 + Double((seed >> 40) & 0x3FFF) / 16383.0 * 0.52) * w
                        seed = seed &* 6364136223846793005 &+ 1442695040888963407
                        let y = (0.14 + Double((seed >> 40) & 0x3FFF) / 16383.0 * 0.62) * h
                        let r: CGFloat = 0.85
                        ctx.fill(
                            Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                            with: .color(isFullColor ? palette.constellation.opacity(0.55) : Color.primary.opacity(0.28))
                        )
                    }
                }

                Canvas { ctx, _ in
                    let glow = isFullColor ? palette.starGlow : Color.primary
                    let core = isFullColor ? palette.starCore : Color.primary
                    let pts = Self.dipperNorm.map { CGPoint(x: $0.x * w, y: $0.y * h) }

                    var link = Path()
                    for (a, b) in Self.dipperEdges {
                        link.move(to: pts[a])
                        link.addLine(to: pts[b])
                    }
                    CelestialPainter.strokeStarLink(in: &ctx, path: link, glow: glow, core: core, isLight: palette.isLightEngraved)

                    for (idx, p) in pts.enumerated() {
                        let major = (idx == 0 || idx == 3 || idx == 4 || idx == 5)
                        CelestialPainter.drawOpticalStar(
                            in: &ctx, at: p, radius: major ? 2.8 : 2.1,
                            glow: glow, core: core, diffraction: major, isLight: palette.isLightEngraved
                        )
                    }
                }
                .xlrWidgetAccentable()
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - 宋代实测二十八宿星表加载器（同源 Assets/huiguan-atlas/song-1052.json，CC BY-SA 4.0）

private struct WidgetSongAtlas: Decodable {
    struct Projection: Decodable {
        let thetaRaOffset: Double
    }
    struct Star: Decodable {
        let x: Double
        let y: Double
        let mag: Double
    }
    struct Point2D: Decodable {
        let x: Double
        let y: Double
    }
    struct Mansion: Decodable {
        let name: String
        let anchorHip: Int
        let boundaryRa: Double
        let lines: [[Int]]
        let sectorLabel: Point2D
    }
    struct Enclosure: Decodable {
        let name: String
        let lines: [[Int]]
    }

    let projection: Projection
    let mansions: [Mansion]
    let enclosures: [Enclosure]
    let stars: [String: Star]

    struct Chart {
        let thetaRaOffset: Double
        let stars: [Int: Star]
        let mansions: [Mansion]
        let mansionEdges: [(Int, Int)]
        let mansionStars: [Int]
        let anchorHips: Set<Int>
        let enclosureEdges: [(Int, Int)]
        let enclosureStars: [Int]
        let dipperLines: [[Int]]
        let dipperStars: [Int]

        static let bundled: Chart = {
            let url = Bundle.main.url(forResource: "song-1052", withExtension: "json", subdirectory: "huiguan-atlas")
                ?? Bundle.main.url(forResource: "song-1052", withExtension: "json", subdirectory: "Assets/huiguan-atlas")
                ?? Bundle.main.url(forResource: "song-1052", withExtension: "json")
            guard let url,
                  let data = try? Data(contentsOf: url),
                  let raw = try? JSONDecoder().decode(WidgetSongAtlas.self, from: data)
            else {
                return Chart(
                    thetaRaOffset: 191, stars: [:], mansions: [],
                    mansionEdges: [], mansionStars: [], anchorHips: [],
                    enclosureEdges: [], enclosureStars: [],
                    dipperLines: [], dipperStars: []
                )
            }

            let starMap = Dictionary(uniqueKeysWithValues: raw.stars.compactMap { k, v in
                Int(k).map { ($0, v) }
            })

            var mEdges: [(Int, Int)] = []
            var mStarSet: Set<Int> = []
            var anchors: Set<Int> = []
            for m in raw.mansions {
                anchors.insert(m.anchorHip)
                for chain in m.lines {
                    for hip in chain where starMap[hip] != nil { mStarSet.insert(hip) }
                    for (a, b) in zip(chain, chain.dropFirst()) where starMap[a] != nil && starMap[b] != nil {
                        mEdges.append((a, b))
                    }
                }
            }

            var eEdges: [(Int, Int)] = []
            var eStarSet: Set<Int> = []
            var dLines: [[Int]] = []
            var dStarSet: Set<Int> = []
            for enc in raw.enclosures {
                if enc.name == "北斗" {
                    dLines = enc.lines
                    for chain in enc.lines {
                        for hip in chain where starMap[hip] != nil { dStarSet.insert(hip) }
                    }
                } else {
                    for chain in enc.lines {
                        for hip in chain where starMap[hip] != nil { eStarSet.insert(hip) }
                        for (a, b) in zip(chain, chain.dropFirst()) where starMap[a] != nil && starMap[b] != nil {
                            eEdges.append((a, b))
                        }
                    }
                }
            }

            // 保持稳定排序，避免 Canvas 绘制顺序抖动
            let mStars = mStarSet.sorted()
            let eStars = eStarSet.subtracting(mStarSet).subtracting(dStarSet).sorted()
            let dStars = dStarSet.sorted()

            return Chart(
                thetaRaOffset: raw.projection.thetaRaOffset,
                stars: starMap,
                mansions: raw.mansions,
                mansionEdges: mEdges,
                mansionStars: mStars,
                anchorHips: anchors,
                enclosureEdges: eEdges,
                enclosureStars: eStars,
                dipperLines: dLines,
                dipperStars: dStars
            )
        }()
    }
}

// MARK: - 3. Large 专属分镜：「浑天北斗全图」（宋代实测二十八宿艺术化提纯 + 不等宽宿度刻线 + 光学北斗主焦）

struct LargeArmillaryChartView: View {
    let zi: Int
    let palette: WidgetPalette
    let activeGrade: WidgetJxGrade?
    @Environment(\.widgetRenderingMode) private var renderingMode

    private var isFullColor: Bool { renderingMode == .fullColor }

    /// 四象首宿（东青龙·角 / 北玄武·斗 / 西白虎·奎 / 南朱雀·井），外圈仅铭此四字保持留白呼吸
    private static let cardinalMansions: Set<String> = ["角宿", "斗宿", "奎宿", "井宿"]

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let chart = WidgetSongAtlas.Chart.bundled

            // 星盘居中微偏右、略上提并微收半径，确保已占断辞与底部胶囊与外环「斗/井」彻底隔离
            let cx = w * 0.54
            let cy = h * 0.502
            let radius = min(w, h) * 0.238

            // 随十二时辰绕北天极刚性旋周（斗柄回旋，二十八宿相对位置与宿度零畸变）
            let rot = Double(max(1, min(12, zi)) - 9) * (.pi / 6.0) - 0.14
            let cosR = cos(rot)
            let sinR = sin(rot)

            let project: (Double, Double) -> CGPoint = { sx, sy in
                let rx = sx * cosR - sy * sinR
                let ry = sx * sinR + sy * cosR
                return CGPoint(x: cx + CGFloat(rx) * radius, y: cy + CGFloat(ry) * radius)
            }

            ZStack {
                // 下层：三环极简浑天规圈 + 28 宿不等宽精密刻度 + 四象首宿铭文 + 轻盈雾银二十八宿真星
                Canvas { ctx, _ in
                    let reticle = isFullColor ? palette.reticle : Color.primary.opacity(0.16)
                    let cCol = isFullColor ? palette.constellation : Color.primary.opacity(0.38)
                    let starDot = isFullColor
                        ? palette.starCore.opacity(palette.dark ? 0.78 : 0.68)
                        : Color.primary.opacity(0.70)
                    let labelCol = isFullColor
                        ? palette.dim2.opacity(palette.dark ? 0.76 : 0.70)
                        : Color.secondary.opacity(0.60)

                    // 1) 三环极简浑天规圈（内极环 0.45 · 赤道虚线环 90/113 · 外宿环 1.15）
                    let rings: [(frac: CGFloat, lw: CGFloat, op: Double, dashed: Bool)] = [
                        (0.45, 0.55, 0.85, false),
                        (CGFloat(90.0 / 113.0), 0.55, 0.85, true),
                        (1.15, 0.75, 1.20, false)
                    ]
                    for ring in rings {
                        let r = radius * ring.frac
                        let circle = Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
                        if ring.dashed {
                            ctx.stroke(circle, with: .color(reticle.opacity(ring.op)),
                                       style: StrokeStyle(lineWidth: ring.lw, dash: [2.2, 6.2]))
                        } else {
                            ctx.stroke(circle, with: .color(reticle.opacity(ring.op)), lineWidth: ring.lw)
                        }
                    }

                    // 2) 二十八宿精确不等宽宿度表盘刻度（四象首宿略长，外圈仅题「角·斗·奎·井」四字，告别拥挤）
                    for m in chart.mansions {
                        let isCardinal = Self.cardinalMansions.contains(m.name)
                        let theta = (m.boundaryRa - chart.thetaRaOffset) * .pi / 180.0 + rot
                        let r0 = radius * (isCardinal ? 1.075 : 1.105)
                        let r1 = radius * 1.15
                        var tick = Path()
                        tick.move(to: CGPoint(x: cx + CGFloat(cos(theta)) * r0, y: cy + CGFloat(sin(theta)) * r0))
                        tick.addLine(to: CGPoint(x: cx + CGFloat(cos(theta)) * r1, y: cy + CGFloat(sin(theta)) * r1))
                        ctx.stroke(
                            tick,
                            with: .color(reticle.opacity(isCardinal ? 1.55 : 0.95)),
                            lineWidth: isCardinal ? 0.75 : 0.45
                        )

                        if isCardinal {
                            let lp = project(m.sectorLabel.x * 1.015, m.sectorLabel.y * 1.015)
                            if !(lp.x < w * 0.36 && lp.y < h * 0.21) {
                                let ch = String(m.name.prefix(1))
                                let text: Text = Text(ch)
                                    .font(.system(size: 8.5, weight: .regular, design: .serif))
                                    .foregroundColor(labelCol)
                                ctx.draw(text, at: lp, anchor: .center)
                            }
                        }
                    }

                    // 3) 二十八宿实测星官（退居柔和中景：发丝淡连线 + 过滤过密暗星以防团块粘连，保留全部 28 宿真实轮廓）
                    var manPath = Path()
                    for (a, b) in chart.mansionEdges {
                        guard let sa = chart.stars[a], let sb = chart.stars[b] else { continue }
                        manPath.move(to: project(sa.x, sa.y))
                        manPath.addLine(to: project(sb.x, sb.y))
                    }
                    ctx.stroke(manPath, with: .color(cCol.opacity(palette.dark ? 0.36 : 0.42)),
                               style: StrokeStyle(lineWidth: 0.50, lineCap: .round, lineJoin: .round))

                    for hip in chart.mansionStars {
                        guard let s = chart.stars[hip] else { continue }
                        let isAnchor = chart.anchorHips.contains(hip)
                        let isFirstMag = s.mag <= 1.25
                        // 极暗填充星（> 4.3 等且非距星）隐去圆点仅留连线骨架，彻底消除翼宿/奎宿白点拥挤感
                        if s.mag > 4.3 && !isAnchor { continue }

                        let p = project(s.x, s.y)
                        let r: CGFloat = isFirstMag ? 1.45 : (s.mag <= 2.6 || isAnchor ? 1.0 : 0.68)
                        if isFirstMag {
                            let hr: CGFloat = 3.4
                            ctx.fill(
                                Path(ellipseIn: CGRect(x: p.x - hr, y: p.y - hr, width: hr * 2, height: hr * 2)),
                                with: .color(cCol.opacity(palette.isLightEngraved ? 0.14 : 0.24))
                            )
                        }
                        ctx.fill(
                            Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                            with: .color(starDot.opacity(isFirstMag || isAnchor ? 0.95 : 0.62))
                        )
                    }

                    // 4) 北天极中心纤细圆点准星
                    let poleR: CGFloat = 2.6
                    ctx.stroke(
                        Path(ellipseIn: CGRect(x: cx - poleR, y: cy - poleR, width: poleR * 2, height: poleR * 2)),
                        with: .color(reticle.opacity(1.4)),
                        lineWidth: 0.5
                    )
                }

                // 上层主焦：宋代星表实测北斗七星（绕北极同比例放大 1.38× 居中舒展，斗柄仍直指角宿，光学衍射星芒清晰分明）
                Canvas { ctx, _ in
                    let glow = isFullColor ? palette.starGlow : Color.primary
                    let core = isFullColor ? palette.starCore : Color.primary
                    let dipperScale = 1.38

                    var link = Path()
                    for chain in chart.dipperLines {
                        for (a, b) in zip(chain, chain.dropFirst()) {
                            guard let sa = chart.stars[a], let sb = chart.stars[b] else { continue }
                            link.move(to: project(sa.x * dipperScale, sa.y * dipperScale))
                            link.addLine(to: project(sb.x * dipperScale, sb.y * dipperScale))
                        }
                    }
                    CelestialPainter.strokeStarLink(in: &ctx, path: link, glow: glow, core: core, isLight: palette.isLightEngraved)

                    // 玉衡/天枢/摇光/开阳（四颗最亮主星）带柔和光学衍射星芒
                    let majorDipper: Set<Int> = [62956, 54061, 67301, 65378]
                    for hip in chart.dipperStars {
                        guard let s = chart.stars[hip] else { continue }
                        let p = project(s.x * dipperScale, s.y * dipperScale)
                        let major = majorDipper.contains(hip)
                        CelestialPainter.drawOpticalStar(
                            in: &ctx, at: p, radius: major ? 2.15 : 1.55,
                            glow: glow, core: core, diffraction: major, isLight: palette.isLightEngraved
                        )
                    }
                }
                .xlrWidgetAccentable()
            }
        }
        .allowsHitTesting(false)
    }
}
