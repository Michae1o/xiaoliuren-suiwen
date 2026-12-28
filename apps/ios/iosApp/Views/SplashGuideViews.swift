import SwiftUI
import UIKit

// MARK: - CSS Cubic Bezier 求解（与 SplashPage.kt / CastFx.kt 逐项一致）

func xlrCubicBezier(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ t: Double) -> Double {
    let tt = min(1, max(0, t))
    var u = tt
    for _ in 0..<7 {
        let omt = 1 - u
        let x = 3 * omt * omt * u * x1 + 3 * omt * u * u * x2 + u * u * u
        let d = 3 * omt * omt * x1 + 6 * omt * u * (x2 - x1) + 3 * u * u * (1 - x2)
        if abs(d) < 1e-5 { break }
        u = min(1, max(0, u - (x - tt) / d))
    }
    let omt = 1 - u
    return 3 * omt * omt * u * y1 + 3 * omt * u * u * y2 + u * u * u
}

private let kEaseOut: (Double) -> Double = { xlrCubicBezier(0.22, 1.0, 0.36, 1.0, $0) }
private let kFxEase: (Double) -> Double  = { xlrCubicBezier(0.34, 0.72, 0.22, 1.0, $0) }

// MARK: - 箭头图标（开屏圆钮 & 剥离小球）

private struct SplashArrowGlyph: View {
    let color: Color
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            var p = Path()
            p.move(to: CGPoint(x: w * 0.24, y: h * 0.50))
            p.addLine(to: CGPoint(x: w * 0.76, y: h * 0.50))
            p.move(to: CGPoint(x: w * 0.54, y: h * 0.28))
            p.addLine(to: CGPoint(x: w * 0.76, y: h * 0.50))
            p.addLine(to: CGPoint(x: w * 0.54, y: h * 0.72))
            ctx.stroke(p, with: .color(color),
                       style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
        .frame(width: 18, height: 18)
    }
}

// MARK: - 开屏星点（固定种子 0x5EED20261031，150 颗，逐笔对齐 SplashPage.kt StarField）

private struct SplashStarFieldView: View {
    let alpha: Double
    @Environment(\.displayScale) private var scale
    let dot: Color
    let accent: Color

    var body: some View {
        Canvas { ctx, size in
            var s: UInt64 = 0x5EED20261031
            for _ in 0..<150 {
                s = s &* 6364136223846793005 &+ 1442695040888963407
                let x = Double((s >> 40) & 0x3FFF) / 16383.0 * size.width
                s = s &* 6364136223846793005 &+ 1442695040888963407
                let y = Double((s >> 40) & 0x3FFF) / 16383.0 * size.height
                s = s &* 6364136223846793005 &+ 1442695040888963407
                let t = Double((s >> 40) & 0x3FFF) / 16383.0
                let radius = (0.5 + t * 1.2) / Double(scale)
                let a = 0.07 + t * 0.28
                let c = t > 0.82 ? accent.opacity(a) : dot.opacity(a * 0.75)
                let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                ctx.fill(Path(ellipseIn: rect), with: .color(c))
            }
        }
        .opacity(alpha)
        .allowsHitTesting(false)
    }
}

// MARK: - 开屏「二十八宿环绕北斗」（1:1 复刻 SplashOrbit.kt）

/// 贴图和弧长表只随开屏存活。初始化后按轨道序号直接取图，逐帧无需格式化路径。
private final class OrbitArtwork: ObservableObject {
    struct Tile {
        let stars: Image?
        let flare: Image?
    }

    let path: OrbitPath
    let tiles: [Tile]
    let north: Image?

    init(_ set: OrbitSet) {
        let directory = "Assets/splash-orbit/\(set.key)"
        func image(_ name: String) -> Image? {
            guard let url = Bundle.main.path(forResource: name, ofType: "png", inDirectory: directory),
                  let ui = UIImage(contentsOfFile: url) else { return nil }
            return Image(uiImage: ui)
        }
        path = OrbitPath(set: set)
        north = image("north")
        tiles = (0..<(set.g.count / 7)).map { i in
            let index = String(format: "%02d", i + 1)
            return Tile(stars: image("s" + index), flare: image("f" + index))
        }
    }
}

private final class OrbitPath {
    static let arcN = 1440
    static let twoPi = Double.pi * 2.0

    let set: OrbitSet
    let cs: Double
    let sn: Double
    let ar: [Double]
    let total: Double
    let s0: [Double]

