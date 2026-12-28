import SwiftUI
import Combine

/// 顶栏独立于页面轨道和键盘，状态由 AppSession 推送。
/// 玻璃用**系统液态玻璃**（iOS 26+ 的 `.glassEffect`），低版本退回 `.ultraThinMaterial`。
///
/// ⚠ 本工程 deployment target = iOS 15：不能用 iOS 16+ 的 UnevenRoundedRectangle。
struct NativeTopBar: View {
    @Environment(\.readingLayout) private var layout

    @State private var step = "壹"
    @State private var label = "起卦"
    @State private var dark = false
    /// 默认**隐藏**：开屏那几帧还没收到页面状态，先不显示，避免开屏页上挂着顶栏
    @State private var hidden = true

    @State private var labelOpen = false
    @State private var labelW: CGFloat = 0
    @State private var token = 0

    private let rowH: CGFloat = 40
    private let sidePad: CGFloat = 16

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: layout.topInset)
            ZStack {
                badge
                LiquidGlassContainer(spacing: 12) {
                    HStack(spacing: 0) {
                        menuButton
                        Spacer(minLength: 0)
                        rightCapsule
                    }
                    .padding(.horizontal, sidePad)
                }
            }
            .frame(height: rowH)
        }
        .opacity(hidden ? 0 : 1)
        .allowsHitTesting(!hidden)
        .accessibilityHidden(hidden)
        .animation(.easeOut(duration: 0.18), value: hidden)
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("xlrTopBar"))) { note in
            let info = note.userInfo
            let nextStep = (info?["step"] as? String) ?? step
            let stepChanged = nextStep != step
            step = nextStep
            label = (info?["label"] as? String) ?? label
            dark = (info?["dark"] as? NSNumber)?.boolValue ?? dark
            hidden = (info?["hidden"] as? NSNumber)?.boolValue ?? hidden
            if stepChanged { openLabel(3.0) }
        }
    }

    // MARK: - 徽标

    private var badge: some View {
        HStack(spacing: 0) {
            /* 字号不做动画：SwiftUI 对 `.font(size:)` 的插值是**交叉淡入淡出**，
               所以以前无论怎么调，看着都是「溶解」。改成固定 21 号 + scaleEffect 缩到 17
               （缩放走 GPU，逐帧平滑）。标签也不再动宽度裁切，改成整体画满、由左往右揭开。 */
            Text(step)
                .font(.system(size: 21, design: .serif))
                .foregroundStyle(.primary)
                .fixedSize()
                .scaleEffect(labelOpen ? 17.0 / 21.0 : 1)
                .frame(width: labelOpen ? 17 : 21, height: rowH)
                .clipped()
                .animation(.timingCurve(0.34, 1.3, 0.5, 1, duration: 0.46), value: labelOpen)

            Text("· " + label)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize()
                .offset(x: labelOpen ? 0 : -5)
                .background(GeometryReader { g in
                    Color.clear.onAppear { if labelW < 1 { labelW = g.size.width } }
                })
                .frame(width: labelOpen ? (labelW < 1 ? 50 : labelW) : 0, alignment: .leading)
                .clipped()
                .padding(.leading, labelOpen ? 7 : 0)
                .animation(.timingCurve(0.34, 1.3, 0.5, 1, duration: 0.5), value: labelOpen)
        }
        .frame(height: rowH)
        .contentShape(Rectangle())
        .onTapGesture { openLabel(2.0) }
    }

    private func openLabel(_ seconds: Double) {
        labelOpen = true
        token += 1
        let mine = token
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
            if token == mine { labelOpen = false }
        }
    }

    // MARK: - 玻璃

    private var menuButton: some View {
        SizedGlassButton(label: .symbol("line.3.horizontal", 15), foreground: .primary.opacity(0.85),
                         accessibilityName: "卦例本", identifier: "top.records") {
            xlrHaptic()
            send("menu")
        }.frame(width: rowH, height: rowH)
    }

    private var rightCapsule: some View {
        HStack(spacing: 0) {
            Button { xlrHaptic(); send("skin") } label: {
                Image(systemName: "paintpalette")
                    .frame(width: 43, height: rowH).contentShape(Rectangle())
            }
            .accessibilityLabel("主题")
            .accessibilityIdentifier("top.theme")
            Rectangle().fill(Color.primary.opacity(0.10))
                .frame(width: 0.6, height: 22).accessibilityHidden(true)
            Button { xlrHaptic(); send("daynight") } label: {
                Image(systemName: dark ? "sun.max" : "moon")
                    .symbolReplaceTransition()
                    .frame(width: 43, height: rowH).contentShape(Rectangle())
            }
            .accessibilityLabel(dark ? "切到白天" : "切到黑夜")
            .accessibilityIdentifier("top.daynight")
        }
        .font(.system(size: 15, weight: .regular))
        .foregroundStyle(.primary.opacity(0.85))
        .buttonStyle(.plain)
        .modifier(SharedGlassCapsule())
    }

    // MARK: - 动作回传

    private func send(_ act: String) {
        NotificationCenter.default.post(
            name: Notification.Name("xlrTopAction"),
            object: nil,
            userInfo: ["act": act]
        )
    }
}
