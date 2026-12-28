import SwiftUI
import UIKit

/// 叁页有两个滚动范围。正文由 UITextView 独立滚动，追问和断卦依据随外层页面滚动。
struct JiePageView: View {
    @Environment(\.readingLayout) private var layout
    @ObservedObject var session: AppSession
    @ObservedObject var output: ReadingOutput
    @ObservedObject var skin: SkinStore
    let keyboard: CGFloat
    let visible: Bool
    @Environment(\.scenePhase) private var phase
    private var active: Bool { visible && phase == .active }
    @State private var recapHeight: CGFloat = 99
    @State private var footerHeight: CGFloat = 98
    @FocusState private var editing: Bool

    private var d: SkinDef { skin.def }
    private var shown: String { output.modelText.isEmpty ? session.quickText : output.modelText }
    private var waiting: Bool { session.modelBusy && output.modelText.isEmpty }
    private var streamingGold: Bool { session.readingPhase.goldSince != nil && !waiting }

    var body: some View {
        if let ctx = session.currentCtx, let cast = session.currentCast {
            GeometryReader { geo in
                let cap = layout.bodyHeight(height: geo.size.height, recap: recapHeight,
                                            footer: footerHeight)
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 20) {
                            reading(ctx, cast, cap: cap)
                            if session.modelDone {
                                FollowPane(session: session, output: output, active: active, d: d, editing: $editing)
                                    .id("follow")
                                    .transition(.opacity.combined(with: .offset(y: 10)))
                            }
                            EvidenceCard(blocks: session.currentBlocks.filter { $0.n != "I" }, d: d)
                                .padding(.bottom, 16)
                        }
                        .animation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.32), value: session.modelDone)
                        .background(Color.clear.contentShape(Rectangle()).onTapGesture { editing = false })
                    }
                    .padding(.horizontal, layout.side)
                    .padding(.top, layout.pageTop)
                    .padding(.bottom, editing ? max(36, keyboard + 12) : 36)
                    .onChange(of: keyboard) { height in
                        if editing && height > 0 {
                            DispatchQueue.main.async {
                                withAnimation(.easeOut(duration: 0.22)) { proxy.scrollTo("follow", anchor: .bottom) }
                            }
                        }
                    }
                    .onChange(of: output.followItems.count) { _ in
                        withAnimation { proxy.scrollTo("follow", anchor: .bottom) }
                    }
                }
            }
        } else {
            NoGuaHint(d: d) { session.goPage(0) }
        }
    }

    private func reading(_ ctx: JudgeContext, _ cast: CastResult, cap: CGFloat) -> some View {
        VStack(spacing: 0) {
            recap(ctx, cast).measuringHeight($recapHeight)
            VStack(spacing: 0) {
                if waiting {
                    SolvingWait(d: d, active: active, golden: session.readingPhase.goldSince != nil,
                                onNextPhrase: session.nextReadingPhrase)
                } else {
                    DocBlocksView(m: session.ask, raw: shown, bigFirst: output.modelText.isEmpty,
                                  heightLimit: cap,
                                  selectionActive: active && session.page == 2,
                                  streaming: session.modelBusy)
                        .id(output.modelText.isEmpty)
                }
            }
            .background {
                // 首段断辞替换等待文案时保留同一层金光，直到整个请求收尾。
                if let since = session.readingPhase.goldSince {
                    ReadingGlow(since: since)
                }
            }
            footer.measuringHeight($footerHeight)
        }
        .readingPlate(d)
    }

    private func recap(_ ctx: JudgeContext, _ cast: CastResult) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Text("所问").font(.system(size: 11)).tracking(1.54).foregroundColor(d.dim2)
                    .fixedSize().padding(.trailing, 10)
                Text(ctx.q).font(.system(size: 13.5, weight: .medium))
                    .lineSpacing(7.5).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    xlrHaptic()
                    session.copyReading(ctx, cast, text: shown)
                } label: {
                    CopyGlyph().stroke(d.dim2, lineWidth: 13 * 1.7 / 24)
                        .frame(width: 13, height: 13)
                        .frame(width: 28, height: 28).contentShape(Rectangle())
                }
                .buttonStyle(ReadingPress(scale: 0.92)).accessibilityLabel("复制这一卦")
            }
            HStack(spacing: 6) {
                Text("卦").font(.system(size: 10.5)).tracking(1.47).foregroundColor(d.dim2)
                Text(cast.g.joined(separator: " · ")).kerning(0.9).padding(.trailing, 14)
                Text("时").font(.system(size: 10.5)).tracking(1.47).foregroundColor(d.dim2)
                Text(cast.ziName + "时").kerning(0.9)
            }
            .font(.system(size: 15, design: .serif))
            .lineLimit(1).minimumScaleFactor(0.75)
            .frame(height: 27.8)
            .padding(.top, 12)
            .padding(.bottom, 16)
            Rectangle().fill(d.line).frame(height: 1)
        }
        .foregroundColor(d.ink)
        .padding(.horizontal, 16)
        .padding(.top, 14)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            LiquidGlassContainer(spacing: 8) {
                HStack(spacing: 10) {
                    action("新开一卦", primary: false) { session.resetToAsk() }
                    if !session.modelDone {
                        action(session.modelBusy ? "解卦中…" : (session.readingPending ? "查询结果" : "让模型解卦"), primary: true) {
                            session.startModelDecode()
                        }.disabled(session.modelBusy)
                    }
                }
            }
            if !session.modelError.isEmpty {
                Text(session.modelError).font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(d.accent).lineSpacing(6).fixedSize(horizontal: false, vertical: true)
            } else {
                Text(status).font(.system(size: 11.5))
                    .foregroundColor(streamingGold ? SkinDef.hex(d.dark ? 0xC8A04A : 0x9F711E) : d.dim2)
                    .lineSpacing(7).fixedSize(horizontal: false, vertical: true).frame(minHeight: 21)
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 10)
        .padding(.bottom, 16)
    }

    private var status: String {
        if waiting { return "模型推演中 · 请稍候" }
        if streamingGold { return "灵光一现 · 气机正合" }
        if output.modelText.isEmpty { return "本机速断 · 未用模型" }
        return session.modelStatus.isEmpty ? "模型推演中" : session.modelStatus
    }

    private func action(_ title: String, primary: Bool, run: @escaping () -> Void) -> some View {
        SizedGlassButton(label: .text(title, 14), foreground: d.ink, inset: 8, radius: 12) {
            xlrHaptic()
            run()
        }
        .fillingRow(height: 43)
    }
}

