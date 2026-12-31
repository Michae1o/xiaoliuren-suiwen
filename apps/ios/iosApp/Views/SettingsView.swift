import SwiftUI

struct SettingsView: View {
    @ObservedObject var session: AppSession
    @ObservedObject var skin: SkinStore
    @ObservedObject var recall: RecallState
    @AppStorage(TouchFeedback.enabledKey) private var hapticsEnabled = true
    let entry: AppSession.SettingsEntry

    private enum Destination: String, Hashable {
        case theme = "主题与外观", motion = "动效与触感"
        case model = "大模型配置"
        case backup = "备份与恢复", cleanup = "存储与清理"
        case faq = "常见问题", contact = "联系与反馈", about = "关于遂问"
    }

    @State private var path: [Destination] = []
    @State private var legacy: Destination?
    @State private var swipe = SettingsSwipe()
    @State private var leaving = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    private var d: SkinDef { skin.def }
    private var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }

    private func close() {
        xlrEndEditing()
        xlrHaptic()
        session.settingsEntry = nil
        session.pushTopBar()
    }

    var body: some View {
        ZStack {
            navigation
                .background(d.bg.ignoresSafeArea())
                .offset(x: swipe.sheetOffset)
                .overlay(alignment: .leading) {
                    // 子页的交互式返回完全交给系统，只有根页面处理退出设置的手势。
                    if path.isEmpty && legacy == nil && !session.showGuide {
                        GeometryReader { geo in
                            Color.clear.frame(width: 16).contentShape(Rectangle())
                                .gesture(edgeGesture(width: geo.size.width))
                        }
                    }
                }
                .allowsHitTesting(!leaving && !session.showGuide)
                .accessibilityHidden(session.showGuide)

            if session.showGuide {
                GuideOverlayView(session: session, d: d).ignoresSafeArea()
                    .transition(.opacity)
            }
            NativeToastOverlay(m: session.ask, toast: session.toast).ignoresSafeArea()
        }
        .tint(d.accent)
        .environment(\.colorScheme, d.dark ? .dark : .light)
        .task(id: leaving) {
            if #available(iOS 17, *) { return }
            guard leaving else { return }
            do { try await Task.sleep(nanoseconds: 200_000_000) } catch { return }
            finishSwipe()
        }
    }

    @ViewBuilder private var navigation: some View {
        if #available(iOS 16, *) {
            NavigationStack(path: $path) {
                root.navigationDestination(for: Destination.self) { destination in
                    screen(destination)
                }
            }
        } else {
            NavigationView { root }.navigationViewStyle(.stack)
        }
    }

    private var root: some View {
        Group {
            if entry == .model { model } else { overview }
        }
        .navigationTitle(entry == .model ? Destination.model.rawValue : "设置")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("完成", action: close).accessibilityIdentifier("settings.back")
            }
        }
    }

    private func finishSwipe() {
        guard leaving else { return }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) { close() }
    }

    private func edgeGesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .global)
            .onChanged { value in
                guard !leaving, path.isEmpty, legacy == nil else { return }
                let dx = value.translation.width, dy = value.translation.height
                if swipe.sheetOffset == 0, dx > abs(dy) { xlrEndEditing() }
                swipe.drag(dx: dx, dy: dy, width: width)
            }
            .onEnded { _ in
                guard !leaving else { return }
                guard swipe.shouldFinish else {
                    withAnimation(reduced ? nil : .xlrOut(0.20)) { swipe = SettingsSwipe() }
                    return
                }
                leaving = true
                if reduced {
                    finishSwipe()
                } else if #available(iOS 17, *) {
                    withAnimation(.xlrOut(0.18), completionCriteria: .removed) {
                        swipe.finish(width: width)
                    } completion: {
                        finishSwipe()
                    }
                } else {
                    withAnimation(.xlrOut(0.18)) { swipe.finish(width: width) }
                }
            }
    }

    private var model: some View {
        ModelSettings(session: session, d: d, editor: session.modelEditor)
    }

    private func screen(_ destination: Destination) -> some View {
        Group {
            switch destination {
            case .theme: ThemeSettings(session: session, skin: skin)
            case .motion: MotionSettings(skin: skin, hapticsEnabled: $hapticsEnabled)
            case .model: model
            case .backup, .cleanup:
                BackupSettings(session: session, drawer: session.drawer, d: d, cleanup: destination == .cleanup)
            case .faq: SettingsFAQ(d: d)
            case .contact: contact
            case .about: SettingsAbout(d: d, version: version)
            }
        }
        .navigationTitle(destination.rawValue)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var overview: some View {
        List {
            Section("偏好") {
                link(.theme, "paintpalette", d.name)
                link(.motion, "waveform", motionSummary)
            }.listRowBackground(d.settingsFill)
            Section("功能") {
                link(.model, "sparkles", session.hasModelConfigured ? session.llmCfg.model : "未配置")
                Toggle(isOn: Binding(get: { recall.notifications }, set: { value in
                    NotificationCenter.default.post(name: Notification.Name("xlrRecallSystemToggle"), object: nil,
                                                    userInfo: ["enabled": value])
                })) { Label("回观系统通知", systemImage: "bell") }
                .accessibilityIdentifier("settings.recallNotifications")
            }.listRowBackground(d.settingsFill)
            Section("数据") {
                link(.backup, "arrow.triangle.2.circlepath")
                link(.cleanup, "internaldrive")
            }.listRowBackground(d.settingsFill)
            Section("支持") {
                link(.faq, "questionmark.circle")
                link(.contact, "bubble.left")
                link(.about, "info.circle", "v" + version)
            }.listRowBackground(d.settingsFill)
        }
        .listStyle(.insetGrouped)
        .settingsList(d)
    }

    private var motionSummary: String {
        let fog = skin.fogLevel > 0 && skin.isFogFrozen(skin.fogLevel)
            ? "雾气已冻结" : ["静态雾景", "轻柔流动", "实时流雾"][skin.fogLevel]
        return fog + (hapticsEnabled ? " · 震动开" : " · 震动关")
    }

    @ViewBuilder
    private func link(_ destination: Destination, _ icon: String, _ value: String = "") -> some View {
        let label = HStack(spacing: 8) {
            Label(destination.rawValue, systemImage: icon).layoutPriority(1)
            if !value.isEmpty {
                Spacer(minLength: 4)
                Text(value).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    .truncationMode(.middle).minimumScaleFactor(0.8)
            }
        }.accessibilityElement(children: .ignore).accessibilityLabel(destination.rawValue).accessibilityValue(value)
        if #available(iOS 16, *) {
            NavigationLink(value: destination) { label }.accessibilityIdentifier("settings.to." + destination.rawValue)
        } else {
            NavigationLink(tag: destination, selection: $legacy) { screen(destination) } label: { label }
                .accessibilityIdentifier("settings.to." + destination.rawValue)
        }
    }

    private var contact: some View {
        Form { Section("反馈") { Text("问题与建议请提到仓库的 Issues。") } }.settingsList(d)
    }

    private func contactRow(_ purpose: String, account: String, symbol: String) -> some View {
        Button { copy(account, message: "已复制微信号") } label: {
            HStack {
                Label {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(purpose).foregroundColor(d.ink)
                        Text(account).font(.subheadline.monospaced()).foregroundColor(d.dim)
                    }
                } icon: { Image(systemName: symbol) }
                Spacer()
                Image(systemName: "doc.on.doc").accessibilityLabel("复制")
            }.padding(.vertical, 4)
        }
    }

    private func copy(_ value: String, message: String) {
        UIPasteboard.general.string = value
        session.showToast(message)
    }
}
