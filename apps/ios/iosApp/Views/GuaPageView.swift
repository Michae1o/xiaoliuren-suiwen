import SwiftUI

/// 贰 · 起卦（掌诀盘）—— 1:1 像素级复刻 GuaPage.kt：
/// 居中玻璃卡（外距左右 44 / 顶 115 / 底 71）+ 292×292 掌诀圆环（六宫顺时针 + 天地人依次点亮 + 落宫弹起）
/// + 分隔线 + 三宫时辰 & 所问 + 58 高「看断辞 · 结果 →」主按钮。
struct GuaPageView: View {
    @Environment(\.readingLayout) private var layout
    @ObservedObject var session: AppSession
    @ObservedObject var skin: SkinStore

    @State private var ringShown = false

    var body: some View {
        let d = skin.def
        if let ctx = session.currentCtx, let cast = session.currentCast {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    VStack(spacing: 0) {
                        // 掌诀圆环（0.72s 缓动入场）
                        WalkRingView(
                            landIndex: cast.gi.count > 2 ? cast.gi[2] : 0,
                            gi: cast.gi,
                            box: layout.ring,
                            d: d
                        )
                        .opacity(ringShown ? 1 : 0)
                        .scaleEffect(ringShown ? 1.0 : 0.94)
                        .animation(.timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.72), value: ringShown)
                        .frame(maxWidth: .infinity)

                        Spacer().frame(height: 16)

                        Rectangle()
                            .fill(d.line)
                            .frame(height: 1)

                        // 三宫 · 时辰 + 所问
                        VStack(spacing: 0) {
                            HStack(spacing: 0) {
                                Text(cast.g.count > 0 ? cast.g[0] : "")
                                    .font(.system(size: 23, design: .serif))
                                    .tracking(2.9)
                                    .foregroundColor(d.dim)
                                Text("·")
                                    .font(.system(size: 15))
                                    .foregroundColor(d.dim2)
                                    .padding(.horizontal, 10)
                                Text(cast.g.count > 1 ? cast.g[1] : "")
                                    .font(.system(size: 21, design: .serif))
                                    .tracking(2.9)
                                    .foregroundColor(d.dim)
                                Text("·")
                                    .font(.system(size: 14))
                                    .foregroundColor(d.dim2)
                                    .padding(.horizontal, 9)
                                Text(cast.g.count > 2 ? cast.g[2] : "")
                                    .font(.system(size: 21, design: .serif))
                                    .tracking(2.9)
                                    .foregroundColor(d.dim)
                                Text(cast.ziName + "时")
                                    .font(.system(size: 12.5))
                                    .foregroundColor(d.dim2)
                                    .padding(.leading, 11)
                            }
                            .frame(height: 31)
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)

                            Text(ctx.q)
                                .font(.system(size: 12.5))
                                .lineSpacing(6.9)
                                .frame(minHeight: 21.9)
                                .foregroundColor(d.dim2)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 16)
                                .padding(.top, 12)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 26)
                        .padding(.top, 28)
                        .padding(.bottom, 32)

                        Spacer().frame(height: 24)

                        // 主按钮：看断辞 · 结果 →
                        SizedGlassButton(label: .text("看断辞 · 结果 →", 18, 4.32),
                                         foreground: d.ink, inset: 12, identifier: "gua.next") {
                            xlrHaptic()
                            session.goPage(2)
                        }
                        .fillingRow(height: 58)
                        .offset(y: ringShown ? 0 : 10)
                        .opacity(ringShown ? 1 : 0)
                        .animation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.30), value: ringShown)
                        .padding(.horizontal, 15)
                    }
                    .padding(.top, 13)
                    .padding(.bottom, 7)
                    .readingPlate(d)
                }
                // 底部留白随正文滚动，小屏不会在按钮正中截断可视区。
                .padding(.bottom, 71)
            }
            .padding(.horizontal, layout.side)
            .padding(.top, layout.pageTop)
            .onAppear { ringShown = true }
        } else {
            NoGuaHint(d: d) { session.goPage(0) }
        }
    }
}

