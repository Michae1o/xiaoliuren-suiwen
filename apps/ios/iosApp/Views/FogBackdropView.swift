import SwiftUI
import QuartzCore

struct FogBackdropView: View {
    @ObservedObject var skin: SkinStore
    var suspended: Bool
    let preview: Bool
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var shown: Int
    @State private var opacity = 1.0
    private struct Transition: Equatable { let level: Int; let reduced: Bool }

    init(skin: SkinStore, suspended: Bool, preview: Bool = false) {
        self.preview = preview
        self.skin = skin
        self.suspended = suspended
        _shown = State(initialValue: skin.fogLevel)
    }

    var body: some View {
        let moving = shown > 0 && !reduced && !skin.isFogFrozen(shown) && !suspended && scenePhase == .active
        ZStack {
            skin.def.bg
            Group {
                if shown == 2 && XLRRealtimeFog.available {
                    RealtimeFogRepresentable(skinKey: skin.cur, moving: moving, preview: preview)
                } else {
                    TextureFog(key: skin.cur, level: shown, moving: moving, preview: preview)
                        .id("\(skin.cur)-\(shown)")
                }
            }
            .opacity(opacity)
            if skin.cur == "xuan" {
                FogImage(name: "xuan-cinnabar")
                PaperGrain(ink: skin.def.ink)
            }
        }
        .clipped()
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .task(id: Transition(level: skin.fogLevel, reduced: reduced)) {
            let next = skin.fogLevel
            if reduced {
                shown = next
                opacity = 1
                return
            }
            if next != shown {
                withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.16)) { opacity = 0 }
                do { try await Task.sleep(nanoseconds: 160_000_000) } catch { return }
                shown = next
            }
            withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.36)) { opacity = 1 }
        }
    }
}

private struct RealtimeFogRepresentable: UIViewRepresentable {
    let skinKey: String
    let moving: Bool
    let preview: Bool

    func makeUIView(context: Context) -> XLRRealtimeFog {
        let view = XLRRealtimeFog(frame: UIScreen.main.bounds)
        view.isUserInteractionEnabled = false
        view.isPreview = preview
        return view
    }

    func updateUIView(_ view: XLRRealtimeFog, context: Context) {
        view.configure(withSkin: skinKey, moving: moving)
    }
}

struct FogImage: View {
    let name: String
    var body: some View {
        BundleArtwork.image(name, in: "common/fog")
    }
}

// FogBackdrop.kt 的原纹理，按点而非像素位移。只在相位推进时刷新纹理层。
private struct TextureFog: View {
    let key: String
    let level: Int
    let moving: Bool
    let preview: Bool
    @State private var phase = 0.0
    @State private var started: TimeInterval?

    private var folded: Bool { key == "dh" && level == 1 }
    private var original: Bool { key == "mg" || (key == "dh" && !folded) }
    private var period: Double { original ? 90 : folded ? 180 : 210 }
    private var storageKey: String { "K_FOG_PHASE_\(key)" }

    private func currentPosition() -> Double {
        let elapsed = started.map { max(0, CACurrentMediaTime() - $0) } ?? 0
        return (phase + elapsed / period).truncatingRemainder(dividingBy: 1)
    }

    private func pause() {
        guard level > 0, started != nil else { return }
        phase = currentPosition()
        started = nil
        if !preview { KVStore.put(storageKey, String(phase)) }
    }

    private func layers(at position: Double) -> some View {
        let sec = position * (original ? 90 : 180)
        return ZStack {
            ForEach(FogCloud.clouds[key] ?? [], id: \.name) { cloud in
                ForEach(0..<(original ? 2 : 3), id: \.self) { index in
                    cloud.layer(index, sec: sec, original: original, folded: folded)
                }
            }
        }
    }

    var body: some View {
        ZStack {
            if started == nil {
                layers(at: phase)
            } else {
                TimelineView(.animation(minimumInterval: 0.033)) { _ in
                    layers(at: currentPosition())
                }
            }
        }
        .onAppear {
            if level > 0, let value = Double(KVStore.get(storageKey) ?? ""), value.isFinite {
                phase = min(1, max(0, value))
            }
            if moving { started = CACurrentMediaTime() }
        }
        .onChange(of: moving) { on in
            if on { started = CACurrentMediaTime() } else { pause() }
        }
        .onDisappear { pause() }
    }
}

// 主题页使用各自的原始雾纹，静态缩放到卡片内，不启动额外的动画或 Metal 视图。
struct ThemeMist: View {
    let skin: SkinDef

