import SwiftUI
import UIKit

/// 抽屉逐帧拖动进度：单独拆分，拖动时只触发位移薄壳，不重建 ContentView 与整块抽屉面板。
final class DrawerProgressModel: ObservableObject {
    @Published var prog: CGFloat = 0
}

/// 记录抽屉（原生）。数值与结构照 Kuikly 那版：
/// 面板宽 0.72 屏、右侧圆角 22、搜索框 38 高（顶部 56）、页签 12.5 + 18×2 下划线、
/// 行 56 高（日期 10pt + 问句 12.5 + ⋮ 34）、左滑露出 76 宽的删除、按天分组。
final class DrawerModel: ObservableObject {
    @Published var open: Bool = false
    /// 抽屉是否挂载在视图树中（收起动画结束后卸载，避免关闭时仍常驻 82% 屏宽的液态玻璃面板吃 GPU）
    @Published var mounted: Bool = false
    /// 逐帧跟手进度（不 @Published，避免任何订阅 DrawerModel 的视图每帧重建）
    let progress = DrawerProgressModel()
    private var unmountWork: DispatchWorkItem?

    func scheduleUnmountIfClosed() {
        unmountWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if !self.open && self.progress.prog <= 0.001 {
                self.mounted = false
                // 面板滑出视口以后再复位，防止收起详情或回收站时闪回列表。
                self.detailId = ""
                self.ruleId = ""
                self.trashPage = false
                self.exitSelect()
            }
        }
        unmountWork = work
        let delay = UIAccessibility.isReduceMotionEnabled ? 0.0 : 0.36
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    func ensureMounted() {
        unmountWork?.cancel()
        unmountWork = nil
        if !mounted { mounted = true }
    }
    @Published var recs: [RecItem] = [] { didSet { _groupedCache = nil } }
    @Published var rules: [RuleItem] = []
    /// 回收站（已删、可还原）
    @Published var dead: [DeadItem] = [] { didSet { _deadGroupedCache = nil } }
    /// 整个抽屉切成回收站页（点底部胶囊升起 / 再点收起）
    @Published var trashPage = false
    @Published var tab: String = "cases"
    @Published var noModel = false
    @Published var modelReady = true
    /// 流式文本（复盘 / 追问共用，Kotlin 每来一段就覆盖成累计全文）
    @Published var live: String = ""
    @Published var q: String = "" { didSet { _groupedCache = nil } }
    @Published var detailId: String = ""
    @Published var menuId: String = ""
    @Published var swipeId: String = ""
    @Published var swipeDx: CGFloat = 0
    @Published var selecting: Bool = false
    @Published var selectedIds: Set<String> = []
    /// 刚弹出菜单时短暂忽略空白点击（否则长按松手那一下就把菜单关了）
    var suppressUntil: Date = .distantPast

    func enterSelect(initialId: String? = nil) {
        selecting = true
        if let id = initialId, !id.isEmpty {
            selectedIds = [id]
        } else {
            selectedIds = []
        }
        menuId = ""
        swipeId = ""
        swipeDx = 0
    }

    func exitSelect() {
        selecting = false
        selectedIds = []
    }

    func toggleSelect(_ id: String) {
        if selectedIds.contains(id) {
            selectedIds.remove(id)
        } else {
            selectedIds.insert(id)
        }
    }

    var allFilteredSelected: Bool {
        let ids = filtered.map(\.id)
        return !ids.isEmpty && ids.allSatisfy { selectedIds.contains($0) }
    }

    func toggleSelectAll() {
        let ids = filtered.map(\.id)
        guard !ids.isEmpty else { return }
        if allFilteredSelected {
            selectedIds.subtract(ids)
        } else {
            selectedIds.formUnion(ids)
        }
    }

    struct RecItem: Identifiable, Equatable {
        let id: String, q: String, bg: String, gua: String, cat: String
        let t: String, duanci: String, fb: String, note: String, ans: String
        let rv: String, rvErr: String
        let draft: String, draftState: String, draftNote: String
        let thread: [[String]]
    }
    struct RuleItem: Identifiable, Equatable {
        let id: String, at: String, gua: String, rule: String, why: String
        /* 来源那一卦：q＝当时所问，from＝那一卦的 id（点进去能看全） */
        let q: String, from: String
    }
    /// 回收站里的一条（Kotlin 侧 RecStore.loadDeleted() 推过来，只有 id / 所问 / 时间）
    struct DeadItem: Identifiable, Equatable {
        let id: String, q: String, t: String
    }

    var filtered: [RecItem] {
        let s = q.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty else { return recs }
        return recs.filter { ($0.q + $0.duanci).lowercased().contains(s.lowercased()) }
    }

    var detail: RecItem? { detailId.isEmpty ? nil : recs.first { $0.id == detailId } }

    /// 准则详情页（和卦例一样：列表只出关键句，点进去看依据与来源）
    @Published var ruleId: String = ""
    var rule: RuleItem? { rules.first { $0.id == ruleId } }

    var accentColorRed: Color { Color(.sRGB, red: 0.70, green: 0.26, blue: 0.22) }

    struct DayGroup: Identifiable {
        let id: String
        let rows: [RecItem]
    }

    private var _groupedCache: [DayGroup]?
    private var _deadGroupedCache: [DeadDayGroup]?

    func grouped() -> [DayGroup] {
        if let cached = _groupedCache { return cached }
        var order: [String] = []
        var map: [String: [RecItem]] = [:]
        for r in filtered {
            let day = r.t.count >= 10 ? String(r.t.prefix(10)) : r.t
            if map[day] == nil { order.append(day); map[day] = [] }
            map[day]?.append(r)
        }
        let out = order.map { DayGroup(id: $0, rows: map[$0] ?? []) }
        _groupedCache = out
        return out
    }

    struct DeadDayGroup: Identifiable {
        let id: String
        let rows: [DeadItem]
    }

    func groupedDead() -> [DeadDayGroup] {
        if let cached = _deadGroupedCache { return cached }
        var order: [String] = []
        var map: [String: [DeadItem]] = [:]
        for d in dead {
            let day = d.t.count >= 10 ? String(d.t.prefix(10)) : d.t
            if map[day] == nil { order.append(day); map[day] = [] }
            map[day]?.append(d)
        }
        let out = order.map { DeadDayGroup(id: $0, rows: map[$0] ?? []) }
        _deadGroupedCache = out
        return out
    }

    func load(_ json: String) {
        guard let d = json.data(using: .utf8),
              let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return }
        noModel = ((o["noModel"] as? String) == "1")
        modelReady = !noModel
        var rs: [RecItem] = []
        for r in (o["recs"] as? [[String: Any]]) ?? [] {
            func s(_ k: String) -> String { (r[k] as? String) ?? "" }
            rs.append(RecItem(id: s("id"), q: s("q"), bg: s("bg"), gua: s("gua"), cat: s("cat"),
                              t: s("t"), duanci: s("duanci"), fb: s("fb"), note: s("note"),
                              ans: s("ans"), rv: s("rv"), rvErr: s("rvErr"),
                              draft: s("draft"), draftState: s("draftState"), draftNote: s("draftNote"),
                              thread: (r["thread"] as? [[String]]) ?? []))
        }
        var ls: [RuleItem] = []
        for r in (o["rules"] as? [[String: Any]]) ?? [] {
            func s(_ k: String) -> String { (r[k] as? String) ?? "" }
            ls.append(RuleItem(id: s("id"), at: s("at"), gua: s("gua"), rule: s("rule"), why: s("why"),
                               q: s("q"), from: s("from")))
        }
        var ds: [DeadItem] = []
        for r in (o["dead"] as? [[String: Any]]) ?? [] {
            func s(_ k: String) -> String { (r[k] as? String) ?? "" }
            ds.append(DeadItem(id: s("id"), q: s("q"), t: s("t")))
        }
        let apply = {
            self.recs = rs
            self.rules = ls
            self.dead = ds
            if self.detailId != "" && !rs.contains(where: { $0.id == self.detailId }) { self.detailId = "" }
            if self.selecting {
                let valid = Set(rs.map(\.id))
                self.selectedIds = self.selectedIds.intersection(valid)
                if rs.isEmpty { self.selecting = false }
            }
        }
        if open && !UIAccessibility.isReduceMotionEnabled {
            withAnimation(xlrSpringUI) { apply() }
        } else {
            apply()
        }
    }

    func act(_ k: String, _ v: String) {
        NotificationCenter.default.post(name: Notification.Name("xlrDrawerAct"), object: nil,
                                        userInfo: ["k": k, "v": v])
    }
    func sync() { act("sync", "") }

    func openReading(_ id: String) {
        sync()
        guard recs.contains(where: { $0.id == id }) else { return }
        xlrEndEditing()
        exitSelect()
        trashPage = false
        tab = "cases"
        ruleId = ""
        menuId = ""
        swipeId = ""
        swipeDx = 0
        detailId = id
        act("open", "")
        open = true
    }
}

struct NativeDrawer: View {
    @ObservedObject var m: AskCardModel          // 只借它的皮肤色
    @ObservedObject var s: DrawerModel
    let topInset: CGFloat
    let bottomInset: CGFloat

    @State private var closing = false
    @FocusState private var searchFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceTabMotion

    private var W: CGFloat { UIScreen.main.bounds.width }
    private var panelW: CGFloat { W * 0.82 }