    init(set: OrbitSet) {
        self.set = set
        let th = set.tiltDeg * Self.twoPi / 360.0
        self.cs = cos(th)
        self.sn = sin(th)
        var table = [Double](repeating: 0, count: Self.arcN + 1)
        var acc = 0.0
        var prevX = 0.0, prevY = 0.0
        for i in 0...Self.arcN {
            let t = Double(i) * Self.twoPi / Double(Self.arcN)
            let a = set.a * cos(t), b = set.b * sin(t)
            let x = set.cx + a * cs - b * sn
            let y = set.cy + a * sn + b * cs
            if i > 0 { acc += hypot(x - prevX, y - prevY) }
            prevX = x
            prevY = y
            table[i] = acc
        }
        self.ar = table
        self.total = acc

        let n = set.g.count / 7
        var starts = [Double](repeating: 0, count: n)
        for i in 0..<n {
            var p = set.g[i * 7 + 6].truncatingRemainder(dividingBy: Self.twoPi)
            if p < 0 { p += Self.twoPi }
            let q = p / Self.twoPi * Double(Self.arcN)
            let idx = min(Self.arcN - 1, max(0, Int(q)))
            let f = q - Double(idx)
            starts[i] = table[idx] + (table[idx + 1] - table[idx]) * f
        }
        self.s0 = starts
    }

    func angleAt(_ pos: Double) -> Double {
        guard total > 0 else { return 0 }
        var v = pos.truncatingRemainder(dividingBy: total)
        if v < 0 { v += total }
        var lo = 0, hi = Self.arcN
        while hi - lo > 1 {
            let m = (lo + hi) >> 1
            if ar[m] < v { lo = m } else { hi = m }
        }
        let d = ar[hi] - ar[lo]
        let f = d > 0 ? (v - ar[lo]) / d : 0
        return (Double(lo) + f) * Self.twoPi / Double(Self.arcN)
    }

    func point(at angle: Double) -> (x: Double, y: Double) {
        let a = set.a * cos(angle), b = set.b * sin(angle)
        return (set.cx + a * cs - b * sn, set.cy + a * sn + b * cs)
    }
}

private struct SplashOrbitView: View {
    @StateObject private var artwork: OrbitArtwork
    let alpha: Double
    let screenSize: CGSize
    let elapsed: TimeInterval

    init(set: OrbitSet, alpha: Double, screenSize: CGSize, elapsed: TimeInterval) {
        _artwork = StateObject(wrappedValue: OrbitArtwork(set))
        self.alpha = alpha
        self.screenSize = screenSize
        self.elapsed = elapsed
    }

    private static let turnSec = 24.0
    private static let bobPeriods: [Double] = [3.0, 4.0, 4.8, 6.0]
    private static let contentW = 0.6668
    private static let contentBottom = 0.90

    var body: some View {
        let path = artwork.path
        let set = path.set
        let tiles = artwork.tiles
        let north = artwork.north
        let sw = Double(screenSize.width)
        let sh = Double(screenSize.height)
        let cw = set.bx1 - set.bx0
        let ch = set.by1 - set.by0
        let k = Self.contentW * sw / max(1, max(cw, ch))
        let left = sw / 2.0 - (set.bx0 + set.bx1) / 2.0 * k
        let top = sh * Self.contentBottom - set.by1 * k
        let progress = (elapsed.truncatingRemainder(dividingBy: Self.turnSec)) / Self.turnSec
        let twoPi = Double.pi * 2.0
        Canvas { ctx, _ in
            for gi in tiles.indices {
                let i = gi * 7
                let bx = set.g[i]
                let by = set.g[i + 1]
                let bw = set.g[i + 2]
                let bh = set.g[i + 3]
                let scx = set.g[i + 4]
                let scy = set.g[i + 5]
                let id = gi < set.ids.count ? set.ids[gi] : (gi + 1)
                let ang = path.angleAt(path.s0[gi] + path.total * progress)
                let amp = 8.0 + Double(id % 3) * 1.5
                let phase = Double(id) * 2.399963229728653
                let bob = amp * sin(progress * Self.turnSec * twoPi / Self.bobPeriods[id % 4] + phase)
                let point = path.point(at: ang)
                let tx = (point.x - scx) * k
                let ty = (point.y - scy + bob) * k
                let rect = CGRect(
                    x: left + bx * k + tx,
                    y: top + by * k + ty,
                    width: bw * k,
                    height: bh * k
                )
                if let stars = tiles[gi].stars {
                    ctx.draw(stars, in: rect)
                }
                if let flare = tiles[gi].flare {
                    let lightWave = (1.0 + sin(progress * twoPi * Double(4 + id % 3) + Double(id) * 2.3999632)) * 0.5
                    let sparkle: Double
                    if set.key == "hei" || set.key == "mg" {
                        sparkle = 0.45 + 0.55 * lightWave * lightWave * lightWave
                    } else {
                        sparkle = 0.12 + 0.88 * lightWave * lightWave * lightWave
                    }
                    ctx.opacity = sparkle
                    ctx.draw(flare, in: rect)
                    ctx.opacity = 1.0
                }
            }
            if let north {
                let nDy = 3.0 * sin(progress * twoPi * 6.0)
                let nRect = CGRect(
                    x: left + set.nx * k,
                    y: top + set.ny * k + nDy,
                    width: set.nw * k,
                    height: set.nh * k
                )
                ctx.draw(north, in: nRect)
            }
        }
        .opacity(alpha * 0.9)
        .allowsHitTesting(false)
    }
}