private struct CopyGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let s = rect.width / 24
        var p = Path(roundedRect: CGRect(x: 9*s, y: 9*s, width: 11*s, height: 11*s), cornerRadius: 2*s)
        p.move(to: .init(x: 5*s, y: 15*s))
        p.addLine(to: .init(x: 5*s, y: 7*s))
        p.addQuadCurve(to: .init(x: 7*s, y: 5*s), control: .init(x: 5*s, y: 5*s))
        p.addLine(to: .init(x: 15*s, y: 5*s))
        return p
    }
}

private struct ReadingHeight: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

extension View {
    func measuringHeight(_ height: Binding<CGFloat>) -> some View {
        background(GeometryReader { geo in
            Color.clear.preference(key: ReadingHeight.self, value: geo.size.height)
        })
        .onPreferenceChange(ReadingHeight.self) { new in
            if new > 0, abs(height.wrappedValue - new) > 0.5 { height.wrappedValue = new }
        }
    }
}

private struct EvidenceCard: View {
    let blocks: [JudgeBlock]
    let d: SkinDef
    @State private var open = false
    @State private var expanded = Set<String>()

    var body: some View {
        VStack(spacing: 0) {
            Button {
                xlrHaptic()
                withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: open ? 0.22 : 0.28)) {
                    open.toggle()
                }
            } label: {
                HStack(spacing: 0) {
                    Text("▶").font(.system(size: 11)).rotationEffect(.degrees(open ? 90 : 0))
                    Text("断卦依据").font(.system(size: 14, weight: .medium))
                        .foregroundColor(d.ink).padding(.leading, 14)
                    Text("\(blocks.count) 组").padding(.leading, 13)
                    Spacer()
                    Text(open ? "收起" : "点开看")
                }
                .font(.system(size: 11.5))
                .padding(.horizontal, 18).frame(height: 56).contentShape(Rectangle())
            }
            .buttonStyle(ReadingPress(scale: 0.985)).accessibilityIdentifier("reading.evidence")
            VStack(spacing: 0) {
                if open {
                    ForEach(blocks) { block in group(block) }
                }
            }
            .padding(.horizontal, 10).padding(.bottom, open ? 6 : 0)
            .clipped()
        }
        .foregroundColor(d.dim2)
        .readingPlate(d, radius: 16)
    }

    private func group(_ b: JudgeBlock) -> some View {
        let visible = expanded.contains(b.n)
        return VStack(spacing: 0) {
            Button {
                withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: visible ? 0.18 : 0.22)) {
                    if visible { expanded.remove(b.n) } else { expanded.insert(b.n) }
                }
            } label: {
                HStack(spacing: 0) {
                    Text(b.n).font(.system(size: 11)).frame(width: 18, alignment: .leading)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(b.t).font(.system(size: 12.5, weight: .medium))
                            .foregroundColor(b.disabled ? d.dim2 : d.ink).frame(minHeight: 19)
                        if !b.d.isEmpty { Text(b.d).frame(minHeight: 16) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if b.disabled { Text("未开放") }
                    else { Text("\(b.items.count) 条").padding(.trailing, 6); Text(visible ? "▾" : "▸") }
                }
                .padding(.horizontal, 10).padding(.vertical, 9).contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(b.disabled)
            VStack(spacing: 0) {
                if visible {
                    ForEach(b.items) { item in
                        HStack(alignment: .top, spacing: 0) {
                            Text(item.lb).lineSpacing(5).frame(width: 58, alignment: .leading)
                            Text(item.tx.replacingOccurrences(of: "**", with: ""))
                                .font(.system(size: 11)).lineSpacing(5).foregroundColor(d.dim)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .fixedSize(horizontal: false, vertical: true).padding(.bottom, 8)
                    }
                }
            }
            .padding(.leading, 28).padding(.trailing, 10).padding(.bottom, visible ? 10 : 0)
            .clipped()
            Rectangle().fill(d.veil(0.16)).frame(height: 1).padding(.leading, 10)
        }.font(.system(size: 10.5))
    }
}