    var body: some View {
        /* ⚠ prog 已拆到 s.progress，抽屉关闭时直接卸载整块液态玻璃面板，避免常驻 82% 屏宽玻璃吃 GPU。 */
        Group {
            if s.mounted || s.open {
                ZStack(alignment: .leading) {
                    DrawerBackdrop(p: s.progress) { close() }
                    panel
                        .frame(width: panelW)
                        .modifier(DrawerSlide(p: s.progress, width: panelW))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
        .accessibilityAction(.escape) {
            if !s.detailId.isEmpty { s.detailId = "" }
            else if !s.ruleId.isEmpty { s.ruleId = "" }
            else if s.selecting { s.exitSelect() }
            else if s.trashPage { s.trashPage = false }
            else if s.open { close() }
        }
        .onChange(of: searchFocused) { f in
            if f { TapOutsideToDismiss.shared.install() } else { TapOutsideToDismiss.shared.remove() }
        }
        .onDisappear {
            TapOutsideToDismiss.shared.remove()
            NotificationCenter.default.post(name: Notification.Name("xlrFogSuspend"), object: nil, userInfo: ["on": false])
        }
        .onChange(of: s.mounted) { active in
            NotificationCenter.default.post(name: Notification.Name("xlrFogSuspend"), object: nil, userInfo: ["on": active])
        }
        .onChange(of: s.open) { on in
            if on { s.ensureMounted() }
            withAnimation(reduceTabMotion ? nil : .interactiveSpring(response: 0.34, dampingFraction: 0.86)) {
                s.progress.prog = on ? 1 : 0
            }
            if on {
                s.sync()
            } else {
                s.scheduleUnmountIfClosed()
                searchFocused = false
                xlrEndEditing()
                TapOutsideToDismiss.shared.remove()
                s.menuId = ""
                s.swipeId = ""
                s.swipeDx = 0
            }
        }
    }

    private func close() {
        searchFocused = false
        xlrEndEditing()
        s.open = false
        s.act("close", "")
    }

    // MARK: - 面板

    private var panel: some View {
        ZStack(alignment: .topLeading) {
            /* 面板材质（iOS 26 走系统液态玻璃，低版本退回实底 + 竖向渐变） */
            if #available(iOS 26.0, *) {
                Color.clear.glassEffect(.regular, in: RightRoundedRect(radius: 26))
            } else {
                RightRoundedRect(radius: 26).fill(m.surface)
                RightRoundedRect(radius: 26)
                    .fill(LinearGradient(colors: [m.ink.opacity(0.025), .clear, m.ink.opacity(0.055)],
                                         startPoint: .leading, endPoint: .trailing))
            }
            /* ⛔ 关键防穿透层：iOS 26 上 Color.clear.glassEffect 的透明区域默认不拦截命中测试，
               不加这层实心极低透明拦截，点抽屉空白处或按钮边缘会直接穿透到背后的 DrawerBackdrop，
               触发 close() 直接退回主页！点击面板空白仅收起长按菜单/左滑态/键盘，绝不关抽屉。 */
            Color.black.opacity(0.001)
                .contentShape(RightRoundedRect(radius: 26))
                .onTapGesture {
                    s.menuId = ""
                    s.swipeId = ""
                    xlrEndEditing()
                }
            RightRoundedRect(radius: 26)
                .stroke(m.edge.opacity(m.dark ? 0.18 : 0.50), lineWidth: 1)
                .allowsHitTesting(false)
            content
        }
        .frame(width: panelW)
        .frame(maxHeight: .infinity)
    }

    private var inDetail: Bool { s.detail != nil || s.rule != nil }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .top) {
                if let d = s.detail {
                    RecDetailView(m: m, s: s, r: d)
                        .id(d.id)
                        .transition(
                            reduceTabMotion
                                ? .opacity
                                : .asymmetric(
                                    insertion: .move(edge: .trailing).combined(with: .opacity),
                                    removal: .move(edge: .trailing).combined(with: .opacity)
                                )
                        )
                } else if let r = s.rule {
                    RuleDetailView(m: m, s: s, r: r)
                        .transition(
                            reduceTabMotion
                                ? .opacity
                                : .asymmetric(
                                    insertion: .move(edge: .trailing).combined(with: .opacity),
                                    removal: .move(edge: .trailing).combined(with: .opacity)
                                )
                        )
                } else if s.trashPage {
                    trashPage
                        .transition(reduceTabMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                } else {
                    casesPage
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .animation(reduceTabMotion ? nil : xlrSpringUI, value: s.trashPage)
            .animation(reduceTabMotion ? nil : xlrSpringUI, value: s.detailId)
            .animation(reduceTabMotion ? nil : xlrSpringUI, value: s.ruleId)

            /* 底部「回收站」胶囊与「设置」入口仅属于列表/回收站层；
               进入单条卦例或准则详情时全部收起，留出干净完整的阅读与复盘空间。
               进入多选态时原地切换成批量操作栏。 */
            if !inDetail {
                if s.selecting && !s.trashPage && s.tab == "cases" {
                    Rectangle().fill(m.line).frame(height: 1)
                    selectActionBar
                } else {
                    trashPill
                    Rectangle().fill(m.line).frame(height: 1)
                    settingsRow
                }
            }
        }
        // 详情页自己处理键盘和底部手势区。列表、回收站与批量操作栏统一避让。
        .padding(.top, max(0, topInset - 46))
        .padding(.bottom, inDetail ? 0 : bottomInset)
        .frame(width: panelW)
        .clipShape(RightRoundedRect(radius: 26))
    }

    /* 多选态底栏：全选 / 取消 / 批量删除（进回收站） */
    private var selectActionBar: some View {
        let validIds = Set(s.recs.map(\.id))
        let pickedIds = s.selectedIds.intersection(validIds)
        let count = pickedIds.count
        let dangerRed = Color(.sRGB, red: 0.72, green: 0.20, blue: 0.16)
        return HStack(spacing: 10) {
            Button(action: {
                haptic(.light)
                s.toggleSelectAll()
            }) {
                Text(s.allFilteredSelected ? "取消全选" : "全选")
                    .font(.system(size: 13))
                    .foregroundColor(m.ink)
                    .padding(.horizontal, 6)
                    .frame(height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer(minLength: 0)

            Button(action: {
                haptic(.light)
                s.exitSelect()
            }) {
                Text("取消")
                    .font(.system(size: 13))
                    .foregroundColor(m.dim)
                    .padding(.horizontal, 8)
                    .frame(height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: {
                guard count > 0 else { return }
                let toDel = pickedIds
                haptic(.medium)
                withAnimation(reduceTabMotion ? nil : .spring(response: 0.32, dampingFraction: 0.86)) {
                    s.recs.removeAll { toDel.contains($0.id) }
                    s.exitSelect()
                }
                s.act("delMany", Array(toDel).joined(separator: "\n"))
            }) {
                Text(count > 0 ? "删除 (\(count))" : "删除")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(count > 0 ? dangerRed : m.dim2)
                    .padding(.horizontal, 14)
                    .frame(height: 36)
                    .liquidGlass(
                        in: Capsule(),
                        tint: count > 0 ? dangerRed.opacity(0.10) : nil,
                        interactive: count > 0,
                        fallbackFill: m.ctl,
                        strokeColor: count > 0 ? dangerRed.opacity(0.38) : m.edge.opacity(0.5),
                        strokeWidth: 0.6
                    )
            }
            .buttonStyle(.plain)
            .opacity(count > 0 ? 1 : 0.45)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(height: 62)
    }

    /* 记录页（搜索 + 页签 + 列表） */
    private var casesPage: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            tabs
            Rectangle().fill(m.line.opacity(0.45)).frame(height: 0.5)
            body_list
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /* 底部那条胶囊（记录页 / 回收站页都在）：显示条数，点一下升起回收站，再点一下收回去。 */
    private var trashPill: some View {
        Button(action: {
            haptic(.light)
            s.trashPage.toggle()
        }) {
            HStack(spacing: 0) {
                Text("回收站 · \(s.dead.count) 则")
                    .font(.system(size: 11.5))
                    .foregroundColor(m.dim2)
                Spacer(minLength: 0)
                Image(systemName: "chevron.down")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(m.dim2)
                    .rotationEffect(.degrees(s.trashPage ? 180 : 0))
                    .animation(reduceTabMotion ? nil : .spring(response: 0.30, dampingFraction: 0.84), value: s.trashPage)
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
            .liquidGlass(
                in: Capsule(),
                interactive: true,
                fallbackFill: m.ctl,
                strokeColor: m.edge.opacity(0.5),
                strokeWidth: 0.6
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    /* 回收站页（与记录栏及安卓回收站统一：无分割线标题 + 按日分组 46pt 无框单行 + 原生液态玻璃还原/彻底删小胶囊 + 底部一键还原/清理）。 */
    private var trashPage: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("回收站")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(m.ink)
                Spacer(minLength: 0)
                Text("\(s.dead.count) 则")
                    .font(.system(size: 13))
                    .foregroundColor(m.dim2)
            }
            .padding(.horizontal, 16)
            .padding(.top, 56)
            .padding(.bottom, 10)

            if s.dead.isEmpty {
                emptyState("回收站是空的", detail: "删掉的卦例会先放在这里。")
                    .transition(.opacity)
                Spacer(minLength: 0)
            } else {
                let groups = s.groupedDead()
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(groups) { g in
                            Text(dayLabel(g.id))
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(m.dim2)
                                .padding(.leading, 20)
                                .padding(.trailing, 18)
                                .padding(.top, 18)
                                .padding(.bottom, 6)
                            ForEach(g.rows) { d in
                                HStack(spacing: 8) {
                                    Text(d.q.isEmpty ? "未命名卦例" : d.q)
                                        .font(.system(size: 16, weight: .regular))
                                        .foregroundColor(m.ink)
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    LiquidGlassContainer(spacing: 6) {
                                        HStack(spacing: 6) {
                                            miniCapsule("还原", danger: false) {
                                                withAnimation(reduceTabMotion ? nil : .spring(response: 0.32, dampingFraction: 0.86)) {
                                                    s.dead.removeAll { $0.id == d.id }
                                                }
                                                s.act("restore", d.id)
                                            }
                                            miniCapsule("彻底删", danger: true) {
                                                withAnimation(reduceTabMotion ? nil : .spring(response: 0.32, dampingFraction: 0.86)) {
                                                    s.dead.removeAll { $0.id == d.id }
                                                }
                                                s.act("purge", d.id)
                                            }
                                        }
                                    }
                                }
                                .padding(.leading, 20)
                                .padding(.trailing, 16)
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .transition(
                                    reduceTabMotion
                                        ? .opacity
                                        : .asymmetric(
                                            insertion: .opacity,
                                            removal: .opacity
                                                .combined(with: .scale(scale: 0.94))
                                                .combined(with: .move(edge: .leading))
                                        )
                                )
                            }
                        }
                        Spacer(minLength: 12)
                    }
                    .animation(reduceTabMotion ? nil : .spring(response: 0.32, dampingFraction: 0.86), value: s.dead)
                }
            }

            /* 一键两颗（禁用的那颗自动降透明度：没东西可还原/清理时不许点） */
            LiquidGlassContainer(spacing: 10) {
                HStack(spacing: 10) {
                    bigCapsule("一键还原", danger: false, enabled: !s.dead.isEmpty) {
                        withAnimation(reduceTabMotion ? nil : .spring(response: 0.34, dampingFraction: 0.88)) {
                            s.dead.removeAll()
                        }
                        s.act("restoreAll", "")
                    }
                    bigCapsule("清理", danger: true, enabled: !s.dead.isEmpty) {
                        withAnimation(reduceTabMotion ? nil : .spring(response: 0.34, dampingFraction: 0.88)) {
                            s.dead.removeAll()
                        }
                        s.act("purgeAll", "")
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(reduceTabMotion ? nil : .spring(response: 0.32, dampingFraction: 0.86), value: s.dead.isEmpty)
    }

    private func bigCapsule(_ t: String, danger: Bool, enabled: Bool,
                            tap: @escaping () -> Void) -> some View {
        let dangerRed = Color(.sRGB, red: 0.72, green: 0.20, blue: 0.16)
        return Button(action: { if enabled { haptic(danger ? .medium : .light); tap() } }) {
            Text(t)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundColor(enabled ? (danger ? dangerRed : m.ink) : m.dim2)
                .frame(maxWidth: .infinity)
                .frame(height: 38)
                .liquidGlass(
                    in: Capsule(),
                    tint: danger && enabled ? dangerRed.opacity(0.10) : nil,
                    interactive: enabled,
                    fallbackFill: m.ctl,
                    strokeColor: (danger && enabled ? dangerRed.opacity(0.38) : m.edge.opacity(0.5)),
                    strokeWidth: 0.6
                )
        }
        .buttonStyle(GlassPressStyle(nativeGlass: true))
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.56)
    }

    private func miniCapsule(_ t: String, danger: Bool, tap: @escaping () -> Void) -> some View {
        let dangerRed = Color(.sRGB, red: 0.72, green: 0.20, blue: 0.16)
        return Button(action: { haptic(danger ? .medium : .light); tap() }) {
            Text(t)
                .font(.system(size: 11))
                .foregroundColor(danger ? dangerRed : m.ink)
                .padding(.horizontal, 10)
                .frame(height: 30)
                .liquidGlass(
                    in: Capsule(),
                    tint: danger ? dangerRed.opacity(0.09) : nil,
                    interactive: true,
                    fallbackFill: m.ctl,
                    strokeColor: (danger ? dangerRed.opacity(0.36) : m.edge.opacity(0.5)),
                    strokeWidth: 0.6
                )
                .frame(height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(GlassPressStyle(nativeGlass: true))
    }

    /* 设置入口在抽屉**底部**（Kuikly 那版就是这样：48 高一行，齿轮 + 设置 + 缺 Key 小圆点） */
    private var settingsRow: some View {
        Button(action: {
            haptic(.light)
            s.open = false
            s.act("close", "")
            s.act("settings", "")
        }) {
            HStack(spacing: 5) {
                Spacer(minLength: 0)
                GearGlyph(color: m.dim).frame(width: 11, height: 11)
                Text("设置").font(.system(size: 12.5)).foregroundColor(m.dim)
                if !s.modelReady {
                    Circle().fill(m.accent).frame(width: 5, height: 5)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(DrawerPressButtonStyle(ink: m.ink))
    }

    private var header: some View {
        HStack(spacing: 10) {
            HStack(spacing: 9) {
                SearchGlyph(color: m.dim2).frame(width: 15, height: 15)
                ZStack(alignment: .leading) {
                    if s.q.isEmpty {
                        Text("搜索卦例内容…")
                            .font(.system(size: 15))
                            .foregroundColor(m.dim2)
                    }
                    TextField("", text: Binding(get: { s.q }, set: { s.q = $0 }))
                        .font(.system(size: 15))
                        .foregroundColor(m.ink)
                        .accentColor(m.ink)
                        .focused($searchFocused)
                        .accessibilityLabel("搜索卦例")
                }
                if !s.q.isEmpty {
                    Button {
                        s.q = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 15))
                            .foregroundColor(m.dim)
                            .frame(width: 36, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("清除搜索")
                    .transition(.opacity)
                }
            }
            .padding(.leading, 15)
            .padding(.trailing, s.q.isEmpty ? 15 : 6)
            .frame(height: 44)
            /* 搜索栏也用系统液态玻璃 */
            .background { searchBg }
            .overlay(Capsule().strokeBorder(m.edge.opacity(0.45), lineWidth: 0.6))
        }
        .padding(.horizontal, 16)
        .padding(.top, 58)
        .padding(.bottom, 12)
    }

    @ViewBuilder
    private var searchBg: some View {
        if #available(iOS 26.0, *) {
            Color.clear.glassEffect(.regular.interactive(), in: Capsule())
        } else {
            Capsule().fill(m.ctl)
        }
    }

    private var tabs: some View {
        GeometryReader { geo in
            let half = geo.size.width / 2
            let rulesSelected = s.tab == "rules"

            ZStack {
                tabTrack.allowsHitTesting(false).accessibilityHidden(true)

                // One selected mark; its center travels between the exact cell centers.
                // The glass belongs to the common track, not to separate tab buttons.
                HStack(spacing: 0) {
                    Color.clear.frame(width: rulesSelected ? half : 0, height: 0)
                    Capsule().fill(m.accent.opacity(m.dark ? 0.23 : 0.15))
                        .frame(width: max(0, half - 6), height: 32)
                        .frame(width: half, height: 38)
                    Spacer(minLength: 0)
                }
                .animation(reduceTabMotion ? nil : .spring(response: 0.28, dampingFraction: 0.88), value: rulesSelected)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

                HStack(spacing: 0) {
                    tabItem("卦例", width: half, on: !rulesSelected) {
                        s.tab = "cases"; s.detailId = ""; s.menuId = ""; s.ruleId = ""
                    }
                    tabItem("准则 \(s.rules.count)", width: half, on: rulesSelected) {
                        s.tab = "rules"; s.detailId = ""; s.menuId = ""; s.ruleId = ""; s.exitSelect()
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .frame(height: 38)
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private var tabTrack: some View {
        if #available(iOS 26.0, *) {
            Color.clear.glassEffect(.regular, in: Capsule())
        } else {
            Capsule().fill(m.ctl)
        }
    }

    private func tabItem(_ label: String, width: CGFloat, on: Bool, tap: @escaping () -> Void) -> some View {
        Button(action: {
            if !on { haptic(.light) }
            tap()
        }) {
            Text(label)
                .font(.system(size: 13.5, weight: on ? .medium : .regular))
                .foregroundColor(on ? m.ink : m.dim2)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 6)
                .frame(width: width, height: 38)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func emptyState(_ title: String, detail: String, button: String? = nil,
                            action: @escaping () -> Void = {}) -> some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                Path { path in
                    path.move(to: CGPoint(x: 4, y: 27))
                    path.addCurve(to: CGPoint(x: 34, y: 9), control1: CGPoint(x: 18, y: 27), control2: CGPoint(x: 21, y: 9))
                    path.addCurve(to: CGPoint(x: 64, y: 19), control1: CGPoint(x: 47, y: 9), control2: CGPoint(x: 50, y: 19))
                }
                .stroke(m.accent.opacity(0.35), lineWidth: 1)
                Circle().fill(m.accent.opacity(0.6)).frame(width: 3.4, height: 3.4).position(x: 12, y: 24)
                Circle().fill(m.accent).frame(width: 5, height: 5).position(x: 34, y: 9)
                Circle().fill(m.accent.opacity(0.63)).frame(width: 3.2, height: 3.2).position(x: 57, y: 18)
            }
            .frame(width: 68, height: 34)
            .accessibilityHidden(true)
            Text(title)
                .font(.system(size: 18, weight: .semibold, design: .serif))
                .kerning(1)
                .foregroundColor(m.ink)
                .padding(.top, 10)
            Text(detail)
                .font(.system(size: 12.5))
                .lineSpacing(5)
                .foregroundColor(m.dim)
                .multilineTextAlignment(.center)
                .padding(.top, 7)
            if let button {
                Button(action: action) {
                    Text(button)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(m.accent)
                        .padding(.horizontal, 12)
                        .frame(height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.top, 6)
            }
        }
        .padding(.top, 42)
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var body_list: some View {
        if s.tab == "rules" {
            rulesList
        } else if s.filtered.isEmpty {
            if s.q.trimmingCharacters(in: .whitespaces).isEmpty {
                emptyState("还没有卦例", detail: "起卦后，卦例会自动记在这里。")
            } else {
                emptyState("没找到匹配的卦例", detail: "换个关键词，或查看全部卦例。", button: "清除搜索") {
                    s.q = ""
                }
            }
            Spacer(minLength: 0)
        } else {
            let groups = s.grouped()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(groups.enumerated()), id: \.element.id) { idx, g in
                        HStack(alignment: .center, spacing: 8) {
                            Text(dayLabel(g.id))
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(m.dim2)
                            Spacer(minLength: 0)
                            if idx == 0 {
                                Button(action: {
                                    haptic(.light)
                                    if s.selecting { s.exitSelect() } else { s.enterSelect() }
                                }) {
                                    if s.selecting {
                                        Text("完成")
                                            .font(.system(size: 13, weight: .medium))
                                            .foregroundColor(m.accent)
                                            .padding(.horizontal, 4)
                                            .frame(height: 26)
                                            .contentShape(Rectangle())
                                    } else {
                                        MultiSelectGlyph(color: m.dim2)
                                            .frame(width: 17, height: 15)
                                            .frame(width: 32, height: 26, alignment: .trailing)
                                            .contentShape(Rectangle())
                                    }
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(s.selecting ? "完成多选" : "多选")
                            }
                        }
                        .padding(.leading, 20)
                        .padding(.trailing, 18)
                        .padding(.top, 18)
                        .padding(.bottom, 6)
                        ForEach(g.rows) { r in
                            RecRowView(m: m, s: s, r: r, reduceMotion: reduceTabMotion)
                                .transition(
                                    reduceTabMotion
                                        ? .opacity
                                        : .asymmetric(
                                            insertion: .opacity,
                                            removal: .opacity
                                                .combined(with: .scale(scale: 0.94))
                                                .combined(with: .move(edge: .leading))
                                        )
                                )
                        }
                    }
                    Spacer(minLength: 24)
                }
                .animation(reduceTabMotion ? nil : .spring(response: 0.32, dampingFraction: 0.86), value: s.recs)
            }
            .simultaneousGesture(TapGesture().onEnded {
                if s.menuId != "" && Date() > s.suppressUntil { s.menuId = "" }
                if s.swipeId != "" { s.swipeId = "" }
                if searchFocused { xlrEndEditing() }
            })
        }
    }

    private var rulesList: some View {
        Group {
            if s.rules.isEmpty {
                emptyState("还没有准则", detail: "只有你确认的复盘，才会写入准则。", button: "返回卦例") {
                    s.tab = "cases"
                }
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(s.rules.enumerated()), id: \.element.id) { i, r in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(r.rule)
                                    .font(.system(size: 15, weight: .regular))
                                    .lineSpacing(4)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                    .foregroundColor(m.ink)
                                Text("第 \(i + 1) 条 · \(r.at)\(r.gua.isEmpty ? "" : " · " + r.gua)")
                                    .font(.system(size: 11.5))
                                    .foregroundColor(m.dim2)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 12)
                            .contentShape(Rectangle())
                            .onTapGesture { s.ruleId = r.id }
                            Rectangle().fill(m.line.opacity(0.5)).frame(height: 0.5)
                                .padding(.leading, 20)
                        }
                    }
                }
            }
        }
    }

    private func groupedOld() -> [(String, [DrawerModel.RecItem])] {
        var order: [String] = []
        var map: [String: [DrawerModel.RecItem]] = [:]
        for r in s.filtered {
            let day = r.t.count >= 10 ? String(r.t.prefix(10)) : r.t
            if map[day] == nil { order.append(day); map[day] = [] }
            map[day]?.append(r)
        }
        return order.map { ($0, map[$0] ?? []) }
    }
}

/// 多选图标（两枚小圆点 + 两条短横线，对应参考图右侧样式）
private struct MultiSelectGlyph: View {
    let color: Color
    var body: some View {
        Canvas { ctx, size in
            let r = min(size.height * 0.17, 2.5)
            let cx = r + 0.8
            let y1 = size.height * 0.27
            let y2 = size.height * 0.73
            let lw: CGFloat = 1.35
            for y in [y1, y2] {
                let circle = Path(ellipseIn: CGRect(x: cx - r, y: y - r, width: r * 2, height: r * 2))
                ctx.stroke(circle, with: .color(color), lineWidth: lw)
                var line = Path()
                line.move(to: CGPoint(x: cx + r + 3.2, y: y))
                line.addLine(to: CGPoint(x: size.width - 0.8, y: y))
                ctx.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: lw, lineCap: .round))
            }
        }
    }
}

// MARK: - 一行

private struct RecRowView: View {
    @ObservedObject var m: AskCardModel
    @ObservedObject var s: DrawerModel
    let r: DrawerModel.RecItem
    let reduceMotion: Bool

    private var titleText: String {
        r.q.isEmpty ? "未命名卦例" : r.q
    }

    var body: some View {
        RecRowNativeCell(
            title: titleText,
            showDot: r.fb == "对",
            selecting: s.selecting,
            selected: s.selectedIds.contains(r.id),
            dark: m.dark,
            ink: UIColor(m.ink),
            dim2: UIColor(m.dim2),
            accent: UIColor(m.accent),
            onTap: { s.detailId = r.id },
            onToggleSelect: {
                haptic(.light)
                s.toggleSelect(r.id)
            },
            onStartSelect: {
                haptic(.light)
                s.enterSelect(initialId: r.id)
            },
            onOpen: { s.detailId = r.id },
            onMarkYes: { s.act("fb", "\(r.id)|对") },
            onMarkNo: { s.act("fb", "\(r.id)|错"); s.detailId = r.id },
            onCopy: { UIPasteboard.general.string = r.duanci },
            onDelete: {
                haptic(.medium)
                withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.86)) {
                    s.recs.removeAll { $0.id == r.id }
                }
                s.act("del", r.id)
            }
        )
        .frame(maxWidth: .infinity)
        .frame(height: 46)
    }
}

/// 纯原生单行条目（普通态 100% 透明无框；长按浮起瞬间由 UIPreviewParameters 衬上实心纯净胶囊，
/// 阴影只落胶囊外、绝不透进字后发糊；且 previewProvider 为 nil，原地弹出原生液态玻璃菜单、绝不拖拽）
private struct RecRowNativeCell: UIViewRepresentable {
    let title: String
    let showDot: Bool
    let selecting: Bool
    let selected: Bool
    let dark: Bool
    let ink: UIColor
    let dim2: UIColor
    let accent: UIColor
    let onTap: () -> Void
    let onToggleSelect: () -> Void
    let onStartSelect: () -> Void
    let onOpen: () -> Void
    let onMarkYes: () -> Void
    let onMarkNo: () -> Void
    let onCopy: () -> Void
    let onDelete: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> RecRowHostView {
        let v = RecRowHostView()
        v.coordinator = context.coordinator
        v.configure(title: title, showDot: showDot, selecting: selecting, selected: selected,
                    dark: dark, ink: ink, dim2: dim2, accent: accent, animated: false)
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap))
        tap.cancelsTouchesInView = false
        v.addGestureRecognizer(tap)
        let menu = UIContextMenuInteraction(delegate: context.coordinator)
        v.addInteraction(menu)
        return v
    }

    func updateUIView(_ uiView: RecRowHostView, context: Context) {
        context.coordinator.parent = self
        uiView.coordinator = context.coordinator
        uiView.configure(title: title, showDot: showDot, selecting: selecting, selected: selected,
                         dark: dark, ink: ink, dim2: dim2, accent: accent, animated: true)
    }

    final class RecRowHostView: UIView {
        weak var coordinator: Coordinator?
        private let pressBg = UIView()
        private let checkBox = UIView()
        private let checkMark = UIImageView()
        private let label = UILabel()
        private let dot = UIView()
        private var labelLeading: NSLayoutConstraint!
        private var wasSelecting = false
        private var isDark = false
        private var inkColor: UIColor = .label

        override init(frame: CGRect) {
            super.init(frame: frame)
            backgroundColor = .clear
            isOpaque = false

            pressBg.backgroundColor = .clear
            pressBg.layer.cornerRadius = 14
            if #available(iOS 13.0, *) { pressBg.layer.cornerCurve = .continuous }
            pressBg.isUserInteractionEnabled = false
            pressBg.translatesAutoresizingMaskIntoConstraints = false
            addSubview(pressBg)

            checkBox.layer.cornerRadius = 10
            checkBox.layer.borderWidth = 1.5
            checkBox.isUserInteractionEnabled = false
            checkBox.translatesAutoresizingMaskIntoConstraints = false
            checkBox.alpha = 0
            addSubview(checkBox)

            let cfg = UIImage.SymbolConfiguration(pointSize: 10.5, weight: .bold)
            checkMark.image = UIImage(systemName: "checkmark", withConfiguration: cfg)
            checkMark.tintColor = .white
            checkMark.contentMode = .scaleAspectFit
            checkMark.isUserInteractionEnabled = false
            checkMark.translatesAutoresizingMaskIntoConstraints = false
            checkMark.isHidden = true
            checkBox.addSubview(checkMark)

            label.font = UIFont.systemFont(ofSize: 16, weight: .regular)
            label.numberOfLines = 1
            label.lineBreakMode = .byTruncatingTail
            label.translatesAutoresizingMaskIntoConstraints = false
            addSubview(label)

            dot.layer.cornerRadius = 2.5
            dot.isUserInteractionEnabled = false
            dot.translatesAutoresizingMaskIntoConstraints = false
            addSubview(dot)

            labelLeading = label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20)

            NSLayoutConstraint.activate([
                pressBg.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
                pressBg.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
                pressBg.topAnchor.constraint(equalTo: topAnchor, constant: 2),
                pressBg.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2),

                checkBox.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
                checkBox.centerYAnchor.constraint(equalTo: centerYAnchor),
                checkBox.widthAnchor.constraint(equalToConstant: 20),
                checkBox.heightAnchor.constraint(equalToConstant: 20),

                checkMark.centerXAnchor.constraint(equalTo: checkBox.centerXAnchor),
                checkMark.centerYAnchor.constraint(equalTo: checkBox.centerYAnchor),

                labelLeading,
                label.centerYAnchor.constraint(equalTo: centerYAnchor),
                label.trailingAnchor.constraint(lessThanOrEqualTo: dot.leadingAnchor, constant: -8),

                dot.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
                dot.centerYAnchor.constraint(equalTo: centerYAnchor),
                dot.widthAnchor.constraint(equalToConstant: 5),
                dot.heightAnchor.constraint(equalToConstant: 5),
            ])
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        func configure(title: String, showDot: Bool, selecting: Bool, selected: Bool,
                       dark: Bool, ink: UIColor, dim2: UIColor, accent: UIColor, animated: Bool) {
            isDark = dark
            inkColor = ink
            label.text = title
            label.textColor = ink
            dot.backgroundColor = accent.withAlphaComponent(0.75)
            dot.isHidden = !showDot

            checkBox.backgroundColor = selected ? accent : .clear
            checkBox.layer.borderColor = (selected ? accent : dim2.withAlphaComponent(0.6)).cgColor
            checkMark.isHidden = !selected

            let modeChanged = selecting != wasSelecting
            wasSelecting = selecting
            labelLeading.constant = selecting ? 48 : 20
            if animated && modeChanged {
                UIView.animate(withDuration: 0.2, delay: 0, options: [.curveEaseOut, .beginFromCurrentState]) {
                    self.checkBox.alpha = selecting ? 1 : 0
                    self.layoutIfNeeded()
                }
            } else {
                checkBox.alpha = selecting ? 1 : 0
            }
        }

        func setPressed(_ on: Bool) {
            let target = on ? inkColor.withAlphaComponent(isDark ? 0.11 : 0.055) : .clear
            UIView.animate(withDuration: on ? 0.08 : 0.16) {
                self.pressBg.backgroundColor = target
            }
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            super.touchesBegan(touches, with: event)
            setPressed(true)
        }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            super.touchesEnded(touches, with: event)
            setPressed(false)
        }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            super.touchesCancelled(touches, with: event)
            setPressed(false)
        }
    }

    final class Coordinator: NSObject, UIContextMenuInteractionDelegate {
        var parent: RecRowNativeCell
        init(_ parent: RecRowNativeCell) { self.parent = parent }

        @objc func handleTap() {
            if parent.selecting {
                parent.onToggleSelect()
            } else {
                parent.onTap()
            }
        }

        func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                    configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
            if parent.selecting { return nil }
            if let host = interaction.view as? RecRowHostView {
                host.setPressed(false)
            }
            return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
                guard let self = self else { return UIMenu() }
                let open = UIAction(title: "看这一卦", image: UIImage(systemName: "doc.text.magnifyingglass")) { _ in
                    self.parent.onOpen()
                }
                let yes = UIAction(title: "应验", image: UIImage(systemName: "checkmark.circle")) { _ in
                    self.parent.onMarkYes()
                }
                let no = UIAction(title: "没应验", image: UIImage(systemName: "xmark.circle")) { _ in
                    self.parent.onMarkNo()
                }
                let copy = UIAction(title: "复制断辞", image: UIImage(systemName: "doc.on.doc")) { _ in
                    self.parent.onCopy()
                }
                let multi = UIAction(title: "多选", image: UIImage(systemName: "checklist")) { _ in
                    self.parent.onStartSelect()
                }
                let del = UIAction(title: "删除", image: UIImage(systemName: "trash"), attributes: .destructive) { _ in
                    self.parent.onDelete()
                }
                let delGroup = UIMenu(title: "", options: .displayInline, children: [del])
                return UIMenu(title: "", children: [open, yes, no, copy, multi, delGroup])
            }
        }

