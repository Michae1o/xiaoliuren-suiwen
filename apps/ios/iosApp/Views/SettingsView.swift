import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.readingLayout) private var layout
    @ObservedObject var session: AppSession
    @ObservedObject var skin: SkinStore
    @ObservedObject var recall: RecallState
    @State private var tab = 0
    @State private var edge: CGFloat = 0
    @State private var leaving = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var activeQuestion: String?
    @Environment(\.displayScale) private var scale
    @State private var tabEntry: CGFloat = 1
    @State private var tabRequest = 0
    private let titles = ["大模型", "外观", "数据", "关于", "常见问题", "说明"]

    private var d: SkinDef { skin.def }
    private var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }

    private func close() {
        xlrEndEditing()
        session.showSettings = false
        session.pushTopBar()
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            TabView(selection: $tab) {
                ModelSettings(session: session, d: d, editor: session.modelEditor).tag(0)
                page { appearance }.tag(1)
                BackupSettings(session: session, drawer: session.drawer, d: d).tag(2)
                page { about }.tag(3)
                page { faq }.tag(4)
                page { notes }.tag(5)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .opacity(0.76 + 0.24 * tabEntry)
            .offset(x: reduced ? 0 : (1 - tabEntry) * 36 / scale)
            .onChange(of: tab) { _ in xlrEndEditing(); xlrHaptic() }
            .task(id: tabRequest) {
                guard tabRequest > 0 else { return }
                await Task.yield()
                guard !Task.isCancelled else { return }
                withAnimation(.xlrOut(0.24)) { tabEntry = 1 }
            }
        }
        .foregroundColor(d.ink)
        .background(d.bg)
        .offset(x: edge)
        .overlay(alignment: .leading) {
            GeometryReader { geo in
                Color.clear.frame(width: 26).contentShape(Rectangle())
                    .gesture(edgeGesture(width: geo.size.width))
            }
        }
        .allowsHitTesting(!leaving)
        .task(id: leaving) {
            guard leaving else { return }
            do { try await Task.sleep(nanoseconds: 180_000_000) } catch { return }
            // 已经滑出屏幕，不再从原位播放一次下移。
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) { close() }
        }
    }

    private func edgeGesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .global)
            .onChanged { value in
                let dx = value.translation.width
                guard edge > 0 || dx > abs(value.translation.height) else { return }
                if edge == 0 { xlrEndEditing() }
                edge = min(width, max(0, dx))
            }
            .onEnded { _ in
                if edge > 84 {
                    xlrHaptic()
                    withAnimation(reduced ? nil : .xlrOut(0.18)) {
                        edge = width
                        leaving = true
                    }
                } else {
                    withAnimation(reduced ? nil : .xlrOut(0.20)) { edge = 0 }
                }
            }
    }

    private var header: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                SizedGlassButton(label: .text("← 返回", 13), foreground: d.ink, inset: 13) {
                    xlrHaptic()
                    close()
                }.fixedSize(horizontal: true, vertical: false).frame(height: 30)
                Text("设置").font(.system(size: 15, weight: .semibold)).kerning(1.5)
                Spacer()
                Text("v" + version).font(.system(size: 11)).kerning(0.66).foregroundColor(d.dim2)
            }.padding(.horizontal, 22).frame(height: 46)
            rule
            HStack(spacing: 0) {
                ForEach(titles.indices, id: \.self) { i in
                    Button {
                        guard i != tab else { return }
                        // 点栏直接换内容再轻推淡入；手势滑动继续使用系统的交互式翻页。
                        var transaction = Transaction(animation: nil)
                        transaction.disablesAnimations = true
                        withTransaction(transaction) {
                            tabEntry = reduced ? 1 : 0
                            tab = i
                            tabRequest += 1
                        }
                    } label: {
                        Text(titles[i]).font(.system(size: 13, weight: tab == i ? .medium : .regular))
                            .foregroundColor(tab == i ? d.ink : d.dim2)
                            .lineLimit(1).minimumScaleFactor(0.85).frame(height: 42)
                            .frame(maxWidth: .infinity).contentShape(Rectangle())
                    }
                    .buttonStyle(ReadingPress(scale: 0.96))
                }
            }
            .overlay(alignment: .bottom) {
                SettingsUnderline(titles: titles, selected: tab, accent: d.accent)
            }
            .readingPlate(d, radius: 0)
        }.padding(.top, layout.topInset)
    }

    private var rule: some View { Rectangle().fill(d.line).frame(height: 1) }

    private func page<C: View>(@ViewBuilder content: () -> C) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0, content: content)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 42)
        }
    }

    private var appearance: some View {
        Group {
            SettingsTitle("主题")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                ForEach(SkinDef.all) { item in
                    Button {
                        xlrHaptic()
                        session.applySkin(item.key)
                    } label: {
                        SkinPreview(item: item, d: d)
                    }.buttonStyle(ReadingPress(scale: 0.96))
                }
            }.padding(.bottom, 20)
            SettingsTitle("显示")
            appearanceControls
        }
    }

    private var appearanceControls: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("日夜").font(.system(size: 13, weight: .semibold))
                    Text((d.dark ? "深色 · " : "浅色 · ") + d.name).font(.system(size: 11)).foregroundColor(d.dim2)
                }
                Spacer()
                SettingsButton(d.dark ? "切到白天" : "切到黑夜", d: d, small: true) { session.toggleDayNight() }
            }
            rule.padding(.vertical, 12)
            Text("背景雾气").font(.system(size: 13, weight: .semibold))
            FogLevelControl(skin: skin).padding(.top, 8).padding(.bottom, 6)
            Text(["淡雾静置，减少动态消耗。", "雾气沿平滑路径缓缓游移。", "雾形持续变化、交织流动。"][skin.fogLevel])
                .font(.system(size: 11)).foregroundColor(d.dim2)
            if skin.fogLevel > 0 {
                rule.padding(.vertical, 12)
                let frozen = skin.isFogFrozen(skin.fogLevel)
                Toggle(isOn: Binding(get: { frozen }, set: { value in
                    if value != skin.isFogFrozen(skin.fogLevel) { skin.toggleFogFrozen(skin.fogLevel) }
                })) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("冻结雾气").font(.system(size: 13, weight: .medium))
                            Text(frozen ? "已冻结" : "流动中").font(.system(size: 10)).foregroundColor(d.dim2)
                        }
                        Text(frozen ? "已停在当前画面，关闭后继续流动。" : "开启后停在当前画面。")
                            .font(.system(size: 11)).foregroundColor(d.dim2)
                    }
                }.toggleStyle(.switch).tint(d.accent)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14).fill(d.veil(0.42)))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(d.line))
    }

    private var about: some View {
        Group {
            HStack(spacing: 12) {
                Text("遂问").font(.system(size: 12.5, weight: .medium))
                Text("v" + version).font(.system(size: 12.5)).foregroundColor(d.dim)
            }.frame(height: 25).padding(.bottom, 10)
            rule
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("回观").font(.system(size: 13.5, weight: .medium))
                    Text("查看本周或本月卦例，仅在本机汇总。").font(.system(size: 11.5)).foregroundColor(d.dim)
                }
                Spacer()
                Button {
                    xlrHaptic()
                    recall.openAbout()
                } label: {
                    Text("开始回观").font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(d.ink).frame(minHeight: 24)
                        .contentShape(Rectangle())
                }
                .nativeGlassButton()
                .fixedSize()
                .accessibilityIdentifier("settings.openRecall")
            }.padding(.vertical, 10)
            Toggle("回观系统通知", isOn: Binding(get: { recall.notifications }, set: { value in
                NotificationCenter.default.post(name: Notification.Name("xlrRecallSystemToggle"), object: nil,
                                                userInfo: ["enabled": value])
            })).font(.system(size: 13, weight: .medium)).frame(height: 48).toggleStyle(.switch).tint(d.accent)
            rule.padding(.vertical, 12)
            Text("本软件以邵一尘先生的小六壬神通·卜法卷为基础，部分功能及生成内容由人工智能技术辅助完成，结果仅供参考。所有内容仅供交流、学习使用，不用于商业用途；如涉及版权争议，请权利人联系删除，造成不便敬请谅解。")
                .font(.system(size: 12)).lineSpacing(7).foregroundColor(d.dim)
            Text("三条前提：无事不卦、心动即卦、一事不二卦。")
                .font(.system(size: 12, weight: .medium)).padding(.top, 10)
        }
    }

    private var faq: some View {
        Group {
            Text("点一下问题，看怎么办。").font(.system(size: 11.5)).foregroundColor(d.dim2).padding(.bottom, 12)
            ForEach(Array(HelpContent.questions.enumerated()), id: \.offset) { _, item in
                let on = activeQuestion == item.0
                Button {
                    withAnimation(.easeOut(duration: 0.21)) { activeQuestion = on ? nil : item.0 }
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(item.0).font(.system(size: 13)).multilineTextAlignment(.leading)
                            Spacer()
                            Text(on ? "▾" : "▸").font(.system(size: 12)).foregroundColor(d.dim2)
                        }.frame(minHeight: 21)
                        if on {
                            Text(item.1).font(.system(size: 11.5)).lineSpacing(7).foregroundColor(d.dim2)
                                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        }
                    }.padding(.vertical, 11).contentShape(Rectangle())
                }.buttonStyle(.plain)
                rule
            }
        }
    }

    private var notes: some View {
        Group {
            SettingsTitle("免责声明")
            ForEach(HelpContent.notes, id: \.self) { text in
                HStack(alignment: .top, spacing: 5) {
                    Text("·")
                    Text(text).fixedSize(horizontal: false, vertical: true)
                }.padding(.bottom, 9)
            }
            SettingsTitle("开源仓库").padding(.top, 16)
            Text("源码就是本仓库。")
        }.foregroundColor(d.dim).font(.system(size: 12)).lineSpacing(7)
    }
}