// MARK: - 开屏主视图（1:1 复刻 SplashPage.kt：五段飞行 + 三曲线形变落地 + 剥离小球）

private struct SplashButtonFrameKey: PreferenceKey {
    static var defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        let n = nextValue()
        if n.width > 1 { value = n }
    }
}

struct SplashOverlayView: View {
    @ObservedObject var session: AppSession
    let d: SkinDef
    let skinKey: String
    let sendRect: CGRect

    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var scenePhase
    @State private var introSettled = false
    @State private var orbitStart = Date()
    @State private var mountTime = Date()
    @State private var tapTime: Date? = nil
    @State private var buttonRect: CGRect = .zero
    @State private var didRevealCard = false
    @State private var didFinish = false

    private let msMotion = 720.0
    private let msMorph  = 620.0
    private let msSeed   = 480.0
    private let tEnd     = 1620.0

    private struct Kf { let at, fx, ty, sx, sy: Double }
    private let segs: [(Double, Double, Double, Double)] = [
        (0.0, 0.0, 0.58, 1.0),
        (0.1, 0.9, 0.2, 1.0),
        (0.45, 0.0, 0.88, 0.52),
        (0.35, 0.0, 0.9, 0.45),
        (0.2, 0.8, 0.3, 1.0),
    ]

    private struct SplashFrame {
        let t: Double
        let tapped: Bool
        let enterA, enterY, breathY: Double
        let mx, my, msx, msy: Double
        let wPt, hPt, rPt, leftPt, topPt: Double
        let cardX, cardY, cardW, cardH: Double
        let glassMix, textA, layerA, arrowA: Double
    }