        private func makePreview(for interaction: UIContextMenuInteraction) -> UITargetedPreview? {
            guard let view = interaction.view, view.window != nil else { return nil }
            let params = UIPreviewParameters()
            params.backgroundColor = parent.dark
                ? UIColor(white: 0.20, alpha: 1.0)
                : UIColor.white
            let rect = view.bounds.insetBy(dx: 8, dy: 0)
            params.visiblePath = UIBezierPath(roundedRect: rect, cornerRadius: 20)
            return UITargetedPreview(view: view, parameters: params)
        }

        func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                    previewForHighlightingMenuWithConfiguration configuration: UIContextMenuConfiguration) -> UITargetedPreview? {
            makePreview(for: interaction)
        }

        func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                    previewForDismissingMenuWithConfiguration configuration: UIContextMenuConfiguration) -> UITargetedPreview? {
            makePreview(for: interaction)
        }
    }
}

private struct RecMenu: View {
    @ObservedObject var m: AskCardModel
    var hasModel: Bool
    var onOpen: () -> Void
    var onYes: () -> Void
    var onNo: () -> Void
    var onFollow: () -> Void
    var onCopy: () -> Void
    var onDelete: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            item("看这一卦", action: onOpen)
            sep
            item("应验", action: onYes)
            sep
            item("没应验", action: onNo)
            sep
            item("接着问", action: onFollow, disabled: !hasModel)
            sep
            item("复制断辞", action: onCopy)
            sep
            item("删除", action: onDelete, danger: true)
        }
        .frame(width: 148)
        /* 原生菜单的质感：iOS 26+ 走液态玻璃，低版本保留毛玻璃 + 细描边 + 投影 */
        .background {
            LiquidGlassSurface(
                shape: RoundedRectangle(cornerRadius: 13, style: .continuous),
                tint: m.surface.opacity(m.dark ? 0.22 : 0.16),
                strokeColor: Color.white.opacity(m.dark ? 0.12 : 0.35),
                strokeWidth: 0.6
            )
        }
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        .shadow(color: .black.opacity(0.22), radius: 16, y: 8)
    }

    private var sep: some View {
        Rectangle().fill(m.line.opacity(0.7)).frame(width: 148, height: 0.5)
    }

    private func item(_ t: String, action: @escaping () -> Void, danger: Bool = false,
                      disabled: Bool = false) -> some View {
        Button(action: {
            if disabled { return }
            haptic(.light)
            action()
        }) {
            HStack(spacing: 0) {
                Text(t)
                    .font(.system(size: 13))
                    .foregroundColor(danger ? Color(.sRGB, red: 0.78, green: 0.22, blue: 0.18)
                                     : (disabled ? m.dim2 : m.ink))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .frame(width: 148, height: 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(DrawerPressButtonStyle(ink: m.ink))
    }
}

private struct DrawerPressButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var ink: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(ink.opacity(configuration.isPressed ? 0.06 : 0))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// 轻触反馈（跟 Kuikly 那版的 Platform.haptic 对齐）
private func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
    let g = UIImpactFeedbackGenerator(style: style)
    g.prepare()
    g.impactOccurred()
}

// MARK: - 准则详情

private struct RuleDetailView: View {
    @ObservedObject var m: AskCardModel
    @ObservedObject var s: DrawerModel
    let r: DrawerModel.RuleItem

    private func secLabel(_ t: String) -> some View {
        Text(t)
            .font(.system(size: 11.5, weight: .semibold))
            .kerning(1.8)
            .foregroundColor(m.ink.opacity(0.72))
            .padding(.bottom, 7)
    }

    private func hr() -> some View {
        VStack(spacing: 0) {
            Spacer().frame(height: 15)
            Rectangle().fill(m.line.opacity(0.55)).frame(height: 1)
            Spacer().frame(height: 15)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Button {
                    haptic(.light)
                    s.ruleId = ""
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11.5, weight: .medium))
                        Text("返回准则").font(.system(size: 12.5))
                    }
                    .foregroundColor(m.ink)
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .liquidGlass(
                        in: Capsule(),
                        interactive: true,
                        fallbackFill: m.ctl,
                        strokeColor: m.edge.opacity(0.5),
                        strokeWidth: 0.6
                    )
                }
                .buttonStyle(.plain)
                Spacer()
                Text("准则详情").font(.system(size: 11.5)).foregroundColor(m.dim2)
            }
            .padding(.horizontal, 14)
            .padding(.top, 54)
            .padding(.bottom, 10)
            Rectangle().fill(m.line).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    secLabel("结论")
                    Text(r.rule).font(.system(size: 14.5)).lineSpacing(6)
                    hr()
                    secLabel("依据")
                    Text(r.why.isEmpty ? "这条没留下依据。" : r.why)
                        .font(.system(size: 12.5)).lineSpacing(5)
                        .foregroundColor(r.why.isEmpty ? m.dim2 : m.dim)
                    hr()
                    secLabel("来源")
                    if !r.gua.isEmpty {
                        Text("这一卦：\(r.gua)").font(.system(size: 12.5)).foregroundColor(m.dim)
                    }
                    if !r.q.isEmpty {
                        Text("所问：\(r.q)").font(.system(size: 12.5)).foregroundColor(m.dim)
                            .padding(.top, 4)
                    }
                    Text("记于 \(r.at)").font(.system(size: 10.5)).foregroundColor(m.dim2)
                        .padding(.top, 6)
                    hr()
                    Text("删掉这条准则")
                        .font(.system(size: 13))
                        .foregroundColor(Color(.sRGB, red: 0.72, green: 0.20, blue: 0.16))
                        .frame(height: 34)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            s.act("ruleDel", r.id)
                            s.ruleId = ""
                        }
                    Spacer().frame(height: 24)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }
        }
    }
}