    var body: some View {
        ZStack {
            skin.bg
            ForEach(FogCloud.clouds[skin.key] ?? [], id: \.name) { cloud in
                FogImage(name: cloud.name + "-flow")
                    .opacity(skin.key == "dh" ? 0.64 : 1)
            }
            if skin.key == "xuan" { FogImage(name: "xuan-cinnabar") }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

private struct FogCloud {
    let name: String
    let seed, dx, dy, spread: Double

    init(_ name: String, _ seed: Double, _ dx: Double, _ dy: Double, _ spread: Double) {
        self.name = name
        self.seed = seed
        self.dx = dx
        self.dy = dy
        self.spread = spread
    }

    static let clouds: [String: [FogCloud]] = [
        "glass": [.init("pink", 0, 74, -54, 0.15), .init("blue", 1.9, -80, 69, 0.17), .init("violet", 3.7, 59, -74, 0.13)],
        "bw": [.init("bw-ink", 0.6, 54, -45, 0.11), .init("bw-light", 2.6, -59, 50, 0.11)],
        "hei": [.init("hei-light", 1.2, 54, -50, 0.11), .init("hei-ink", 3.2, -59, 45, 0.12)],
        "xuan": [.init("xuan-warm", 1.5, 40, -35, 0.08)],
        "qing": [.init("qing-jade", 0.3, 64, -54, 0.13), .init("qing-blue", 2.1, -59, 64, 0.12)],
        "dou": [.init("dou-rose", 0.9, 59, -50, 0.12), .init("dou-mauve", 2.9, -54, 59, 0.13)],
        "dh": [.init("dh-ochre", 0.4, 54, -45, 0.12), .init("dh-mineral", 2.4, -59, 50, 0.13), .init("dh-azurite", 4.2, 45, -54, 0.11)],
        "mg": [.init("mg-gold", 1.1, 50, -40, 0.12), .init("mg-blue", 3.4, -59, 50, 0.13), .init("mg-ember", 5.1, 45, -50, 0.11)]
    ]

    func layer(_ i: Int, sec: Double, original: Bool, folded: Bool) -> some View {
        let fast = [1.0, 2.0, 0.5][i]
        let amp = original ? [1.0, 0.55][i] : [0.48, 0.20, 0.18][i]
        let ph = seed + Double(i) * 7.13
        func wave(_ period: Double, _ shift: Double) -> Double {
            sin(2 * .pi * sec * fast / period + ph + shift)
        }
        let kx = original ? amp : (i == 2 ? (folded ? -1.6 : -2.0) : (folded ? 1.45 : 1.85))
        let ky = original ? amp : (i == 1 ? (folded ? -1.4 : -1.8) : (folded ? 1.25 : 1.65))
        let x = dx * kx * (0.62 * wave(9, 0) + 0.38 * wave(15, 1.7))
        let y = dy * ky * (0.66 * wave(10, 3.1) + 0.34 * wave(18, 5.3))
        let alpha = amp * (1 - (original ? 0.45 : 0.35) * (0.5 - 0.5 * wave(6, 2.2)))
        let sx = 1.02 + spread * 2.6 * (0.5 + 0.5 * wave(10, 6.1))
        let sy = 1.00 + spread * 1.6 * (0.5 + 0.5 * wave(18, 8.4))
        let suffix = original ? "" : i == 1 ? "-wisp" : "-flow"
        return FogImage(name: name + suffix)
            .scaleEffect(x: sx, y: sy)
            .rotationEffect(.degrees(original ? 0 : 7 * wave(30, 1.4)))
            .offset(x: x, y: y)
            .opacity(alpha)
    }
}

// 宣纸帘纹与短纤维使用原版固定种子，切换皮肤、冻结雾气时不闪动。
private struct PaperGrain: View {
    let ink: Color

    var body: some View {
        Canvas { context, size in
            var seed: UInt64 = 0x5DEECE66D
            func rnd() -> CGFloat {
                seed = (seed &* 6364136223846793005 &+ 1442695040888963407) & 0x7FFFFFFFFFFFFFFF
                return CGFloat(seed >> 32) / 2147483648
            }
            func line(_ start: CGPoint, _ end: CGPoint, _ color: Color, _ width: CGFloat) {
                var p = Path()
                p.move(to: start)
                p.addLine(to: end)
                context.stroke(p, with: .color(color), lineWidth: width)
            }
            let w = size.width, h = size.height
            func count(_ area: CGFloat, _ low: Int, _ high: Int) -> Int {
                min(high, max(low, Int(w * h / area)))
            }
            var y = rnd() * 10
            while y < h {
                var x = -rnd() * 45
                while x < w {
                    let len = 14 + rnd() * 40
                    let yy = y + (rnd() - 0.5) * 1.2
                    let color = ink.opacity(0.007 + rnd() * 0.006)
                    line(.init(x: x, y: yy), .init(x: x + len, y: yy + (rnd() - 0.5) * 0.3), color, 0.24)
                    x += len + 5 + rnd() * 19
                }
                y += 9 + rnd() * 3
            }
            for _ in 0..<count(640, 150, 850) {
                let x = rnd() * w, y = rnd() * h, len = 2 + rnd() * 11, rise = (rnd() - 0.5) * 5
                let mid = CGPoint(x: x + len * 0.48, y: y + rise * 0.35 + rnd() - 0.5)
                let alpha = 0.022 + rnd() * 0.024, width = 0.20 + rnd() * 0.16
                line(.init(x: x, y: y), mid, ink.opacity(alpha), width)
                line(mid, .init(x: x + len, y: y + rise), ink.opacity(alpha * 0.65), width * 0.75)
            }
            for pale in [false, true] {
                let total = pale ? count(320, 300, 1800) : count(185, 500, 2600)
                for _ in 0..<total {
                    let color = pale ? Color.white.opacity(0.16 + rnd() * 0.18) : ink.opacity(0.024 + rnd() * 0.030)
                    let r = pale ? 0.20 + rnd() * 0.28 : 0.16 + rnd() * 0.25
                    let rect = CGRect(x: rnd() * w - r, y: rnd() * h - r, width: r * 2, height: r * 2)
                    context.fill(Path(ellipseIn: rect), with: .color(color))
                }
            }
            for _ in 0..<count(1600, 80, 350) {
                let x = rnd() * w, y = rnd() * h
                let color = Color.white.opacity(0.06 + rnd() * 0.04)
                line(.init(x: x, y: y), .init(x: x + 2 + rnd() * 7, y: y + (rnd() - 0.5) * 2), color, 0.20 + rnd() * 0.16)
            }
        }
    }
}