struct NoGuaHint: View {
    let d: SkinDef
    let onBack: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Text("还没起卦")
                .font(.system(size: 15))
                .foregroundColor(d.dim2)
            Text("回壹页把所问写清楚，起一卦就有这一页了")
                .font(.system(size: 12.5))
                .foregroundColor(d.dim2)
                .padding(.top, 8)
            Button {
                xlrHaptic(.light)
                onBack()
            } label: {
                Text("去问卦")
                    .font(.system(size: 13))
                    .foregroundColor(d.ink)
            }
            .nativeGlassButton()
            .padding(.top, 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - 掌诀圆环（1:1 复刻 GuaPage.kt WalkRing）

private struct WalkRingView: View {
    let landIndex: Int
    let gi: [Int]
    let box: CGFloat
    let d: SkinDef
    @Environment(\.accessibilityReduceMotion) private var reduced

    @State private var stepN: Int = 0

    private let gongNames = ["大安", "留连", "速喜", "赤口", "小吉", "空亡"]
    private var radius: CGFloat { box * 104 / 292 }
    private var cell: CGFloat { box * 74 / 292 }

    var body: some View {
        let center = box / 2
        let landed = reduced || stepN >= 3

        ZStack {
            // 虚线圆（72 段隔一画一）
            Canvas { ctx, size in
                let cx = size.width / 2
                let cy = size.height / 2
                let rr = size.width * (104.0 / 292.0)
                let seg = 72
                var path = Path()
                for i in stride(from: 0, to: seg, by: 2) {
                    let a0 = Double(i) / Double(seg) * Double.pi * 2
                    let a1 = Double(i + 1) / Double(seg) * Double.pi * 2
                    path.move(to: CGPoint(x: cx + CGFloat(cos(a0)) * rr, y: cy + CGFloat(sin(a0)) * rr))
                    path.addLine(to: CGPoint(x: cx + CGFloat(cos(a1)) * rr, y: cy + CGFloat(sin(a1)) * rr))
                }
                ctx.stroke(path, with: .color(d.ink.opacity(0.13)), lineWidth: size.width * 0.004)
            }

            // 六宫格（顺时针，大安在正上 -90°）
            ForEach(0..<6, id: \.self) { i in
                let ang = (Double(i) * 60.0 - 90.0) * Double.pi / 180.0
                let px = center + CGFloat(cos(ang)) * radius
                let py = center + CGFloat(sin(ang)) * radius
                let isLand = (i == landIndex)
                let roles: [String] = gi.enumerated().compactMap { idx, gIdx in
                    guard gIdx == i && (reduced || stepN > idx) else { return nil }
                    return idx == 0 ? "天" : (idx == 1 ? "地" : "人")
                }

                VStack(spacing: 0) {
                    if !roles.isEmpty {
                        Text(roles.joined(separator: "·"))
                            .font(.system(size: 9))
                            .frame(height: 12)
                            .foregroundColor(d.accent)
                            .opacity(landed ? 1.0 : 0.6)
                            .animation(.easeOut(duration: 0.24), value: landed)
                    }
                    Text(gongNames[i])
                        .font(.system(size: 15, weight: isLand ? .semibold : .regular, design: .serif))
                        .frame(height: 17)
                        .foregroundColor(isLand ? d.accent : d.ink)
                }
                .frame(width: cell, height: cell)
                .background(
                    Circle()
                        .fill(isLand && landed ? d.accentBg2 : Color.clear)
                        .animation(.easeOut(duration: 0.24), value: landed)
                )
                .overlay(
                    Circle()
                        .stroke(isLand ? d.accentLine : Color.clear, lineWidth: 1)
                        .animation(.easeOut(duration: 0.24), value: landed)
                )
                .scaleEffect(isLand && landed && !reduced ? 1.08 : 1.0)
                .animation(.timingCurve(0.34, 1.4, 0.5, 1.0, duration: 0.26), value: landed)
                .position(x: px, y: py)
            }

            // 中心标签
            Text("天 · 地 · 人")
                .font(.system(size: 9.5))
                .tracking(1.9)
                .foregroundColor(d.dim2)
        }
        .frame(width: box, height: box)
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("gua.ring")
        .accessibilityLabel("掌诀盘")
        .accessibilityValue(gi.compactMap { gongNames.indices.contains($0) ? gongNames[$0] : nil }.joined(separator: "、"))
        .task(id: reduced ? [] : gi) {
            guard !reduced else { stepN = 3; return }
            stepN = 0
            do {
                for k in 1...3 {
                    try await Task.sleep(nanoseconds: k == 1 ? 760_000_000 : 230_000_000)
                    stepN = k
                }
            } catch { return }
        }
    }
}
