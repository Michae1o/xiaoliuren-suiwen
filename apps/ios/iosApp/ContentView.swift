import SwiftUI
import UIKit

/// 收输入法（全 App 共用一个口子）
func xlrEndEditing() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                    to: nil, from: nil, for: nil)
}

private struct ReadingLayoutKey: EnvironmentKey {
    static let defaultValue = ReadingLayout(width: 390, safeTop: 46)
}

extension EnvironmentValues {
    var readingLayout: ReadingLayout {
        get { self[ReadingLayoutKey.self] }
        set { self[ReadingLayoutKey.self] = newValue }
    }
}

/// 纯 SwiftUI 根视图（像素级对齐原 iOS 布局、键盘让位、三页轨道、抽屉跟手、开屏与起卦四拍）。
struct ContentView: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase
    @StateObject private var session = AppSession()
    @ObservedObject private var pickerCenter = PickerCenter.shared

    var body: some View {
        // 在全屏背景忽略安全区之前读取真实顶边，键盘升降不参与顶栏布局。
        GeometryReader { geo in
            let layout = ReadingLayout(width: geo.size.width, safeTop: geo.safeAreaInsets.top)
            ContentRootView(session: session, skin: session.skin, ask: session.ask,
                            drawer: session.drawer, pickerCenter: pickerCenter,
                            menu: session.skinMenu, toast: session.toast, recall: session.recall)
                .environment(\.readingLayout, layout)
                .transaction { tx in
                    if reduced {
                        tx.animation = nil
                        tx.disablesAnimations = true
                    }
                }
        }
        .ignoresSafeArea(.keyboard)
        // 设置导航由系统处理安全区和键盘，独立于下面的全屏卦台。
        .overlay {
            if let entry = session.settingsEntry {
                SettingsView(session: session, skin: session.skin, recall: session.recall, entry: entry)
                    .transition(reduced ? .opacity : .move(edge: .bottom))
            }
        }
        .animation(reduced ? nil : .xlrOut(0.24), value: session.showSettings)
        .task(id: phase) { @MainActor in
            guard phase == .active else { return }
            session.readingBecameActive()
            session.syncFromWidgetIfNeeded()
            do {
                while !Task.isCancelled {
                    session.ask.refreshClock()
                    try await Task.sleep(nanoseconds: AskLayout.untilNextMinute(Date()))
                }
            } catch { return }
        }
        .onChange(of: phase) { value in
            if value == .background { session.readingEnteredBackground() }
        }
        .onOpenURL { url in
            if WidgetDeepLink.parse(url) != nil {
                session.handleWidgetURL(url)
            } else {
                session.openReading(url)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            if phase == .active { session.ask.refreshClock() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSLocale.currentLocaleDidChangeNotification)) { _ in
            if phase == .active { session.ask.refreshClock() }
        }
    }
}

private struct ContentRootView: View {
    @Environment(\.readingLayout) private var layout
    @ObservedObject var session: AppSession
    @ObservedObject var skin: SkinStore
    @ObservedObject var ask: AskCardModel
    @ObservedObject var drawer: DrawerModel
    @ObservedObject var pickerCenter: PickerCenter
    @ObservedObject var menu: SkinMenuModel
    @ObservedObject var toast: ToastModel
    @ObservedObject var recall: RecallState

    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var askHeight: CGFloat = 0
    // 保持原来的退场和回弹。完全离屏后，UIKit 输入框不应继续占用焦点或留在读屏树中。
    @State private var retainAskCard = true
    @State private var kbShift: CGFloat = 0
    @State private var kbSnap: CGFloat = 0
    @State private var pageDragX: CGFloat = 0
    @State private var position = PagePosition()
    @State private var dragStart: CGFloat = 0
    @GestureState private var homePanActive = false
    @State private var dragKind: PageMotion.Drag?
    @State private var settling = false
    @State private var settleToken = 0
    @State private var selecting = false
    @State private var drawerCovering = false
    @State private var castRect = CGRect.zero
    @State private var flightOrigin = CGPoint.zero
    @State private var glyphs: [String] = []
    @State private var glyphIndex = -1

    private var dragging: Bool { dragKind != nil }

    private var askLift: CGFloat {
        PageMotion.lift(keyboard: kbShift, snapshot: kbSnap, expanded: ask.moreOpen, drawer: drawer.open)
    }

    private var swipeEnabled: Bool {
        !session.showSplash && !session.showSettings && !session.showGuide && !session.castFxPlaying &&
        !drawer.open && !menu.open && !pickerCenter.show && recall.report == nil
    }