private struct FollowPane: View {
    @ObservedObject var session: AppSession
    @ObservedObject var output: ReadingOutput
    let active: Bool
    let d: SkinDef
    let editing: FocusState<Bool>.Binding

    private var hasTop: Bool {
        !output.followItems.isEmpty || session.suggesting || !session.followSuggestions.isEmpty
    }
    private var ready: Bool { !output.followInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !output.followItems.isEmpty {
                ForEach(Array(output.followItems.enumerated()), id: \.offset) { idx, item in
                    if idx > 0 { Rectangle().fill(d.line).frame(height: 0.6).padding(.vertical, 8) }
                    HStack(alignment: .top, spacing: 7) {
                        Text("问").font(.system(size: 11, weight: .semibold)).foregroundColor(d.accent)
                        Text(item.q).font(.system(size: 13.5, weight: .medium)).lineSpacing(4)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 11).padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 12).fill(d.ink.opacity(d.dark ? 0.08 : 0.042)))
                    .padding(.bottom, 8)
                    if item.a.isEmpty {
                        FollowWait(d: d, active: active).padding(4)
                    } else {
                        SelectableBodyText(item.a, size: 13.5, color: d.ink, spacing: 7, boldRuns: true,
                                           active: active && session.page == 2)
                    }
                }
                Spacer().frame(height: 12)
            } else if session.suggesting {
                WaveLabel(text: "正在结合本卦推敲追问思路", d: d, active: active).padding(.bottom, 9)
            } else if !session.followSuggestions.isEmpty {
                suggestions.padding(.bottom, 10)
            }
            if hasTop {
                Rectangle().fill(d.line.opacity(0.55)).frame(height: 0.6)
                    .padding(.trailing, 6).padding(.bottom, 6)
            }
            HStack(spacing: 10) {
                ZStack(alignment: .leading) {
                    if output.followInput.isEmpty {
                        Text("在本卦的基础上接着问…").foregroundColor(d.ink.opacity(0.78)).lineLimit(1)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                    TextField("", text: $output.followInput)
                        .textFieldStyle(.plain)
                        .focused(editing)
                        .submitLabel(.send)
                        .onSubmit { session.sendFollowUp() }
                        .accessibilityLabel("接着问")
                }.font(.system(size: 13.5))
                send
            }.frame(minHeight: 40)
            if !session.followNote.isEmpty {
                Text(session.followNote).font(.system(size: 11.5)).foregroundColor(d.dim2)
                    .padding(.top, 6).padding(.bottom, 3)
            }
        }
        .foregroundColor(d.ink)
        .padding(.leading, 16).padding(.trailing, 10)
        .padding(.top, hasTop ? 12 : 7).padding(.bottom, 7)
        .readingPlate(d)
    }

    private var suggestions: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("顺势追问").font(.system(size: 11)).kerning(0.8)
                .foregroundColor(d.dim2).frame(height: 16).padding(.leading, 2)
            ForEach(session.followSuggestions, id: \.self) { item in
                Button { xlrHaptic(); session.sendFollowUp(item) } label: {
                    HStack(spacing: 8) {
                        Text(item).font(.system(size: 12.5)).lineLimit(1)
                            .foregroundColor(d.ink.opacity(0.88))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "arrow.up.right").font(.system(size: 11)).foregroundColor(d.dim2)
                    }
                    .padding(.horizontal, 11).frame(height: 34)
                    .background(RoundedRectangle(cornerRadius: 10).fill(d.ink.opacity(d.dark ? 0.06 : 0.035)))
                }
                .buttonStyle(ReadingPress(scale: 0.98))
            }
        }
    }

    private var send: some View {
        let active = ready || session.followBusy
        return Button { xlrHaptic(); session.sendFollowUp() } label: {
            ZStack {
                Circle().fill(active ? d.accent : d.ink.opacity(d.dark ? 0.12 : 0.075))
                if session.followBusy {
                    SendPulse(color: d.onAccent, active: self.active)
                } else {
                    Image(systemName: "arrow.up").font(.system(size: 14, weight: .semibold))
                        .foregroundColor(ready ? d.onAccent : d.dim2)
                }
            }.frame(width: 34, height: 34)
        }
        .accessibilityLabel("发送追问")
        .buttonStyle(ReadingPress(scale: 0.9)).disabled(!ready || session.followBusy)
    }
}