struct SettingsTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.system(size: 12.5, weight: .medium)).frame(height: 20).padding(.bottom, 6)
    }
}

struct SettingsButton: View {
    let title: String
    let d: SkinDef
    let primary, danger, small: Bool
    let action: () -> Void

    init(_ title: String, d: SkinDef, primary: Bool = false, danger: Bool = false, small: Bool = false,
         action: @escaping () -> Void) {
        self.title = title
        self.d = d
        self.primary = primary
        self.danger = danger
        self.small = small
        self.action = action
    }

    var body: some View {
        SizedGlassButton(label: .text(title, small ? 11.5 : 12.5),
                         foreground: danger ? d.bad : primary ? d.accent : d.ink,
                         inset: small ? 12 : 15) {
            xlrHaptic(danger ? .medium : .light)
            action()
        }
        .fixedSize(horizontal: true, vertical: false)
        .frame(height: small ? 30 : 34)
    }
}

private struct SkinPreview: View {
    let item: SkinDef
    let d: SkinDef

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 7) {
                    Rectangle().fill(item.accent).frame(width: 23, height: 2)
                    VStack(alignment: .leading, spacing: 5) {
                        Rectangle().fill(item.ink).frame(width: 14, height: 2)
                        Rectangle().fill(item.line2).frame(height: 1)
                    }
                    .padding(6).frame(width: 54, height: 31, alignment: .topLeading)
                    .background(RoundedRectangle(cornerRadius: 5).fill(item.surface))
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(item.line2, lineWidth: 0.5))
                }
                Spacer()
                BundleArtwork.image("north", in: "splash-orbit/\(item.key)").scaledToFit()
                    .frame(width: 61, height: 48)
            }.padding(.leading, 10).padding(.trailing, 6).frame(height: 59).background(item.bg)
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    Text(item.name).font(.system(size: 13, weight: .semibold)).frame(height: 19)
                    Text(item.tag).font(.system(size: 10.5)).foregroundColor(d.dim2).frame(height: 15)
                }
                Spacer(minLength: 0)
                if d.key == item.key {
                    Text("✓").font(.system(size: 12, weight: .bold)).foregroundColor(d.accent)
                        .frame(width: 19, height: 19).background(Circle().fill(d.accentBg))
                }
            }.padding(.horizontal, 10).padding(.vertical, 6)
        }.background(d.veil(0.42)).clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

/// 原版下划线宽度和中心分别用 150ms / 190ms 归位。
private struct SettingsUnderline: View {
    let titles: [String]
    let selected: Int
    let accent: Color
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var index = 0
    @State private var length: CGFloat = 39

    var body: some View {
        GeometryReader { geo in
            let cell = geo.size.width / CGFloat(titles.count)
            Capsule().fill(accent)
                .frame(width: min(length, cell), height: 2)
                .position(x: cell * (CGFloat(index) + 0.5), y: 1)
        }
        .frame(height: 2).allowsHitTesting(false)
        .onChange(of: selected) { value in
            let w = (titles[value] as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: 13, weight: .medium)]).width
            withAnimation(reduced ? nil : .xlrOut(0.15)) { length = w }
            withAnimation(reduced ? nil : .xlrOut(0.19)) { index = value }
        }
    }
}