    /// 壹页原生卡可见性（开屏 1346ms 前透明占位以测量落点；抽屉/遮罩盖住时淡出）
    private var askVisible: Bool {
        let splashReady = !session.showSplash || session.cardReveal
        return splashReady && !drawerCovering && !drawer.open && !session.showSettings && !session.showGuide && !session.castFxPlaying
    }

    private var askInteractive: Bool {
        session.page == 0 && !drawerCovering && swipeEnabled
    }

    private func beginCast() {
        // 冻结起点，键盘回落和详情高度变化不能把已经起飞的球拖走。
        flightOrigin = CGPoint(x: castRect.midX, y: castRect.midY)
        session.tryCast()
    }

    private func canOfferRecall(_ height: CGFloat) -> Bool {
        askInteractive && askHeight > 0 && height - 71 - askHeight >= 150 &&
        !drawer.mounted && !ask.bgOpen &&
        !ask.moreOpen && ask.err.isEmpty && kbShift == 0 && pageDragX == 0 &&
        !settling && !dragging && !selecting && !toast.visible
    }

    private var guideTransition: AnyTransition {
        if reduced { return .opacity }
        return .opacity.combined(with: .scale(scale: 0.975)).combined(with: .offset(y: 46))
    }

    var body: some View {
        GeometryReader { geo in
            let W = max(1, geo.size.width)
            let drawerWidth = W * 0.82
            let baseOffset = -CGFloat(session.page) * W + pageDragX
            let bottom = layout.askBottom(height: geo.size.height, content: askHeight,
                                          safeBottom: geo.safeAreaInsets.bottom, keyboard: askLift)

            ZStack(alignment: .top) {
                // 1. 背景雾（0 静置 / 1 轻飘 / 2 Metal 实时雾）
                FogBackdropView(skin: skin, suspended: drawer.mounted || session.showSettings ||
                                session.showGuide || recall.report != nil ||
                                (session.showSplash && !session.splashExiting))

                // 2. 三页横向轨道（壹 · 问卦 / 贰 · 起卦 / 叁 · 断卦）
                ZStack(alignment: .topLeading) {
                    // 壹页：原生起卦卡（贴底 71pt、左右 22pt，与原版 ContentView.swift 像素级一致）
                    ZStack {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture { xlrEndEditing() }
                            // 横拖从卡片背后的空白处起手，分段控件、输入框和玻璃按钮独立接收触摸。
                            .simultaneousGesture(homePan(width: W))
                            .onChange(of: homePanActive) { active in
                                // 系统中断手势时 DragGesture 不回调 onEnded。
                                if !active && session.page == 0 && dragging {
                                    finishDrag(velocity: 0, cancelled: true, width: W)
                                }
                            }

                        NativeAskCard(m: ask, active: askInteractive, mounted: session.page == 0 || retainAskCard,
                                      showingSplash: session.showSplash && !session.seedHandoff, onCast: beginCast)
                            .measuringHeight($askHeight)
                            .padding(.horizontal, 22)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                            .padding(.bottom, bottom)
                            .animation(reduced ? nil : .spring(response: 0.34, dampingFraction: 0.86), value: bottom)
                            .offset(y: -askLift)
                            .opacity(askVisible ? 1 : 0)
                            .animation(.interactiveSpring(response: 0.30, dampingFraction: 0.90), value: askVisible)
                            .allowsHitTesting(askInteractive)
                    }
                    .frame(width: W, height: geo.size.height)
                    .onPreferenceChange(AskRectKey.self) { rect in
                        if session.showSplash && rect.width > 1 && rect != session.askCardRect { session.askCardRect = rect }
                    }
                    .onPreferenceChange(CastRectKey.self) { rect in
                        if rect.width > 1 && session.page == 0 && pageDragX == 0 { castRect = rect }
                    }
                    .background(GeometryReader { viewer in
                        Color.clear.preference(key: PageOrigin.self, value: viewer.frame(in: .named("askRoot")).minX)
                    })
                    .offset(x: baseOffset)
                    .accessibilityHidden(!askInteractive)

                    // 贰页：掌诀排盘
                    if session.swipeUnlocked {
                        GuaPageView(session: session, skin: skin)
                            .id(session.currentRecId)
                            .frame(width: W, height: geo.size.height)
                            .offset(x: baseOffset + W)
                            .accessibilityHidden(session.page != 1)

                        // 叁页：断辞与追问
                        JiePageView(session: session, output: session.output, skin: skin,
                                    keyboard: kbShift > 0 ? kbShift + 59 : 0,
                                    visible: (session.page == 2 || dragging || settling) &&
                                        !drawer.open && !session.showSettings && !session.showGuide && recall.report == nil)
                            .id(session.currentRecId)
                            .frame(width: W, height: geo.size.height)
                            .offset(x: baseOffset + W * 2)
                            .accessibilityHidden(session.page != 2)
                    }
                }
                .frame(width: W, height: geo.size.height, alignment: .topLeading)
                .clipped()
                .accessibilityHidden(drawer.open || menu.open || session.showSettings || session.showGuide || session.castFxPlaying)
                .onPreferenceChange(PageOrigin.self) { x in position.x = x }
                .background(
                    PagePan(enabled: swipeEnabled && session.page != 0, topBoundary: layout.topBarBottom,
                            begin: { beginDrag(.pages, dx: $0, width: W) },
                            move: { drag($0, width: W) },
                            end: { finishDrag(velocity: $0, cancelled: $1, width: W) })
                        .frame(width: W, height: geo.size.height)
                )

                // 3. 原生液态玻璃顶栏（钉住顶部，不随键盘上移）
                NativeTopBar()
                    .accessibilityHidden(drawer.open || menu.open || session.showSettings || session.showGuide)

                // 4. 原生记录抽屉（关闭时自动卸载）
                let drawerCovered = session.showSettings || recall.report != nil
                NativeDrawer(m: ask, s: drawer, panelWidth: drawerWidth)
                    .allowsHitTesting(drawer.open && !drawerCovered)
                    // 保留抽屉位置供返回时显示，但被覆盖时不暴露底层按钮。
                    .accessibilityElement(children: drawerCovered ? .ignore : .contain)
                    .accessibilityHidden(drawerCovered)

                // 5. 原生皮肤菜单浮层
                NativeSkinMenuOverlay(skin: skin.def, menu: menu)

                // 6. 提示在当前操作区域内居中，抽屉打开时与底部回收站栏对齐。
                if !session.showSettings {
                    NativeToastOverlay(m: ask, toast: toast)
                        .frame(width: drawer.open && recall.report == nil ? drawerWidth : W)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .zIndex(9.7)
                }

                // 7. 起卦四拍仪式动画（念起 → 气动 → 成象 → 落卦）
                if session.castFxPlaying {
                    CastFxOverlayView(
                        d: skin.def,
                        fromPoint: flightOrigin,
                        onFireCast: { session.castNow() },
                        onComplete: {
                            session.castFxPlaying = false
                            session.pushTopBar()
                        }
                    )
                    .zIndex(7)
                }

                // 8. 首次引导浮层
                if session.showGuide && !session.showSplash && !session.showSettings {
                    GuideOverlayView(session: session, d: skin.def)
                        .transition(guideTransition)
                        .zIndex(9.5)
                }

                // 9. 开屏动画（二十八宿环绕北斗 + 五段贝塞尔弹跳球 + 形变落卡 + 剥离小球）
                if session.showSplash {
                    SplashOverlayView(session: session, d: skin.def, skinKey: skin.cur, sendRect: castRect)
                        .zIndex(10)
                }
            }
            .frame(width: W, height: geo.size.height)
            .coordinateSpace(name: "askRoot")
        }
        .ignoresSafeArea()
        .modifier(RecallHost(state: session.recall, d: skin.def, eligible: canOfferRecall(UIScreen.main.bounds.height)))
        .animation(reduced ? nil : .xlrOut(0.24), value: skin.cur)
        .animation(session.showGuide ? .xlrOut(0.34) : .xlrIn(0.22), value: session.showGuide)
        .sheet(isPresented: $pickerCenter.show) {
            NativePickerSheet(c: pickerCenter)
        }
        .onAppear {
            session.pushTopBar()
        }
        .onChange(of: session.page) { page in
            if page == 0 { retainAskCard = true }
            markSettling()
            SelectionTextView.cancelSelection()
            xlrEndEditing()
            session.pushTopBar()
        }
        .task(id: settleToken) {
            guard settling else { return }
            do { try await Task.sleep(nanoseconds: 310_000_000) } catch { return }
            if !dragging { retainAskCard = session.page == 0 }
            settling = false
        }
        .onReceive(NotificationCenter.default.publisher(for: SelectionTextView.activityChanged)) { _ in
            selecting = SelectionTextView.hasSelection
        }
        .onChange(of: swipeEnabled) { on in
            if !on {
                SelectionTextView.cancelSelection()
                if dragging { finishDrag(velocity: 0, cancelled: true, width: UIScreen.main.bounds.width) }
            }
        }
        .onChange(of: ask.moreOpen) { on in
            withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                kbSnap = on ? kbShift : 0
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            guard let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            let dur = (note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double) ?? 0.25
            withAnimation(.timingCurve(0.25, 0.1, 0.25, 1, duration: min(max(0.12, dur), 0.22))) {
                kbSnap = 0
                kbShift = max(0, UIScreen.main.bounds.height - frame.minY - 59)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { note in
            let dur = (note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double) ?? 0.25
            withAnimation(.timingCurve(0.25, 0.1, 0.25, 1, duration: min(max(0.12, dur), 0.22))) {
                kbSnap = 0
                kbShift = 0
            }
        }
    }

    // MARK: - 横向跟手手势（壹页右滑唤出抽屉 / 已起卦时三页横滑切换）

    private func markSettling() {
        guard !reduced else {
            retainAskCard = session.page == 0
            settling = false
            return
        }
        settling = true
        settleToken += 1
    }

    private func homePan(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .global)
            .updating($homePanActive) { _, active, _ in active = true }
            .onChanged { value in
                guard session.page == 0, swipeEnabled, value.startLocation.y > layout.topBarBottom else { return }
                let dx = value.translation.width
                if dragging {
                    drag(dx, width: width)
                } else if let kind = PageMotion.homeDrag(value.translation) {
                    beginDrag(kind, dx: dx, width: width)
                }
            }
            .onEnded { value in
                guard session.page == 0, dragging else { return }
                drag(value.translation.width, width: width)
                let velocity: CGFloat
                if #available(iOS 17.0, *) {
                    velocity = value.velocity.width
                } else {
                    velocity = (value.predictedEndTranslation.width - value.translation.width) * 2
                }
                finishDrag(velocity: velocity, cancelled: !swipeEnabled, width: width)
            }
    }