private struct SendPulse: View {
    let color: Color
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var value = 0.45

    var body: some View {
        if active && !reduced {
            Circle().fill(color).frame(width: 9, height: 9)
                .scaleEffect(0.75 + 0.35 * value).opacity(value)
                .onAppear {
                    value = 0.45
                    withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.52).repeatForever(autoreverses: true)) {
                        value = 1
                    }
                }
        } else {
            Circle().fill(color).frame(width: 9, height: 9).scaleEffect(1.1)
        }
    }
}

private struct FollowWait: View {
    let d: SkinDef
    let active: Bool
    @State private var index = Int.random(in: 0..<4)
    @State private var visible = true
    private let phrases = ["细参前卦，斟酌断辞", "凝神推演，稍候片刻", "察微观象，正在落笔", "顺势而推，细核脉络"]
    var body: some View {
        WaveLabel(text: phrases[index], d: d, active: active, follow: true)
            .frame(height: 20)
            .opacity(visible ? 1 : 0)
            .task(id: active) {
                visible = true
                guard active else { return }
                do {
                    while !Task.isCancelled {
                        try await Task.sleep(nanoseconds: 2_600_000_000)
                        withAnimation(.xlrIn(0.18)) { visible = false }
                        try await Task.sleep(nanoseconds: 180_000_000)
                        index = (index + 1) % phrases.count
                        withAnimation(.xlrOut(0.26)) { visible = true }
                        try await Task.sleep(nanoseconds: 260_000_000)
                    }
                } catch { return }
            }
    }
}

private struct ReadingGlow: View {
    let since: Date
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var settled = false

    var body: some View {
        let elapsed = max(0, Date().timeIntervalSince(since))
        let duration = ReadingMotion.goldEntrance
        let start = min(1, elapsed / duration)
        GoldMist(progress: reduced || settled ? 1 : start)
            .accessibilityHidden(true)
            .onAppear {
                // 回到页面时从已有进度继续，不再从零闪一次。
                guard !reduced, elapsed < duration else { settled = true; return }
                withAnimation(.linear(duration: duration - elapsed)) { settled = true }
            }
    }
}