// MARK: - 详情

/// 详情视图底边在全局坐标里的位置（量键盘压上来多少用）
private struct DetailBottomKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// 「点抽屉任意地方收键盘」：挂一个 window 级的 tap。
/// 为什么不用 SwiftUI 的 onTapGesture：这层是自绘界面，输入控件（UITextView）与面板上的
/// 手势都会把它吃掉，实测点哪都收不回来。
/// 落在输入框 / 按钮上的那一下直接放过 —— 否则点一下输入框自己就把键盘收了。
final class TapOutsideToDismiss: NSObject, UIGestureRecognizerDelegate {
    static let shared = TapOutsideToDismiss()
    private var rec: UITapGestureRecognizer?

    func install() {
        guard rec == nil else { return }
        guard let win = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .flatMap({ $0.windows })
            .first(where: { $0.isKeyWindow }) ?? UIApplication.shared.windows.first
        else { return }
        let r = UITapGestureRecognizer(target: self, action: #selector(fire))
        r.cancelsTouchesInView = false      /* 底下那一行/那颗按钮照旧收到这一下 */
        r.delegate = self
        win.addGestureRecognizer(r)
        rec = r
    }

    func remove() {
        let r = rec
        rec = nil
        /* 下一拍再摘：可能正是在它自己的 action 里被叫到的 */
        DispatchQueue.main.async { if let r = r { r.view?.removeGestureRecognizer(r) } }
    }

    @objc private func fire() { xlrEndEditing() }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        var v = touch.view
        while let cur = v {
            if cur is UITextView || cur is UITextField || cur is UIControl { return false }
            v = cur.superview
        }
        return true
    }
}