    private func beginDrag(_ kind: PageMotion.Drag, dx: CGFloat, width: CGFloat) {
        guard swipeEnabled, !dragging else { return }
        xlrEndEditing()
        dragKind = kind
        if kind == .pages && session.page == 1 { retainAskCard = true }
        let rest = -CGFloat(session.page) * width
        dragStart = kind == .pages && settling ? (position.x ?? rest) - rest : 0
        if kind == .drawer {
            xlrHaptic(.medium)
            session.refreshDrawer()
            drawer.ensureMounted()
        } else {
            glyphs = Array(["乾","兑","离","震","巽","坎","艮","坤"].shuffled().prefix(4))
        }
        drag(dx, width: width)
    }

    private func drag(_ translation: CGFloat, width: CGFloat) {
        guard let dragKind else { return }
        if dragKind == .drawer {
            let progress = PageMotion.drawerProgress(dx: translation, width: width)
            drawer.progress.prog = progress
            if drawerCovering != (progress > 0.35) {
                drawerCovering = progress > 0.35
                session.pushTopBar(covered: drawerCovering)
            }
            return
        }
        let dx = dragStart + translation
        pageDragX = PageMotion.offset(page: session.page, width: width, dx: dx, unlocked: session.swipeUnlocked)
        let canFlip = dx < 0 ? session.swipeUnlocked && session.page < 2 : session.page > 0
        let index = canFlip ? min(3, Int(abs(dx) / 110 * 4)) : -1
        if index != glyphIndex {
            glyphIndex = index
            if index >= 0 { xlrHaptic() }
            session.pushTopBar(glyph: index >= 0 ? glyphs[index] : nil)
        }
    }

    private func finishDrag(velocity: CGFloat, cancelled: Bool, width: CGFloat) {
        guard let kind = dragKind else { return }
        dragKind = nil
        markSettling()
        if kind == .drawer {
            drawerCovering = false
            if PageMotion.shouldOpenDrawer(progress: drawer.progress.prog, cancelled: cancelled) {
                session.openDrawer()
            } else {
                withAnimation(.interactiveSpring(response: 0.34, dampingFraction: 0.86)) {
                    drawer.progress.prog = 0
                }
                drawer.scheduleUnmountIfClosed()
                session.pushTopBar()
            }
            return
        }
        let next = cancelled ? session.page : PageMotion.target(page: session.page, width: width, dx: pageDragX,
                                                              velocity: velocity, unlocked: session.swipeUnlocked)
        withAnimation(.xlrOut(cancelled ? 0.26 : 0.30)) {
            session.page = next
            pageDragX = 0
        }
        glyphIndex = -1
        glyphs = []
        session.pushTopBar()
    }
}