    private func computeFrame(now: Date, screenSize: CGSize) -> SplashFrame {
        let sinceMount = max(0, now.timeIntervalSince(mountTime) * 1000.0)
        let t: Double = tapTime.map { max(0, now.timeIntervalSince($0) * 1000.0) } ?? -1.0
        let tapped = t >= 0

        let enterP = introSettled ? 1 : min(1, max(0, (sinceMount - 500.0) / 700.0))
        let enterA = kEaseOut(enterP)
        let enterY = 8.0 * (1.0 - enterA)
        let breathY: Double = {
            guard !reduced, !tapped, sinceMount > 2100.0 else { return 0 }
            let cyc = (sinceMount - 2100.0).truncatingRemainder(dividingBy: 4200.0)
            if cyc < 2100.0 {
                return -3.0 * kEaseOut(cyc / 2100.0)
            } else {
                return -3.0 * (1.0 - xlrCubicBezier(0.4, 0, 1, 1, (cyc - 2100.0) / 2100.0))
            }
        }()

        let pm = tapped ? min(1, max(0, t / msMotion)) : 0
        let mm = tapped ? min(1, max(0, (t - msMotion) / msMorph)) : 0

        let screenH = Double(screenSize.height)
        let rise = min(104.0, screenH * 0.12)
        let bounce = rise * 0.46

        let bw = buttonRect.width > 1 ? Double(buttonRect.width) : 58.0
        let bx = buttonRect.width > 1 ? Double(buttonRect.minX) : (Double(screenSize.width) - bw) / 2.0
        let by = buttonRect.width > 1 ? Double(buttonRect.minY) : screenH * 0.56

        let card = session.askCardRect
        let cardW = card.width > 1 ? Double(card.width) : (Double(screenSize.width) - 44.0)
        let cardH = card.height > 1 ? Double(card.height) : 210.0
        let cardX = card.width > 1 ? Double(card.minX) : 22.0
        let cardY = card.height > 1 ? Double(card.minY) : (screenH - 71.0 - cardH)

        let dx = (cardX + cardW / 2.0) - (bx + bw / 2.0)
        let floorY = screenH - bw - by

        var mx = 0.0, my = 0.0, msx = 1.0, msy = 1.0
        if tapped {
            let kfs = [
                Kf(at: 0.00, fx: 0,    ty: 0,               sx: 1,    sy: 1),
                Kf(at: 0.13, fx: 0,    ty: 3,               sx: 1.07, sy: 0.93),
                Kf(at: 0.42, fx: 0.08, ty: -rise,           sx: 0.97, sy: 1.04),
                Kf(at: 0.83, fx: 1,    ty: floorY,          sx: 0.95, sy: 1.09),
                Kf(at: 0.92, fx: 1,    ty: floorY,          sx: 1.18, sy: 0.82),
                Kf(at: 1.00, fx: 1,    ty: floorY - bounce, sx: 1,    sy: 1),
            ]
            var i = 0
            while i < kfs.count - 2 && pm > kfs[i + 1].at { i += 1 }
            let a = kfs[i], c = kfs[i + 1]
            let span = max(0.0001, c.at - a.at)
            let seg = segs[min(i, segs.count - 1)]
            let k = xlrCubicBezier(seg.0, seg.1, seg.2, seg.3, (pm - a.at) / span)
            mx = (a.fx + (c.fx - a.fx) * k) * dx
            my = a.ty + (c.ty - a.ty) * k
            msx = a.sx + (c.sx - a.sx) * k
            msy = a.sy + (c.sy - a.sy) * k
        }

        let eW = xlrCubicBezier(0.2, 0.75, 0.25, 1.0, mm)
        let eT = xlrCubicBezier(0.2, 0.72, 0.24, 1.0, mm)
        let eR = xlrCubicBezier(0.4, 0.05, 0.2, 1.0, mm)
        let wPt = bw + (cardW - bw) * eW
        let hPt = bw + (cardH - bw) * eW
        let rPt = (bw / 2.0) + (24.0 - bw / 2.0) * eR
        let leftPt = (bx + mx) + (cardX - (bx + mx)) * eT
        let topPt = (by + my) + (cardY - (by + my)) * eT

        let glassMix = tapped ? xlrCubicBezier(0.2, 0.85, 0.25, 1.0, max(0, t - msMotion) / 260.0) : 0
        let textA = tapped ? min(1, max(0, 1.0 - max(0, t - 150.0) / 260.0)) : 1.0
        let layerA = tapped ? min(1, max(0, 1.0 - xlrCubicBezier(0.2, 0.75, 0.25, 1.0, max(0, t - msMotion) / 560.0))) : 1.0
        let arrowA = tapped ? min(1, max(0, 1.0 - t / 220.0)) : 1.0

        return SplashFrame(
            t: t, tapped: tapped,
            enterA: enterA, enterY: enterY, breathY: breathY,
            mx: mx, my: my, msx: msx, msy: msy,
            wPt: wPt, hPt: hPt, rPt: rPt, leftPt: leftPt, topPt: topPt,
            cardX: cardX, cardY: cardY, cardW: cardW, cardH: cardH,
            glassMix: glassMix, textA: textA, layerA: layerA, arrowA: arrowA
        )
    }