private struct RecDetailView: View {
    @ObservedObject var m: AskCardModel
    @ObservedObject var s: DrawerModel
    let r: DrawerModel.RecItem
    @State private var note: String = ""
    @State private var followQ: String = ""
    @State private var followBusy = false
    /* 上一段流式答案：数据落库回来的那一两拍先顶住，别让它「闪一下没了」 */
    @State private var lastAns = ""
    /* 键盘高度：底部输入栏要跟着顶上去（这块是自绘层，系统不会替我们避让） */
    @State private var kbH: CGFloat = 0
    /* 键盘顶边（屏幕坐标）与本详情视图底边（全局坐标）：两者相减 = 键盘实际盖住本视图多少。
       不拿「屏高 - 键盘」硬算，也不猜安全区 —— 面板是不是铺到屏幕底、有没有下巴，都自动对上。 */
    @State private var kbTop: CGFloat = UIScreen.main.bounds.height
    @State private var detailBottom: CGFloat = 0
    /* 面板底部已经在安全区里了：只用「键盘高 - 安全区」补差，别多顶一截 */
    private var safeBottom: CGFloat {
        (UIApplication.shared.windows.first?.safeAreaInsets.bottom) ?? 0
    }
    /* 「实际情况」那个多行框有没有在编辑 */
    @State private var noteFocused = false
    /* 键盘盖住本视图的量（正数才是真的挡住了） */
    private var kbOverlap: CGFloat { max(0, detailBottom - kbTop) }
    @State private var reviewAsked = false
    @State private var askReview = false
    /* 刚发出去、还没回写成 thread 的那一问（先显示出来，别让界面像没反应） */
    @State private var pendingQ = ""

