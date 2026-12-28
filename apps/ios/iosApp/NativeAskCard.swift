import SwiftUI
import UIKit

/// 保留测量高度和表单数据。离屏时释放卡内控件，拖回壹页的第一帧恢复。
struct NativeAskCard: View {

    @ObservedObject var m: AskCardModel
    /// 卡当前在不在屏幕上。不在就不许有任何输入框留着焦点。
    var active: Bool = true
    let mounted: Bool

    let showingSplash: Bool
    let onCast: () -> Void
    @State private var fieldH: CGFloat = 60

    var body: some View {
        if mounted { content.transition(.identity) }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            greeting
                .allowsHitTesting(false)
            card.layoutPriority(1)
            if !m.err.isEmpty {
                Text(m.err)
                    .font(.system(size: 11.5))
                    .lineSpacing(6)
                    .foregroundColor(m.accent)
                    .padding(.top, 10)
                    .padding(.horizontal, 4)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /* 问候语：跟卡片同一个 VStack ⇒ 键盘抬起、详情展开都由同一条动画带着走。
       字号/行高/字距照 Kuikly：30 / 42.6 / 2.4，衬线；副句 13.5 / 字距 1.89 / 距上 9。 */
    private var greeting: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(m.greet1)
                .font(.system(size: 30, weight: .medium, design: .serif))
                .kerning(2.4)
                .lineSpacing(max(0, 42.6 - UIFont.systemFont(ofSize: 30).lineHeight))
                .foregroundColor(m.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(m.greet2)
                .font(.system(size: 13.5))
                .kerning(1.89)
                .foregroundColor(m.dim2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 36)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            field
            Spacer().frame(height: 6)
            mainRow
            if m.mode == 2 && !m.moreOpen { numCompact }
            /* 用条件插入 + 外层 .animation：插入那一帧整张卡就跟着长，和键盘收起是同一时刻起步
               （之前用固定高度容器 + 事后量高度，量到之前高度一直是 0 ⇒ 键盘先收完、卡才长，
               看着就是「先合起来再展开」）。裁切在外层，收起时内容不会露到卡外。 */
            if m.moreOpen {
                detail
                    .clipped()
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, AskLayout.side)
        .padding(.top, 10)
        .padding(.bottom, AskLayout.bottom)
        .animation(.spring(response: 0.34, dampingFraction: 0.86), value: m.moreOpen)
        .background(cardGlass)
        .background(GeometryReader { g in
            Color.clear.preference(key: AskRectKey.self, value: g.frame(in: .named("askRoot")))
        })
    }

    // MARK: - 卡面玻璃（iOS 26+ 走系统原生液态玻璃，低版本照 Skin.glassMaterial 三层）

    @ViewBuilder
    private var cardGlass: some View {
        let shape = RoundedRectangle(cornerRadius: m.rCard, style: .continuous)
        let rim = m.dark ? m.ink : Color.white
        if #available(iOS 26.0, *) {
            /* 系统液态玻璃：真折射 + 极轻皮肤 tint，保持各皮肤文字对比度且不发灰。 */
            LiquidGlassSurface(
                shape: shape,
                tint: m.surface.opacity(m.dark ? 0.14 : 0.10)
            )
        } else {
            ZStack {
            shape.fill(m.face)
            shape.fill(
                LinearGradient(
                    stops: [
                        .init(color: rim.opacity(0.48), location: 0),
                        .init(color: rim.opacity(0.06), location: 0.012),
                        .init(color: .clear, location: 0.045),
                        .init(color: .clear, location: 0.94),
                        .init(color: m.ink.opacity(0.02), location: 0.99),
                        .init(color: m.ink.opacity(0.055), location: 1),
                    ],
                    startPoint: .top, endPoint: .bottom
                )
            )
            shape.fill(
                LinearGradient(
                    stops: [
                        .init(color: rim.opacity(0.15), location: 0),
                        .init(color: .clear, location: 0.025),
                        .init(color: .clear, location: 0.975),
                        .init(color: m.ink.opacity(0.045), location: 1),
                    ],
                    startPoint: .leading, endPoint: .trailing
                )
            )
            shape.strokeBorder(m.edge, lineWidth: 1)
            }
        }
    }

    // MARK: - 输入区

    private var field: some View {
        ZStack(alignment: .topLeading) {
            if m.q.isEmpty {
                Text("问具体的事。例如「我这次面试能过吗」")
                    .font(.system(size: 16))
                    .foregroundColor(m.dim2)
                    .lineLimit(1)
                    .allowsHitTesting(false)
            }
            GrowingTextView(
                text: $m.q,
                fontSize: 16, lineHeight: 27.2,
                color: UIColor(m.ink), maxLines: 4,
                onHeight: { h in
                    /* 照 Kuikly 的账：文字高 = 30 + (行数-1)×27.2，字段框再垫 30
                       ⇒ 单行 60、两行 87.2……（之前只算到 30，卡片整体矮了 30dp，
                       用户 2026-11-09：「文本框卡片的高度比以前矮了一点」） */
                    let rows = min(4, max(1, Int((h / 27.2).rounded())))
                    let box = 30 + CGFloat(rows - 1) * 27.2 + 30
                    if abs(box - fieldH) > 0.5 {
                        withAnimation(.easeOut(duration: 0.14)) { fieldH = box }
                    }
                },
                onSubmit: { castNow() },
                editable: active
            )
            .frame(height: fieldH - 30)
            .accessibilityIdentifier("ask.question")
            .accessibilityHidden(!active)
        }
        .frame(height: fieldH, alignment: .topLeading)
    }

    // MARK: - 取数方式与操作按钮

    private var mainRow: some View {
        HStack(spacing: 0) {
            AskModePicker(model: m)
                .frame(minWidth: 0, idealWidth: 210, maxWidth: 210)
                .frame(height: AskLayout.controlSize)
            Spacer(minLength: 6)
            LiquidGlassContainer(spacing: 8) {
                HStack(spacing: 8) {
                    SizedGlassButton(label: .symbol("plus", 14), foreground: m.ink,
                                     accessibilityName: m.moreOpen ? "收起详情" : "展开详情",
                                     identifier: "ask.detail") {
                        xlrHaptic()
                        m.toggleDetail()
                    }
                    .frame(width: AskLayout.controlSize, height: AskLayout.controlSize)
                    .rotationEffect(.degrees(m.moreOpen ? 45 : 0))

                    CastButton(ink: m.primary, arrow: m.onPrimary,
                               ready: !m.q.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                               action: castNow)
                        .opacity(showingSplash ? 0 : 1)
                        .animation(.linear(duration: 0.18), value: showingSplash)
                        .background(GeometryReader { g in
                            Color.clear.preference(key: CastRectKey.self, value: g.frame(in: .named("askRoot")))
                        })
                        .accessibilityIdentifier("ask.cast")
                }
            }
        }
        .frame(height: AskLayout.controlSize)
        .padding(.vertical, AskLayout.rowInset)
    }

    private func castNow() {
        guard !m.q.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        onCast()
    }

    // MARK: - 报数便捷栏

    private var numCompact: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                numCell(0); sep; numCell(1); sep; numCell(2)
            }
            .padding(.horizontal, 3)
            .padding(.vertical, 2)
            .background(Capsule().fill(m.ctl))
            .overlay(Capsule().strokeBorder(m.edge.opacity(0.5), lineWidth: 0.6))
            Spacer(minLength: 0)
        }
        .padding(.top, 8)
        .padding(.bottom, 6)
    }

    private var sep: some View {
        Rectangle().fill(m.line).frame(width: 1, height: 12)
    }

    private func numCell(_ i: Int) -> some View {
        TextField("", text: Binding(
            get: { m.nums[i] },
            set: { v in m.setNum(i, v) }
        ))
        .keyboardType(.numberPad)
        .multilineTextAlignment(.center)
        .font(.system(size: 14))
        .foregroundColor(m.ink)
        .frame(width: 40, height: 26)
    }

    // MARK: - 详情

    private var detail: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer().frame(height: 10)
            bgFold
            Spacer().frame(height: 10)
            detailPanel
            Spacer().frame(height: 12)
            catCapsule
            Spacer().frame(height: 4)
        }
    }

    private var bgFold: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                Text("▸")
                    .font(.system(size: 11))
                    .foregroundColor(m.dim2)
                    .rotationEffect(.degrees(m.bgOpen ? 90 : 0))
                Text("补充背景（选填，越具体越准）")
                    .font(.system(size: 14))
                    .foregroundColor(m.dim2)
                Spacer(minLength: 0)
            }
            .frame(height: 24)
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.easeOut(duration: 0.22)) { m.bgOpen.toggle() }
            }

            if m.bgOpen {
                ZStack(alignment: .topLeading) {
                    if m.bg.isEmpty {
                        Text("相关的实际情况。例如：已婚；对方是同事；面试是下周三；猫上次在阳台丢的。")
                            .font(.system(size: 13))
                            .foregroundColor(m.dim2)
                            .allowsHitTesting(false)
                    }
                    GrowingTextView(
                        text: $m.bg,
                        fontSize: 13, lineHeight: 20,
                        color: UIColor(m.ink), maxLines: 4,
                        onHeight: { _ in },
                        editable: active
                    )
                    .frame(height: 84)
                }
                .padding(.top, 8)
                .frame(height: 92, alignment: .topLeading)
            }
        }
    }

    private var detailPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer().frame(height: 10)
            Rectangle().fill(m.line).frame(height: 1)
            Spacer().frame(height: 12)
            Text(m.castLabel)
                .font(.system(size: 11.5))
                .lineSpacing(max(0, 17 - UIFont.systemFont(ofSize: 11.5).lineHeight))
                .foregroundColor(m.dim2)
            Spacer().frame(height: 10)
            if m.mode == 1 {
                HStack(spacing: 6) {
                    pill("\(m.year) 年", 86) { m.openPicker("year") }
                    pill("\(m.month) 月", 70) { m.openPicker("month") }
                    pill("\(m.day) 日", 70) { m.openPicker("day") }
                }
            } else {
                HStack(spacing: 6) { stepper(0); stepper(1); stepper(2) }
            }
            Spacer().frame(height: 10)
            HStack(spacing: 8) {
                Text("起卦时辰").font(.system(size: 12)).foregroundColor(m.dim2)
                pill("\(m.ziName)时", 78) { m.openPicker("zi") }
            }
            Spacer().frame(height: 10)
            Text(m.hint)
                .font(.system(size: 11.5))
                .lineSpacing(max(0, 18 - UIFont.systemFont(ofSize: 11.5).lineHeight))
                .foregroundColor(m.dim2)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        /* 不再写死 204：写死就必然在末尾堆出一块空白（用户 2026-11-09 图二：
           「红圈那块空白留这么多干什么」）。现在高度跟着内容走。 */
    }

    private func pill(_ label: String, _ w: CGFloat, tap: @escaping () -> Void) -> some View {
        SizedGlassButton(label: .text(label, 13.5), foreground: m.ink, inset: 5, accessory: "chevron.down") {
            xlrHaptic()
            tap()
        }.frame(width: w, height: 40)
    }

    private func stepper(_ i: Int) -> some View {
        HStack(spacing: 0) {
            tapBox("−") { m.stepNum(i, -1) }
            TextField("", text: Binding(
                get: { m.nums[i] },
                set: { v in m.setNum(i, v) }
            ))
            .keyboardType(.numberPad)
            .multilineTextAlignment(.center)
            .font(.system(size: 15))
            .foregroundColor(m.ink)
            .frame(minWidth: 18, idealWidth: 46, maxWidth: 46)
            .frame(height: 34)
            tapBox("+") { m.stepNum(i, 1) }
        }
        .frame(height: 34)
        .liquidGlass(in: Capsule(), fallbackFill: m.ctl)
    }

    private func tapBox(_ s: String, tap: @escaping () -> Void) -> some View {
        Button { xlrHaptic(); tap() } label: {
            Text(s)
                .font(.system(size: 15))
                .foregroundColor(m.dim)
                .frame(width: 30, height: 34).contentShape(Rectangle())
        }.buttonStyle(.borderless)
    }

    private var catCapsule: some View {
        SizedGlassButton(label: .text(m.catName, 13.5), foreground: m.dim, inset: 13, accessory: "chevron.down") {
            xlrHaptic()
            m.openPicker("cat")
        }.fixedSize(horizontal: true, vertical: false).frame(height: 40)
    }
}

/// 开屏和首页共用同一按钮，包含箭头、配色、禁用态和原生玻璃。
struct CastButton: View {
    let ink: Color
    let arrow: Color
    let ready: Bool
    let action: () -> Void

    var body: some View {
        // prominentGlass 会重着色模板图标，在黑夜的浅色圆面上也可能给出白箭头。
        Button(action: action) {
            Image(systemName: "arrow.right")
                .symbolRenderingMode(.monochrome)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(ready ? arrow : ink.opacity(0.74))
                .frame(width: AskLayout.controlSize, height: AskLayout.controlSize)
                .modifier(InteractiveGlassSurface(shape: Circle()))
                .background(Circle().fill(ink.opacity(ready ? 1 : 0.14)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!ready)
        .accessibilityLabel("起卦")
        .accessibilityIdentifier("ask.cast")
        .onChange(of: ready) { if $0 { TouchFeedback.prepare(.heavy) } }
    }
}

struct CastRectKey: PreferenceKey {
    static var defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) { value = nextValue() }
}

struct AskRectKey: PreferenceKey {
    static var defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        let n = nextValue()
        if n.width > 1 { value = n }
    }
}