    var body: some View {
        GeometryReader { geo in
            // 星图和入场共享一个时间源。减弱动效下淡入完成后无需持续唤醒。
            TimelineView(.animation(paused: scenePhase != .active || (reduced && introSettled && tapTime == nil))) { timeline in
                splashContent(st: computeFrame(now: timeline.date, screenSize: geo.size),
                              screenSize: geo.size, now: timeline.date)
            }
        }
        .ignoresSafeArea()
        .task(id: reduced) {
            guard reduced else { return }
            let remaining = max(0, 1.2 + mountTime.timeIntervalSinceNow)
            do { try await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000)) } catch { return }
            introSettled = true
        }
        .onPreferenceChange(SplashButtonFrameKey.self) { r in
            if tapTime == nil && r.width > 1 {
                buttonRect = r
            }
        }
    }

    @ViewBuilder
    private func splashContent(st: SplashFrame, screenSize: CGSize, now: Date) -> some View {
        ZStack(alignment: .topLeading) {
            d.bg.opacity(st.layerA).ignoresSafeArea()

            SplashStarFieldView(
                alpha: st.layerA,
                dot: d.dark ? .white : d.ink,
                accent: d.accent
            )

            if !st.tapped, let set = SplashOrbitData.sets[skinKey] {
                SplashOrbitView(set: set, alpha: st.textA, screenSize: screenSize,
                                elapsed: reduced ? 0 : max(0, now.timeIntervalSince(orbitStart)))
                    .id(skinKey)
            }

            VStack(spacing: 0) {
                Spacer().frame(height: screenSize.height * 0.18)

                Rectangle()
                    .fill(d.accentLine)
                    .frame(width: 1, height: 18)
                    .opacity(st.textA)

                Circle()
                    .fill(d.accent)
                    .frame(width: 4, height: 4)
                    .opacity(st.textA)

                Text("道家小六壬")
                    .font(.system(size: 34, weight: .regular, design: .serif))
                    .tracking(10.2)
                    .frame(height: 46)
                    .foregroundColor(d.ink)
                    .padding(.top, 18)
                    .opacity(st.textA)

                Text("基于邵一尘老师 · 道家小六壬所作")
                    .font(.system(size: 12.5, design: .serif))
                    .tracking(0.75)
                    .frame(height: 20)
                    .foregroundColor(d.dim2)
                    .padding(.top, 11)
                    .opacity(st.textA)

                Rectangle()
                    .fill(d.accentLine)
                    .frame(width: 44, height: 1)
                    .padding(.top, 18)
                    .opacity(st.textA)

                Text("无事不卦 · 心动即卦 · 一事不二卦")
                    .font(.system(size: 16, design: .serif))
                    .tracking(2.6)
                    .lineLimit(1).minimumScaleFactor(0.8).frame(height: 26)
                    .foregroundColor(d.ink)
                    .padding(.top, 16)
                    .opacity(st.textA)

                VStack(spacing: 0) {
                    Text("问题要具体：问什么，卦就答什么").frame(height: 24)
                    Text("越拆细越容易错 —— 够用即止").frame(height: 24)
                    Text("结果只到「参考」层级，决定权在你").frame(height: 24)
                }
                .font(.system(size: 12, design: .serif))
                .foregroundColor(d.dim2)
                .padding(.top, 16)
                .opacity(st.textA)

                Spacer().frame(height: 24)

                ZStack {
                    if st.t <= msMotion {
                        ZStack {
                            Circle()
                                .fill(st.tapped ? d.accent : Color.clear)
                            if !st.tapped {
                                Circle()
                                    .fill(LinearGradient(
                                        colors: [d.veil(0.56), d.veil(0.22)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ))
                            }
                            Circle()
                                .stroke(d.cardLine, lineWidth: 1)
                            Circle()
                                .inset(by: 1.5)
                                .stroke(d.cardLine, lineWidth: 1)
                            if st.arrowA > 0 {
                                SplashArrowGlyph(color: st.tapped ? d.onAccent : d.ink)
                                    .opacity(st.arrowA)
                            }
                        }
                        .frame(width: 58, height: 58)
                        .background(GeometryReader { bg in
                            Color.clear.preference(key: SplashButtonFrameKey.self,
                                                   value: bg.frame(in: .named("askRoot")))
                        })
                        .scaleEffect(x: st.msx, y: st.msy)
                        .offset(x: st.mx, y: st.enterY + st.breathY + st.my)
                        .opacity(st.enterA)
                        .contentShape(Circle())
                        .onTapGesture {
                            if !st.tapped { triggerEnter() }
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("点击进入")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityIdentifier("splash.enter")
                        .accessibilityAction { if !st.tapped { triggerEnter() } }
                    }
                }
                .frame(width: 58, height: 58)

                if !st.tapped {
                    HStack(spacing: 12) {
                        Rectangle()
                            .fill(Color(red: 0.86, green: 0.73, blue: 0.47).opacity(0.30))
                            .frame(width: 40, height: 1)
                        Text("点击进入")
                            .font(.system(size: 11.5))
                            .tracking(3.2)
                            .frame(height: 18)
                            .foregroundColor(Color(red: 0.60, green: 0.57, blue: 0.50))
                        Rectangle()
                            .fill(Color(red: 0.86, green: 0.73, blue: 0.47).opacity(0.30))
                            .frame(width: 40, height: 1)
                    }
                    .padding(.top, 18)
                    .opacity(st.enterA * st.textA)
                    .offset(y: st.enterY)
                }

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if st.tapped && st.t > msMotion && st.t < 1526.0 {
                let blockA = min(1, max(0, 1.0 - max(0, st.t - 1346.0) / 180.0))
                ZStack {
                    RoundedRectangle(cornerRadius: st.rPt, style: .continuous)
                        .fill(d.accent.opacity(max(0, 1.0 - st.glassMix)))
                    RoundedRectangle(cornerRadius: st.rPt, style: .continuous)
                        .fill(LinearGradient(
                            colors: [Color.white.opacity(0.22 * st.glassMix), Color.white.opacity(0.14 * st.glassMix)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                    RoundedRectangle(cornerRadius: st.rPt, style: .continuous)
                        .fill(RadialGradient(colors: [.white.opacity(d.dark ? 0.052 : 0.52), .clear],
                                             center: UnitPoint(x: 0.12, y: -0.08),
                                             startRadius: 0, endRadius: max(1, st.wPt * 1.1)))
                    RoundedRectangle(cornerRadius: st.rPt, style: .continuous)
                        .strokeBorder(d.cardLine, lineWidth: 1)
                }
                .frame(width: max(1, st.wPt), height: max(1, st.hPt))
                .position(x: st.leftPt + st.wPt / 2.0, y: st.topPt + st.hPt / 2.0)
                .opacity(blockA)
                .allowsHitTesting(false)
            }

            if st.tapped && st.t >= 860.0 && st.t <= 1600 {
                seedOrbView(st: st)
            }
        }
        .onChange(of: Int(st.t / 16.0)) { _ in
            guard st.tapped else { return }
            if st.t >= 1346.0 && !didRevealCard {
                didRevealCard = true
                session.cardReveal = true
            }
            if st.t >= 1420 && !session.seedHandoff { session.seedHandoff = true }
            if st.t >= tEnd && !didFinish {
                didFinish = true
                session.finishSplash()
            }
        }
    }

    @ViewBuilder
    private func seedOrbView(st: SplashFrame) -> some View {
        let p = min(1, max(0, (st.t - 860.0) / msSeed))
        let card = CGRect(x: st.cardX, y: st.cardY, width: st.cardW, height: st.cardH)
        let frame = AskLayout.flyingButton(card: card, measured: sendRect,
                                           progress: xlrCubicBezier(0.62, 0.02, 0.28, 1, p))
        let opacity = ReadingMotion.seedOpacity(ms: st.t)
        CastButton(ink: d.ink, arrow: d.bg, ready: false, action: {})
            .frame(width: frame.width, height: frame.height)
            .shadow(color: .black.opacity(0.16 * (1 - p)), radius: 5, y: 2)
            .position(x: frame.midX, y: frame.midY)
            .opacity(opacity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func triggerEnter() {
        guard tapTime == nil, !didFinish else { return }
        xlrHaptic(.light)
        if reduced {
            didFinish = true
            withAnimation(.easeOut(duration: 0.18)) { session.finishSplash() }
        } else {
            session.splashExiting = true
            tapTime = Date()
        }
    }
}

// MARK: - 起卦四拍仪式动画（1:1 复刻 CastFx.kt：念起 → 气动 → 成象 → 落卦）

struct CastFxOverlayView: View {
    let d: SkinDef
    let fromPoint: CGPoint
    let onFireCast: () -> Void
    let onComplete: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var startTime = CACurrentMediaTime()
    @State private var playback = CastPlayback()

    private func advance(_ beat: CastBeat) {
        let action = playback.advance(to: beat)
        if action.fire { onFireCast() }
        if action.complete { onComplete() }
    }

    private func kf(_ t: Double, _ times: [Double], _ values: [Double], ease: (Double) -> Double = kFxEase) -> Double {
        if t <= times[0] { return values[0] }
        for i in 1..<times.count {
            if t <= times[i] {
                let span = times[i] - times[i - 1]
                let p = span <= 0 ? 1.0 : min(1, max(0, (t - times[i - 1]) / span))
                let e = ease(p)
                return values[i - 1] + (values[i] - values[i - 1]) * e
            }
        }
        return values.last ?? 0
    }

    var body: some View {
        GeometryReader { geo in
            let w = Double(geo.size.width)
            let h = Double(geo.size.height)
            let fx = fromPoint.x > 1 ? Double(fromPoint.x) : (w - 48)
            let fy = fromPoint.y > 1 ? Double(fromPoint.y) : (h - 110)
            let tx = w / 2.0
            let ty = 720.0 / Double(UIScreen.main.scale)

            TimelineView(.animation(paused: reduceMotion || scenePhase != .active)) { _ in
                let t = max(0, (CACurrentMediaTime() - startTime) * 1000.0)

                let veil: Double = {
                    if t < 500 { return kEaseOut(min(1, max(0, t / 500.0))) }
                    if t < 2450 { return 1.0 }
                    return 1.0 - kEaseOut(min(1, max(0, (t - 2450.0) / 500.0)))
                }()

                ZStack {
                    d.bg.opacity(veil).ignoresSafeArea()

                    Canvas { ctx, _ in
                        if reduceMotion { return }
                        // ① 按钮处三圈涟漪：0 / 110 / 220，各 800ms
                        let r1s = [28.0, 42.0, 58.0]
                        for i in 0..<3 {
                            let p = (t - Double(i) * 110.0) / 800.0
                            if p >= 0 && p <= 1 {
                                let e = kEaseOut(p)
                                let r = r1s[i] * (0.5 + 0.72 * e)
                                let a = min(1, max(0, 0.9 * (1 - e))) * 0.42
                                let rect = CGRect(x: fx - r, y: fy - r, width: r * 2, height: r * 2)
                                ctx.stroke(Path(ellipseIn: rect), with: .color(d.accent.opacity(a)), lineWidth: 1.5)
                            }
                        }

                        // ② 起飞球：400 起，2050ms
                        let op = (t - Double(CastBeat.lift.rawValue)) / 2050.0
                        if op >= 0 && op <= 1 {
                            let scale = kf(op, [0, 0.07, 0.40, 0.56, 0.74, 0.88, 1], [0.35, 1, 2.6, 3.9, 3.2, 3.9, 5.4])
                            let alpha = kf(op, [0, 0.07, 0.40, 0.56, 0.74, 0.88, 1], [0, 0.98, 0.98, 0.96, 0.85, 0.42, 0])
                            let move  = kf(op, [0, 0.07, 0.40, 1], [0, 0, 1, 1])
                            let cx = fx + (tx - fx) * move
                            let cy = fy + (ty - fy) * move
                            let r = 11.0 * scale
                            let rect = CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)
                            ctx.fill(Path(ellipseIn: rect), with: .color(d.accent.opacity(min(1, max(0, alpha)))))
                        }

                        // ③ 中央三环：1400 / 1540 / 1680，各 1000ms
                        let r3s = [84.0, 116.0, 150.0]
                        for i in 0..<3 {
                            let p = (t - (Double(CastBeat.ripple.rawValue) + Double(i) * 140.0)) / 1000.0
                            if p >= 0 && p <= 1 {
                                let e = kEaseOut(p)
                                let r = r3s[i] * (0.3 + 0.7 * e)
                                let a = p < 0.16
                                    ? 0.5 * kEaseOut(p / 0.16)
                                    : 0.5 * (1.0 - kEaseOut(min(1, max(0, (p - 0.16) / 0.84))))
                                let rect = CGRect(x: tx - r, y: ty - r, width: r * 2, height: r * 2)
                                ctx.stroke(Path(ellipseIn: rect), with: .color(d.accent.opacity(min(1, max(0, a * 0.93)))), lineWidth: 1)
                            }
                        }

                        // ④ 中央折射圆：1420，1100ms
                        let p4 = (t - 1420.0) / 1100.0
                        if p4 >= 0 && p4 <= 1 {
                            let scale = kf(p4, [0, 0.28, 0.70, 1], [0.74, 0.82, 0.9, 0.98], ease: kEaseOut)
                            let a = kf(p4, [0, 0.28, 0.70, 1], [0, 0.85, 0.7, 0], ease: kEaseOut)
                            let r = 43.0 * scale
                            let rect = CGRect(x: tx - r, y: ty - r, width: r * 2, height: r * 2)
                            ctx.fill(Path(ellipseIn: rect), with: .color(Color.white.opacity(min(1, max(0, a * 0.55)))))
                        }

                        // ⑤ 六神六点：1900 + 90i，各 1250ms，沿 60° 散出
                        for i in 0..<6 {
                            let p = (t - (1900.0 + Double(i) * 90.0)) / 1250.0
                            if p >= 0 && p <= 1 {
                                let dist = kf(p, [0, 0.20, 0.58, 1], [-16, -92, -112, -176])
                                let scale = kf(p, [0, 0.20, 0.58, 1], [0.4, 1, 1, 0.85])
                                let a = kf(p, [0, 0.20, 0.58, 1], [0, 0.9, 0.8, 0])
                                let ang = Double(i) * 60.0 * Double.pi / 180.0
                                let x = -dist
                                let cx = tx + x * sin(ang)
                                let cy = ty - x * cos(ang)
                                let r = 3.0 * scale
                                let rect = CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)
                                ctx.fill(Path(ellipseIn: rect), with: .color(d.accent.opacity(min(1, max(0, a * 0.8)))))
                            }
                        }
                    }
                }
                .onChange(of: CastBeat.at(t)) { beat in
                    switch beat {
                    case .lift:
                        xlrHaptic(.light)
                    case .ripple:
                        xlrHaptic(.light)
                        TouchFeedback.prepare(.medium)
                    case .land:
                        xlrHaptic(.medium)
                    default:
                        break
                    }
                    advance(beat)
                }
            }
        }
        .ignoresSafeArea()
        .onAppear {
            if reduceMotion { advance(.finish) }
            else { TouchFeedback.prepare(.light) }
        }
        .onChange(of: reduceMotion) { enabled in
            if enabled { advance(.finish) }
        }
    }
}

// MARK: - 首次引导浮层

struct GuideOverlayView: View {
    @ObservedObject var session: AppSession
    let d: SkinDef
    @State private var index: Int

    init(session: AppSession, d: SkinDef) {
        self.session = session
        self.d = d
        _index = State(initialValue: session.guideStart)
    }

    @State private var zoom = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var direction: CGFloat = 1

    private var step: HelpContent.Step { HelpContent.steps[index] }
    private var last: Bool { index == HelpContent.steps.count - 1 }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                d.bg.onTapGesture { close("skip") }
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("\(index + 1) / \(HelpContent.steps.count)").font(.system(size: 11)).kerning(1.8)
                        Spacer()
                        Button { close("skip") } label: {
                            Text("跳过").font(.system(size: 12)).kerning(1.2)
                                .padding(.horizontal, 8).padding(.vertical, 5)
                        }
                    }.foregroundColor(d.dim2)
                    Text(step.title).font(.system(size: 19, weight: .semibold, design: .serif))
                        .kerning(1.5).foregroundColor(d.ink).padding(.top, 8).padding(.bottom, 10)
                        .id(index)
                        .transition(reduced ? .opacity : .opacity.combined(with: .offset(x: direction * 30)))
                    // 先由内容决定卡片高度。短页直接显示，长页才在标题和按钮之间滚动。
                    guideBody(maxHeight: max(80, geo.size.height - 232))
                        .id(index)
                        .transition(reduced ? .opacity : .opacity.combined(with: .offset(x: direction * 30)))
                    HStack(spacing: 12) {
                        if index > 0 {
                            guideButton("上一步", primary: false) { move(-1) }
                        }
                        guideButton(step.configure ? "去配置" : last ? "开始问卦" : "下一步", primary: true) {
                            if step.configure {
                                session.revealModelKey = true
                                session.showSettings = true
                                close("done")
                            } else if last { close("done") }
                            else { move(1) }
                        }
                    }.padding(.top, 14)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 16)
                .background(RoundedRectangle(cornerRadius: 18).fill(d.dark ? d.surface : Color.white))
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(d.line))
                .padding(.horizontal, 16).padding(.vertical, 22)
                if zoom, let img = step.image {
                    ZStack {
                        Color.black.opacity(0.92)
                        artwork(img).frame(maxHeight: geo.size.height * 0.86)
                    }
                    .onTapGesture { withAnimation(.easeOut(duration: 0.20)) { zoom = false } }
                    .transition(.opacity)
                }
            }
        }
    }

    @ViewBuilder private func guideBody(maxHeight: CGFloat) -> some View {
        if #available(iOS 16.0, *) {
            ViewThatFits(in: .vertical) {
                contents.fixedSize(horizontal: false, vertical: true)
                ScrollView(showsIndicators: false) { contents }
            }
            .frame(maxHeight: maxHeight)
        } else {
            // iOS 15 没有 ViewThatFits。让等宽的隐藏内容提供理想高度，滚动区只占可用空间。
            contents.fixedSize(horizontal: false, vertical: true)
                .frame(maxHeight: maxHeight, alignment: .top)
                .hidden().accessibilityHidden(true)
                .overlay(ScrollView(showsIndicators: false) { contents })
        }
    }

    private var contents: some View {
        VStack(alignment: .leading, spacing: 6) {
            let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
            let body = (try? AttributedString(markdown: step.body, options: options)) ?? AttributedString(step.body)
            Text(body).font(.system(size: 13.5)).foregroundColor(d.dim).lineSpacing(11)
                .fixedSize(horizontal: false, vertical: true).padding(.vertical, 5)
                .accessibilityIdentifier("guide.body")
            if let link = step.link, let url = URL(string: link) {
                Link(destination: url) {
                    HStack(spacing: 0) {
                        Text("页面地址：").foregroundColor(d.dim2)
                        Text(link.replacingOccurrences(of: "https://", with: "")).bold().foregroundColor(d.accent)
                    }.font(.system(size: 11.5)).frame(height: 40)
                }
            }
            if let img = step.image {
                Button { withAnimation(.easeOut(duration: 0.2)) { zoom = true } } label: {
                    artwork(img).frame(maxWidth: .infinity).frame(height: 210)
                }.accessibilityLabel("放大智谱开放平台截图")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func artwork(_ name: String) -> some View {
        BundleArtwork.image(name, in: "common/guide", type: "webp").scaledToFit()
    }

    private func guideButton(_ title: String, primary: Bool, action: @escaping () -> Void) -> some View {
        Button { xlrHaptic(); action() } label: {
            Text(title).font(.system(size: 13.5, weight: .semibold)).kerning(0.6)
                .foregroundColor(primary ? d.onAccent : d.ink)
                .frame(maxWidth: .infinity).frame(height: 44)
                .background(RoundedRectangle(cornerRadius: 11).fill(primary ? d.accent : Color.clear))
                .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(primary ? d.accent : d.line))
        }
    }

    private func move(_ delta: Int) {
        direction = CGFloat(delta)
        withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.26)) { index += delta }
    }

    private func close(_ value: String) {
        KVStore.put("xlr-onboarded-2", value)
        if last { session.showSettings = false }
        session.guideStart = 0
        withAnimation(.easeOut(duration: 0.22)) { session.showGuide = false }
        session.pushTopBar()
    }
}