    /* 把「实际情况」那个框滚到可视区底部（等键盘那套动画走完再滚，早了会滚到半截布局上） */
    private func scrollNote(_ sp: ScrollViewProxy, after: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + after) {
            withAnimation(.easeOut(duration: 0.24)) { sp.scrollTo("noteField", anchor: .bottom) }
        }
    }

    /* 发一句追问：输入框回车（.onSubmit）和「发送」按钮都走这里 */
    private func sendFollow() {
        let q = followQ.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !followBusy else { return }
        followBusy = true
        pendingQ = q
        s.act("follow", "\(r.id)|\(q)")
        followQ = ""
    }

    private var guaMain: String {
        let raw = r.gua.trimmingCharacters(in: .whitespacesAndNewlines)
        if let idx = raw.firstIndex(of: "\u{3000}") {
            let head = String(raw[..<idx]).trimmingCharacters(in: .whitespaces)
            if !head.isEmpty { return head }
        }
        return raw.isEmpty ? "—" : raw
    }

    private var guaMetaLine: String {
        let raw = r.gua.trimmingCharacters(in: .whitespacesAndNewlines)
        let zi: String = {
            if let idx = raw.firstIndex(of: "\u{3000}") {
                return String(raw[raw.index(after: idx)...]).trimmingCharacters(in: .whitespaces)
            }
            return ""
        }()
        let cat = r.cat.isEmpty ? "通用" : r.cat
        let timeShort = r.t.count >= 16
            ? String(r.t.dropFirst(5).prefix(11)).replacingOccurrences(of: "-", with: "/")
            : r.t
        return [zi, cat, timeShort].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func detailEyebrow(_ title: String) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .kerning(1.4)
                .foregroundColor(m.dim2)
            Rectangle()
                .fill(m.line.opacity(0.45))
                .frame(height: 0.5)
        }
    }

    var body: some View {
        let okColor = Color(.sRGB, red: 0.24, green: 0.50, blue: 0.36)
        let showFollowBar = (r.ans == "model" && !noteFocused)
        let followReady = !followQ.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        ZStack(alignment: .top) {
            ScrollViewReader { sp in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    /* 卷首题头：衬线主标题 + 三宫印记（与全文共享同一条 18pt 左右边线） */
                    SelectableBodyText(r.q.isEmpty ? "未填写所问" : r.q, size: 20, color: m.ink, spacing: 6, weight: .semibold, serif: true)
                    if !r.bg.isEmpty {
                        HStack(alignment: .center, spacing: 10) {
                            RoundedRectangle(cornerRadius: 2)
                                .fill(m.accent.opacity(0.65))
                                .frame(width: 2)
                            SelectableBodyText(r.bg, size: 12.5, color: m.dim, spacing: 5)
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(m.ink.opacity(m.dark ? 0.07 : 0.032))
                        )
                        .padding(.top, 12)
                    }

                    /* 三宫印记（无内缩盒子，与标题和断辞严格左对齐） */
                    HStack(alignment: .center, spacing: 8) {
                        VStack(alignment: .leading, spacing: 4) {
                            SelectableBodyText(guaMain, size: 15.5, color: m.ink, spacing: 4, weight: .medium, serif: true)
                            if !guaMetaLine.isEmpty {
                                Text(guaMetaLine)
                                    .font(.system(size: 11.5))
                                    .foregroundColor(m.dim2)
                                    .lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        if r.fb == "对" || r.fb == "错" {
                            let isOk = r.fb == "对"
                            let badgeColor = isOk ? okColor : s.accentColorRed
                            Text(isOk ? "应验" : "未验")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundColor(badgeColor)
                                .padding(.horizontal, 9)
                                .frame(height: 22)
                                .background(
                                    Capsule()
                                        .fill(badgeColor.opacity(m.dark ? 0.16 : 0.10))
                                )
                                .overlay(
                                    Capsule()
                                        .strokeBorder(badgeColor.opacity(m.dark ? 0.34 : 0.25), lineWidth: 0.5)
                                )
                        }
                    }
                    .padding(.top, 12)

                    if !r.draftState.isEmpty { readingDraft }

                    /* 断辞阅读区 */
                    detailEyebrow("断辞")
                        .padding(.top, 20)
                        .padding(.bottom, 10)
                    if r.duanci.isEmpty {
                        Text("这一卦没出过断辞。").font(.system(size: 12)).foregroundColor(m.dim2)
                    } else {
                        DocBlocksView(m: m, raw: r.duanci, bigFirst: r.ans != "model", selectable: true, compact: true)
                    }

                    /* ---- 追问：有才显示（顺序：断辞 → 追问 → 复盘印证） ---- */
                    if !r.thread.isEmpty || followBusy {
                        detailEyebrow(r.thread.isEmpty ? "追问" : "追问（\(r.thread.count + (followBusy ? 1 : 0))）")
                            .padding(.top, 24)
                            .padding(.bottom, 10)
                        ForEach(Array(r.thread.enumerated()), id: \.offset) { _, p in
                            VStack(alignment: .leading, spacing: 5) {
                                HStack(alignment: .top, spacing: 0) {
                                    Text("问 · ").font(.system(size: 12.5, weight: .medium)).foregroundColor(m.accent)
                                    SelectableBodyText(p.count > 0 ? p[0] : "", size: 12.5, color: m.ink, spacing: 4, weight: .medium)
                                }
                                if p.count > 1 {
                                    SelectableBodyText(p[1], size: 12.5, color: m.dim, spacing: 5)
                                }
                            }
                            .padding(.horizontal, 13)
                            .padding(.vertical, 10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(m.ink.opacity(m.dark ? 0.065 : 0.03))
                            )
                            .padding(.bottom, 8)
                        }
                        if followBusy {
                            VStack(alignment: .leading, spacing: 5) {
                                HStack(alignment: .top, spacing: 0) {
                                    Text("问 · ").font(.system(size: 12.5, weight: .medium)).foregroundColor(m.accent)
                                    SelectableBodyText(pendingQ, size: 12.5, color: m.ink, spacing: 4, weight: .medium)
                                }
                                if s.live.isEmpty {
                                    WaitingPhrase(color: m.ink).padding(.top, 4)
                                } else {
                                    SelectableBodyText(s.live, size: 12.5, color: m.dim, spacing: 5)
                                }
                            }
                            .padding(.horizontal, 13)
                            .padding(.vertical, 10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(m.ink.opacity(m.dark ? 0.065 : 0.03))
                            )
                            .padding(.bottom, 8)
                        }
                    }

                    /* 「复盘印证」同级章节（去掉内嵌小卡片外壳，与断辞左右严格齐边） */
                    detailEyebrow("复盘印证")
                        .padding(.top, 24)
                        .padding(.bottom, 8)
                    Text("这一卦的断辞（连追问一起）算不算应验")
                        .font(.system(size: 11.5))
                        .foregroundColor(m.dim2)
                        .padding(.bottom, 12)

                    HStack(spacing: 8) {
                        let okOn = r.fb == "对"
                        let errOn = r.fb == "错"
                        Button {
                            haptic(.light)
                            s.act("fb", "\(r.id)|对")
                        } label: {
                            Text(okOn ? "应验 ✓" : "应验")
                                .font(.system(size: 12.5, weight: okOn ? .semibold : .medium))
                                .foregroundColor(okOn ? okColor : m.dim)
                                .frame(maxWidth: .infinity)
                                .frame(height: 36)
                                .background(
                                    Capsule().fill(
                                        okOn
                                            ? okColor.opacity(m.dark ? 0.20 : 0.12)
                                            : m.ink.opacity(m.dark ? 0.07 : 0.038)
                                    )
                                )
                                .overlay(
                                    Capsule().strokeBorder(
                                        okOn
                                            ? okColor.opacity(m.dark ? 0.42 : 0.34)
                                            : m.line.opacity(0.65),
                                        lineWidth: 0.6
                                    )
                                )
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)

                        Button {
                            haptic(.light)
                            s.act("fb", "\(r.id)|错")
                        } label: {
                            Text(errOn ? "没应验 ✓" : "没应验")
                                .font(.system(size: 12.5, weight: errOn ? .semibold : .medium))
                                .foregroundColor(errOn ? s.accentColorRed : m.dim)
                                .frame(maxWidth: .infinity)
                                .frame(height: 36)
                                .background(
                                    Capsule().fill(
                                        errOn
                                            ? s.accentColorRed.opacity(m.dark ? 0.20 : 0.11)
                                            : m.ink.opacity(m.dark ? 0.07 : 0.038)
                                    )
                                )
                                .overlay(
                                    Capsule().strokeBorder(
                                        errOn
                                            ? s.accentColorRed.opacity(m.dark ? 0.42 : 0.32)
                                            : m.line.opacity(0.65),
                                        lineWidth: 0.6
                                    )
                                )
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.bottom, 12)

                    ZStack(alignment: .topLeading) {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(m.ink.opacity(m.dark ? 0.08 : 0.038))
                        if note.isEmpty {
                            Text("写下实际结果，便于日后复盘…")
                                .font(.system(size: 12.5))
                                .foregroundColor(m.dim2)
                                .padding(.horizontal, 12)
                                .padding(.top, 11)
                                .allowsHitTesting(false)
                        }
                        GrowingTextView(text: $note, fontSize: 13, lineHeight: 20,
                                        color: UIColor(m.ink), maxLines: 4,
                                        onHeight: { _ in }, showsDoneBar: true,
                                        onFocus: { f in noteFocused = f })
                            .frame(height: 76)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                    }
                    .frame(height: 88)
                    .id("noteField")
                    .onChange(of: note) { _ in s.act("note", "\(r.id)|\(note)") }

                    /* ---- 复盘（标了「没应验」且已有复盘或已接模型时才出现；未接模型时与「应验」保持一致不写说明） ---- */
                    if r.fb == "错" {
                        if !r.rv.isEmpty {
                            Spacer().frame(height: 12)
                            SelectableBodyText(r.rv, size: 12.5, color: m.ink, spacing: 6)
                            Spacer().frame(height: 8)
                            HStack(spacing: 8) {
                                setBtn("写入准则", primary: true) { s.act("ruleAdd", r.id); s.tab = "rules" }
                                setBtn("算了，不记", primary: false) { s.act("ruleDrop", r.id) }
                            }
                            Spacer().frame(height: 6)
                            Text("写入后，以后每次解卦都会一并交给模型")
                                .font(.system(size: 10.5)).foregroundColor(m.dim2)
                        } else if !s.noModel {
                            Spacer().frame(height: 12)
                            if !r.rvErr.isEmpty {
                                Text(r.rvErr).font(.system(size: 10.5)).foregroundColor(s.accentColorRed)
                                Spacer().frame(height: 6)
                                setBtn("重新复盘", primary: false) { s.act("review", r.id) }
                            } else if !r.note.isEmpty {
                                Group {
                                    if s.live.isEmpty {
                                        Text("复盘进行中…").font(.system(size: 10.5)).foregroundColor(m.dim2)
                                    } else {
                                        SelectableBodyText(s.live, size: 12.5, color: m.ink, spacing: 6)
                                    }
                                }
                                .onAppear {
                                    if !reviewAsked { reviewAsked = true; s.act("review", r.id) }
                                }
                            } else if !s.live.isEmpty {
                                SelectableBodyText(s.live, size: 12.5, color: m.ink, spacing: 6)
                            } else {
                                setBtn("复盘这一卦", primary: false) { askReview = true }
                            }
                        }
                    }

                    /* 不是模型解的：底部没有输入栏，在这里说明一句 */
                    if r.ans != "model" {
                        detailEyebrow("接着问")
                            .padding(.top, 22)
                            .padding(.bottom, 8)
                        Text("用模型解过这一卦之后，这里就能接着问。")
                            .font(.system(size: 11.5)).foregroundColor(m.dim2)
                    }

                    Spacer().frame(height: showFollowBar ? (80 + safeBottom) : (32 + safeBottom))
                }
                .padding(.horizontal, 18)
                .padding(.top, 102)
                /* 点详情里的空白处：收输入法 */
                .background(
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { xlrEndEditing() }
                )
            }
            /* 键盘起来时把「可视区」底边裁到键盘之上（这块是自绘层，系统不会替我们避让），
               再把「实际情况」那个框滚到可视区底部 ⇒ 输入框跟页面一起抬上来。
               ：键盘弹出来了，输入框却压在键盘底下、页面一动不动。 */
            .padding(.bottom, noteFocused ? kbOverlap : 0)
            .onChange(of: noteFocused) { f in
                if f { scrollNote(sp, after: 0.28) }
            }
            .onChange(of: kbOverlap) { _ in
                if noteFocused { scrollNote(sp, after: 0.28) }
            }
            }

            /* 顶部柔和渐隐遮罩 + 悬浮玻璃顶栏：滚动时文字自然淡入玻璃下方，不再被水平硬切 */
            LinearGradient(
                colors: [m.surface, m.surface.opacity(0.88), m.surface.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 108)
            .allowsHitTesting(false)

            LiquidGlassContainer(spacing: 8) {
                HStack(spacing: 8) {
                    Button {
                        haptic(.light)
                        xlrEndEditing()
                        s.detailId = ""
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 11.5, weight: .medium))
                            Text("返回").font(.system(size: 12.5, weight: .medium))
                        }
                        .foregroundColor(m.ink)
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .liquidGlass(
                            in: Capsule(),
                            interactive: true,
                            fallbackFill: m.ctl,
                            strokeColor: m.edge.opacity(0.5),
                            strokeWidth: 0.6
                        )
                    }
                    .buttonStyle(.plain)

                    Spacer(minLength: 0)

                    if kbOverlap > 0 || noteFocused {
                        Button {
                            haptic(.light)
                            xlrEndEditing()
                        } label: {
                            Text("收起")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(m.accent)
                                .padding(.horizontal, 11)
                                .frame(height: 32)
                                .liquidGlass(
                                    in: Capsule(),
                                    interactive: true,
                                    fallbackFill: m.ctl,
                                    strokeColor: m.edge.opacity(0.5),
                                    strokeWidth: 0.6
                                )
                        }
                        .buttonStyle(.plain)
                    }

                    HStack(spacing: 0) {
                        Button {
                            haptic(.light)
                            xlrEndEditing()
                            s.act("copy", r.id)
                        } label: {
                            Image(systemName: "doc.on.doc")
                                .font(.system(size: 12.5, weight: .regular))
                                .foregroundColor(m.dim)
                                .frame(width: 34, height: 32)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Rectangle()
                            .fill(m.line.opacity(0.7))
                            .frame(width: 0.5, height: 13)

                        Button {
                            haptic(.medium)
                            xlrEndEditing()
                            s.act("del", r.id)
                            s.detailId = ""
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 12.5, weight: .regular))
                                .foregroundColor(m.dim)
                                .frame(width: 34, height: 32)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 3)
                    .frame(height: 32)
                    .liquidGlass(
                        in: Capsule(),
                        interactive: true,
                        fallbackFill: m.ctl,
                        strokeColor: m.edge.opacity(0.5),
                        strokeWidth: 0.6
                    )
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 54)
        }
        /* ---- 悬浮液态玻璃「接着问」胶囊栏（与首页起卦卡同源，替代直角底栏） ---- */
        .overlay(alignment: .bottom) {
            if showFollowBar {
                ZStack(alignment: .bottom) {
                    LinearGradient(
                        colors: [m.surface.opacity(0), m.surface.opacity(0.90), m.surface],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 76 + (kbH > 0 ? 0 : safeBottom))
                    .allowsHitTesting(false)

                    LiquidGlassContainer(spacing: 8) {
                        HStack(spacing: 8) {
                            LiquidGlassSurface(
                                shape: Capsule(),
                                tint: m.surface.opacity(m.dark ? 0.22 : 0.14),
                                interactive: true,
                                fallbackFill: m.ctl,
                                strokeColor: m.edge.opacity(0.55),
                                strokeWidth: 0.6
                            )
                            .frame(maxWidth: .infinity).frame(height: 40)

                            /* 问着时只转三点，不写「问着呢」 */
                            if followBusy {
                                ProgressView()
                                    .tint(m.accent)
                                    .frame(width: 36, height: 36)
                                    .accessibilityLabel("追问中")
                            } else {
                                Button {
                                    guard followReady else { return }
                                    haptic(.light)
                                    sendFollow()
                                } label: {
                                    Image(systemName: "arrow.up")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(m.onPrimary)
                                        .frame(width: 36, height: 36)
                                        .liquidGlass(
                                            in: Circle(),
                                            tint: m.primary.opacity(0.92),
                                            interactive: true,
                                            fallbackFill: m.primary,
                                            strokeColor: m.primary.opacity(0.25)
                                        )
                                        .opacity(followReady ? 1 : 0.35)
                                        .animation(.easeOut(duration: 0.16), value: followReady)
                                }
                                .buttonStyle(GlassPressStyle(nativeGlass: true))
                                .disabled(!followReady)
                                .accessibilityLabel("发送追问")
                            }
                        }
                    }
                    .overlay(alignment: .leading) {
                        ZStack(alignment: .leading) {
                            TextField("", text: $followQ)
                                .textFieldStyle(.plain)
                                .foregroundStyle(m.ink)
                                .tint(m.accent)
                                .submitLabel(.send)
                                .onSubmit { sendFollow() }
                                .accessibilityLabel("接着问")
                                .accessibilityIdentifier("record.follow.input")
                            if followQ.isEmpty {
                                Text("接着问一句…")
                                    .foregroundStyle(m.dim)
                                    .lineLimit(1)
                                    .allowsHitTesting(false)
                                    .accessibilityHidden(true)
                            }
                        }
                        .font(.system(size: 13.5))
                        .padding(.horizontal, 15)
                        .frame(height: 40)
                        .padding(.trailing, 36 + 8)
                    }
                    .environment(\.colorScheme, m.dark ? .dark : .light)
                    .padding(.horizontal, 18)
                    .padding(.bottom, kbH > 0 ? (detailBottom > 0 ? kbOverlap + 8 : kbH + 8) : max(12, safeBottom))
                }
            }
        }
        .onAppear { note = r.note }
        /* 写「实际情况」时点抽屉任意地方都能收键盘（UIKit 层挂 window tap，见 TapOutsideToDismiss）。
           ⚠ 只在写实际情况时挂：底部「接着问」栏在的时候，点「发送」不该把键盘收掉。 */
        .onChange(of: noteFocused) { f in
            if f { TapOutsideToDismiss.shared.install() } else { TapOutsideToDismiss.shared.remove() }
        }
        .onDisappear { TapOutsideToDismiss.shared.remove() }
        /* 键盘让位：底部输入栏跟着键盘顶上去（自绘层没有系统的自动避让） */
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { n in
            guard let f = (n.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue else { return }
            withAnimation(.easeOut(duration: 0.22)) {
                kbH = max(0, UIScreen.main.bounds.height - f.origin.y)
                kbTop = f.origin.y
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            withAnimation(.easeOut(duration: 0.22)) {
                kbH = 0
                kbTop = UIScreen.main.bounds.height
            }
        }
        /* 本详情视图的底边（全局坐标）：跟键盘顶边相减就是「键盘真的盖住我多少」 */
        .background(GeometryReader { g in
            Color.clear.preference(key: DetailBottomKey.self, value: g.frame(in: .global).maxY)
        })
        .onPreferenceChange(DetailBottomKey.self) { v in
            if abs(v - detailBottom) > 0.5 { detailBottom = v }
        }
        .onChange(of: r.id) { _ in
            note = r.note
            reviewAsked = false
            followBusy = false
            followQ = ""
            pendingQ = ""
        }
        .onChange(of: r.thread.count) { _ in followBusy = false; pendingQ = ""; lastAns = "" }
        .onChange(of: s.live) { v in
            if v.isEmpty { followBusy = false } else { lastAns = v }
        }
        .alert("还未反馈实际情况", isPresented: $askReview) {
            Button("确定复盘", role: .destructive) {
                s.live = ""
                s.act("review", r.id)
            }
            Button("先去填实际情况", role: .cancel) {}
        } message: {
            Text("复盘是把这一卦和实际结果一起交给模型，让它指出错在哪一步。你现在还没填「实际情况」，模型只能凭空推测，复盘会不准。确定要复盘吗？")
        }
    }

    // 草稿和本机速断分开展示，不把中断的回答标成正式断辞。
    private var readingDraft: some View {
        VStack(alignment: .leading, spacing: 10) {
            detailEyebrow(r.draftState == "busy" ? "模型推演" : "未完成的解卦")
            if !r.draft.isEmpty {
                DocBlocksView(m: m, raw: r.draft, bigFirst: false, selectable: true, compact: true)
            }
            Text(r.draftNote).font(.system(size: 12)).foregroundColor(m.dim)
            if r.draftState == "pending" {
                setBtn("查询结果", primary: true) { s.act("readingQuery", r.id) }
            } else if r.draftState == "interrupted" {
                setBtn("重新解卦", primary: false) { s.act("readingRetry", r.id) }
            }
        }
        .padding(.top, 20)
    }

    private func setBtn(_ t: String, primary: Bool, danger: Bool = false, tap: @escaping () -> Void) -> some View {
        let dangerRed = Color(.sRGB, red: 0.72, green: 0.20, blue: 0.16)
        return Button(action: {
            haptic(danger ? .medium : .light)
            tap()
        }) {
            Text(t)
                .font(.system(size: 13, weight: primary ? .medium : .regular))
                .foregroundColor(danger ? dangerRed : (primary ? m.accent : m.ink))
                .padding(.horizontal, 12)
                .frame(height: 34)
                .liquidGlass(
                    in: Capsule(),
                    tint: danger ? dangerRed.opacity(0.09) : (primary ? m.accent.opacity(m.dark ? 0.22 : 0.14) : nil),
                    interactive: true,
                    fallbackFill: primary ? m.pill : m.ctl,
                    strokeColor: danger ? dangerRed.opacity(0.36) : (primary ? m.accent.opacity(0.45) : m.edge.opacity(0.5)),
                    strokeWidth: 0.6
                )
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 形状 / 图标 / 小工具

/// 抽屉面板的位移 + 命中开关：只观察 DrawerProgressModel.prog，**不牵动面板内容**重建。
private struct DrawerSlide: ViewModifier {
    @ObservedObject var p: DrawerProgressModel
    let width: CGFloat
    func body(content: Content) -> some View {
        content
            .offset(x: -width * (1 - p.prog))
            .allowsHitTesting(p.prog > 0.001)
    }
}

/// 主页那条遮暗：进度越大越暗（Kuikly 那版是 0.10 的黑），单独成层同理。
private struct DrawerBackdrop: View {
    @ObservedObject var p: DrawerProgressModel
    var onTap: () -> Void

    var body: some View {
        Color(.sRGB, red: 0.07, green: 0.06, blue: 0.05)
            .opacity(0.10 * Double(p.prog))
            .ignoresSafeArea()
            .allowsHitTesting(p.prog > 0.01)
            .onTapGesture { onTap() }
    }
}

/// 等待态：清雅候语 + ChatGPT 式流光掠过字面（详情页复盘 / 追问共用）
struct WaitingPhrase: View {
    var color: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var idx: Int = Int.random(in: 0..<Self.phrases.count)

    private static let phrases = [
        "细参前卦，斟酌断辞",
        "凝神推演，稍候片刻",
        "察微观象，正在落笔",
        "顺势而推，细核脉络",
    ]

    var body: some View {
        let moving = !reduceMotion && scenePhase == .active
        let label = Text(Self.phrases[idx])
            .font(.system(size: 12.5, design: .serif))
            .kerning(0.6)
        label
            .foregroundColor(color.opacity(moving ? 0.68 : 1))
            .overlay {
                if moving {
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { clock in
                        let elapsed = clock.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.91)
                        let phase = CGFloat(min(elapsed / 1.75, 1))
                        GeometryReader { g in
                            LinearGradient(colors: [.clear, color, .clear], startPoint: .leading, endPoint: .trailing)
                                .frame(width: g.size.width * 0.55)
                                .offset(x: (1.55 * phase - 0.55) * g.size.width)
                        }
                    }
                    .mask(label)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
            .task(id: moving) {
                guard moving else { return }
                while !Task.isCancelled {
                    do { try await Task.sleep(nanoseconds: 2_600_000_000) }
                    catch { return }
                    idx = (idx + 1) % Self.phrases.count
                }
            }
    }
}

struct RightRoundedRect: Shape {
    var radius: CGFloat
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let r = radius
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        p.addArc(center: CGPoint(x: rect.maxX - r, y: rect.minY + r), radius: r,
                 startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        p.addArc(center: CGPoint(x: rect.maxX - r, y: rect.maxY - r), radius: r,
                 startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

private struct SearchGlyph: View {
    var color: Color
    var body: some View {
        GeometryReader { g in
            let k = g.size.width / 13.0
            ZStack(alignment: .topLeading) {
                Circle().strokeBorder(color, lineWidth: 1.2 * k)
                    .frame(width: 9 * k, height: 9 * k)
                Rectangle().fill(color)
                    .frame(width: 1.2 * k, height: 5 * k)
                    .rotationEffect(.degrees(-45))
                    .offset(x: 9.4 * k, y: 7.6 * k)
            }
        }
    }
}

private struct GearGlyph: View {
    var color: Color
    var body: some View {
        GeometryReader { g in
            let r = g.size.width / 2
            Path { p in
                for i in 0..<8 {
                    let a = Double(i) * 45.0 * .pi / 180.0
                    let ca = CGFloat(cos(a)), sa = CGFloat(sin(a))
                    p.move(to: CGPoint(x: r + ca * r * 0.52, y: r + sa * r * 0.52))
                    p.addLine(to: CGPoint(x: r + ca * r * 0.96, y: r + sa * r * 0.96))
                }
                p.addEllipse(in: CGRect(x: r * 0.38, y: r * 0.38, width: r * 1.24, height: r * 1.24))
            }
            .stroke(color, style: StrokeStyle(lineWidth: r * 0.22, lineCap: .butt))
        }
    }
}

private func monthDay(_ t: String) -> String {
    if t.count < 10 { return t }
    let mm = String(t.dropFirst(5).prefix(2)).replacingOccurrences(of: "^0", with: "", options: .regularExpression)
    let dd = String(t.dropFirst(8).prefix(2)).replacingOccurrences(of: "^0", with: "", options: .regularExpression)
    return mm + "·" + dd
}

private func dayLabel(_ day: String) -> String {
    let f = DateFormatter()
    f.dateFormat = "yyyy-MM-dd"
    let today = f.string(from: Date())
    let yest = f.string(from: Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date())
    if day == today { return "今天" }
    if day == yest { return "昨天" }
    if day.count >= 10 {
        let mm = String(day.dropFirst(5).prefix(2)).replacingOccurrences(of: "^0", with: "", options: .regularExpression)
        let dd = String(day.dropFirst(8).prefix(2)).replacingOccurrences(of: "^0", with: "", options: .regularExpression)
        if day.prefix(4) == today.prefix(4) { return "\(mm) 月 \(dd) 日" }
    }
    return day
}