private struct GoldMist: View, Animatable {
    var progress: Double
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }
    var body: some View {
        FogImage(name: "xlr-gold-mist")
            .scaleEffect(0.92 + 0.14 * progress)
            .offset(x: -4 + 10 * progress)
            .opacity(ReadingMotion.goldOpacity(progress))
            .allowsHitTesting(false)
    }
}

private struct SolvingWait: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    let d: SkinDef
    let active: Bool
    let golden: Bool
    let onNextPhrase: () -> Void
    @State private var index = Int.random(in: 0..<14)
    @State private var visible = false
    private let normal = ["夜观天象，细参气机", "静心起念，推演六宫", "察体用生克，候时而断", "观象玩辞，细辨吉凶",
                          "拨云见雾，寻迹落宫", "三宫已定，正在细推", "凝神静气，以象观事", "顺时察微，斟酌断辞",
                          "五行流转，静候落子", "起念已成，细察应期", "审时度势，参悟此局", "气机初动，正待落笔",
                          "虚静观复，细核盘象", "执象而推，稍候片刻"]
    private let gold = ["灵光忽现，气机豁然贯通", "心念相感，此局机锋已明", "天机微露，正合此时落笔",
                        "一念通明，象意自此而显", "云开月见，此卦脉络已清", "气机朗照，灵犀一点即通"]

    var body: some View {
        let pool = golden ? gold : normal
        VStack(alignment: .leading, spacing: 8) {
            WaveLabel(text: pool[index % pool.count], d: d, active: active, main: true, golden: golden)
                .frame(height: 25)
            if golden {
                Text("灵光一现 · 气机正合").font(.system(size: 11)).kerning(0.8)
                    .foregroundColor(SkinDef.hex(d.dark ? 0xC8A04A : 0x9F711E, 0.82))
            }
        }
        .opacity(golden || visible || reduced ? 1 : 0)
        .offset(y: golden || visible || reduced ? 0 : 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18).padding(.vertical, 28)
        .task(id: active ? golden : nil) {
            guard active else { visible = true; return }
            do {
                while !Task.isCancelled {
                    withAnimation(.easeOut(duration: 0.20)) { visible = true }
                    try await Task.sleep(nanoseconds: 2_600_000_000)
                    if !golden {
                        withAnimation(.easeIn(duration: 0.18)) { visible = false }
                        try await Task.sleep(nanoseconds: 180_000_000)
                        onNextPhrase()
                    }
                    let count = golden ? gold.count : normal.count
                    index = (index + Int.random(in: 1..<count)) % count
                }
            } catch { return }
        }
    }
}

private struct WaveLabel: View {
    let text: String
    let d: SkinDef
    let active: Bool
    var main = false
    var golden = false
    var follow = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var start = Date()

    var body: some View {
        let dim = main ? d.ink : (follow ? d.dim : d.dim2)
        let base = golden ? SkinDef.hex(d.dark ? 0xC8A04A : 0x9F711E) : dim.opacity(main ? (d.dark ? 0.42 : 0.44) : 0.48)
        let peak = golden ? SkinDef.hex(d.dark ? 0xFFF8DC : 0xF6D98B) : (d.dark ? .white : SkinDef.hex(0xD8D2C6))
        TimelineView(.animation(minimumInterval: 1/30, paused: reduced || !active)) { tick in
            let elapsed = tick.date.timeIntervalSince(start)
            let cycle = main ? 1.39 : (follow ? 2.07 : 2.11)
            let t = elapsed.truncatingRemainder(dividingBy: cycle) / (main ? 1.25 : 1.85)
            let progress = reduced ? 0 : xlrCubicBezier(0.4, 0, 0.2, 1, t)
            let center = -2.2 + progress * (Double(text.count) + 4.4)
            HStack(spacing: main ? 0.9 : (follow ? 0.5 : 0.4)) {
                ForEach(Array(text.enumerated()), id: \.offset) { i, c in
                    let raw = max(0, 1 - abs(Double(i) - center) / 2.6)
                    Text(String(c)).foregroundColor(base)
                        .overlay(Text(String(c)).foregroundColor(peak).opacity(raw * raw * (3 - 2 * raw)))
                }
            }
            .font(.system(size: main ? 15.5 : (follow ? 13 : 11.5), weight: golden ? .medium : .regular))
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(Text(text))
    }
}
