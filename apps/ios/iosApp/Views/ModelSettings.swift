import SwiftUI

struct ModelSettings: View {
    @ObservedObject var session: AppSession
    let d: SkinDef

    @ObservedObject var editor: ModelDraft
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var disclosure = ModelDisclosure.closed
    private var expanded: Bool { disclosure.expanded }
    @State private var pulse = 0
    @State private var advanced = false
    @State private var showKey = false
    @State private var message = ""
    @State private var good = false
    @State private var pulling = false
    @State private var testing = false
    @State private var confirmClear = false
    @State private var customNames = RecStore.parseRows(KVStore.get("xlr-customs"))
    @State private var customValues = RecStore.parseRows(KVStore.get("xlr-svcs"))
    @State private var fromGuide = false
    @State private var newName = ""
    @State private var adding = false
    @State private var removeID = ""
    private enum Field: Hashable {
        case customName, address, key, model, proxy
    }
    private struct ScrollRequest: Equatable {
        let field: Field?
        let anchorY: CGFloat
    }
    @FocusState private var editing: Field?
    @State private var keyboard: CGFloat = 0

    private var configured: Bool { session.hasModelConfigured }
    private var providers: [LlmProvider] {
        LlmService.providers + customNames.compactMap { row in
            guard let id = row["k"], let name = row["n"] else { return nil }
            let svc = customValues.first { $0["k"] == id }
            return LlmProvider(k: id, n: name, base: svc?["base"] ?? "", model: svc?["model"] ?? "",
                               note: "自定义 · 自己填的地址", url: "")
        }
    }

    private var savedName: String {
        guard configured else { return "填写服务商与模型" }
        return providers.first { $0.base == session.llmCfg.base }?.n ?? "自定义接口"
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("起卦和排盘在本机完成；配置模型后可用「让模型解卦」。")
                        .font(.system(size: 11.5)).foregroundColor(d.dim2).lineSpacing(5)
                        .padding(.bottom, 12)
                    summary
                    SettingsButton(configured ? "重新看配置引导" : "查看配置引导", d: d, primary: !configured, small: true) {
                        xlrEndEditing()
                        session.guideStart = 0
                        session.showGuide = true
                        session.pushTopBar()
                    }.padding(.top, 9).padding(.bottom, 14)
                    if disclosure != .closed {
                        VStack(alignment: .leading, spacing: 0) {
                            providerGrid
                            credentials
                            modelChoice
                            actions
                            advancedOptions
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .modifier(ModelPanelReveal(phase: $disclosure))
                        .allowsHitTesting(expanded)
                        .accessibilityHidden(!expanded)
                        .transition(.identity)
                    }
                }
                .padding(.horizontal, 16).padding(.top, 12)
                // 顶层忽略键盘安全区。只在内容末尾留出滚动余量，保持视口高度稳定。
                .padding(.bottom, 44 + keyboard)
            }
            .background {
                GeometryReader { viewport in
                    // 键盘初次弹出时，scrollTo 可能仍按原视口定位。用同一视口计算露出区域的中点。
                    let height = max(1, viewport.size.height)
                    let anchorY = max(0, height - keyboard) / (2 * height)
                    Color.clear.task(id: ScrollRequest(field: editing, anchorY: anchorY)) {
                        guard let field = editing, expanded, keyboard > 0 else { return }
                        await Task.yield()
                        guard !Task.isCancelled, editing == field, expanded else { return }
                        withAnimation(reduced ? nil : .xlrOut(0.22)) {
                            proxy.scrollTo(field, anchor: UnitPoint(x: 0.5, y: anchorY))
                        }
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
                guard let rect = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
                let screen = UIScreen.main.bounds
                keyboard = rect.maxY >= screen.maxY - 1 ? screen.intersection(rect).height : 0
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboard = 0 }
            .task(id: session.revealModelKey) {
                guard session.revealModelKey else { return }
                if !configured && editor.draft.key.isEmpty, let p = providers.first(where: { $0.k == "zhipu" }) {
                    select(p)
                }
                fromGuide = true
                setExpanded(true)
                do { try await Task.sleep(nanoseconds: UInt64((ModelDisclosure.openingTime + 0.05) * 1_000_000_000)) }
                catch { return }
                session.revealModelKey = false
                guard expanded else { return }
                proxy.scrollTo(Field.key, anchor: .center)
                editing = .key
            }
        }
        .alert("清空模型配置？", isPresented: $confirmClear) {
            Button("取消", role: .cancel) {}
            Button("清空", role: .destructive) {
                LlmService.clearConfig()
                session.llmCfg = LlmConfig()
                editor.clear()
                showKey = false
                message = ""
                session.refreshDrawer()
            }
        }
        .confirmationDialog("删除这个自定义服务商及其本机配置？", isPresented: Binding(
            get: { !removeID.isEmpty }, set: { if !$0 { removeID = "" } }
        ), titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                customNames.removeAll { $0["k"] == removeID }
                customValues.removeAll { $0["k"] == removeID }
                KVStore.put("xlr-customs", RecStore.dumpRows(customNames))
                KVStore.put("xlr-svcs", RecStore.dumpRows(customValues))
                if removeID == editor.selectedCustom { editor.selectedCustom = ""; editor.draft = LlmConfig() }
            }
        }
    }

    private func setExpanded(_ open: Bool) {
        if !open { editing = nil }
        disclosure = disclosure.requesting(open, reduced: reduced)
    }

    private var summary: some View {
        Button {
            xlrHaptic(.light)
            xlrEndEditing()
            pulse += 1
            setExpanded(!expanded)
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("模型配置").font(.system(size: 14, weight: .semibold)).frame(height: 20)
                    HStack(spacing: 6) {
                        Circle().fill(configured ? d.ok : d.dim2).frame(width: 6, height: 6)
                        Text(configured ? "已配置" : "尚未配置")
                    }.frame(height: 17).foregroundColor(d.dim)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 4) {
                    Text(configured ? session.llmCfg.model : "尚未选择模型")
                        .font(.system(size: 13, weight: .semibold)).frame(height: 20)
                    Text(savedName).foregroundColor(d.dim).frame(height: 17)
                }.lineLimit(1)
                Image(systemName: "chevron.right").foregroundColor(d.dim)
                    .frame(width: 16, height: 16).rotationEffect(.degrees(expanded ? 90 : 0))
                    .animation(reduced ? nil : .xlrOut(0.26), value: expanded)
            }
            .font(.system(size: 11)).padding(.horizontal, 16).padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 74)
            .contentShape(Rectangle())
        }.buttonStyle(ModelSummaryPress(d: d, pulse: pulse))
        .accessibilityIdentifier("settings.modelConfig")
        .accessibilityValue(Text(expanded ? "已展开" : "已收起"))
    }

    private var providerGrid: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsTitle("1　选一个服务商")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                ForEach(providers) { p in
                    let selected = editor.selectedCustom.isEmpty ? (!p.base.isEmpty && p.base == editor.draft.base) : editor.selectedCustom == p.k
                    Button { select(p) } label: {
                        tile(p.n, p.note, selected)
                    }.buttonStyle(ReadingPress())
                    .contextMenu {
                        if p.url.isEmpty { Button("删除服务商", role: .destructive) { removeID = p.k } }
                    }
                }
                Button { newName = ""; adding.toggle() } label: {
                    tile("＋ 自定义", "填自己家的地址", false)
                }.buttonStyle(ReadingPress())
            }
            if adding {
                HStack {
                    TextField("例如「公司网关」", text: $newName)
                        .focused($editing, equals: .customName)
                        .modifier(SettingsField(d: d))
                        .id(Field.customName)
                    SettingsButton("添加", d: d, primary: true) {
                        let k = UUID().uuidString
                        customNames.append(["k": k, "n": newName.trimmingCharacters(in: .whitespacesAndNewlines)])
                        KVStore.put("xlr-customs", RecStore.dumpRows(customNames))
                        if let p = providers.first(where: { $0.k == k }) { select(p) }
                    }.disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }.padding(.top, 10)
            }
        }.padding(.bottom, 16)
    }

    private func tile(_ name: String, _ note: String, _ selected: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text(name).font(.system(size: 13, weight: .medium))
                Spacer(minLength: 0)
                if selected { Text("✓").font(.system(size: 11)).foregroundColor(d.accent) }
            }.frame(height: 19)
            Text(note).font(.system(size: 10.5)).foregroundColor(d.dim2).frame(height: 16)
        }
        .lineLimit(1).padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(selected ? d.accentBg : d.veil(0.42)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(selected ? d.accentLine : d.line))
    }

    private var credentials: some View {
        VStack(alignment: .leading, spacing: 6) {
            SettingsTitle("2　核对接口地址")
            Text("接口地址（Base URL）")
            TextField("https://…", text: $editor.draft.base)
                .accessibilityIdentifier("settings.modelBaseURL")
                .focused($editing, equals: .address)
                .modifier(SettingsField(d: d))
                .id(Field.address)
            SettingsTitle("3　把 API Key 粘进来").padding(.top, 10)
            Text("API Key　必填")
            HStack {
                Group {
                    if showKey { TextField("", text: $editor.draft.key) }
                    else { SecureField("", text: $editor.draft.key) }
                }
                .accessibilityIdentifier("settings.modelAPIKey")
                .focused($editing, equals: .key)
                .modifier(SettingsField(d: d))
                SettingsButton(showKey ? "隐藏" : "显示", d: d) { showKey.toggle() }
            }.id(Field.key)
            if let p = providers.first(where: { $0.base == editor.draft.base && !$0.url.isEmpty }), let url = URL(string: p.url) {
                HStack(spacing: 0) {
                    Text("去哪里拿：")
                    Link(p.url.replacingOccurrences(of: "https://", with: ""), destination: url).foregroundColor(d.accent)
                }
            }
        }.font(.system(size: 11.5)).padding(.bottom, 16)
    }

    private var modelChoice: some View {
        VStack(alignment: .leading, spacing: 6) {
            SettingsTitle("4　挑一个模型")
            HStack {
                SettingsButton(pulling ? "拉取中…" : "拉取可用模型", d: d, primary: true) { pull() }.disabled(pulling)
                if !editor.models.isEmpty { Text("共 \(editor.models.count) 个").foregroundColor(d.dim2) }
            }
            if !editor.models.isEmpty {
                let matches = ModelReply.filteredModels(editor.models, query: editor.draft.model)
                TextField("输入几个字过滤，或直接填模型名", text: $editor.draft.model)
                    .accessibilityIdentifier("settings.modelName")
                    .focused($editing, equals: .model)
                    .modifier(SettingsField(d: d))
                    .id(Field.model)
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(matches, id: \.self) { model in
                            Button { editor.draft.model = model } label: {
                                HStack {
                                    Text(model).lineLimit(1)
                                    Spacer()
                                    if editor.draft.model == model { Text("✓").foregroundColor(d.accent) }
                                }.frame(height: 34).padding(.horizontal, 10).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                }.frame(height: min(170, CGFloat(matches.count) * 34)).readingPlate(d, radius: 10)
            }
            if editor.models.isEmpty {
                Text("选中的模型")
                TextField("模型名称", text: $editor.draft.model)
                    .accessibilityIdentifier("settings.modelName")
                    .focused($editing, equals: .model)
                    .modifier(SettingsField(d: d))
                    .id(Field.model)
            }
            Text("清单里没有就手填，名字照抄。").foregroundColor(d.dim2)
        }.font(.system(size: 11.5)).padding(.bottom, 16)
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: 6) {
            SettingsTitle("5　点一下，看通不通")
            HStack(spacing: 8) {
                SettingsButton(testing ? "测试中…" : "测试连接", d: d, primary: true) { test() }.disabled(testing)
                SettingsButton("保存", d: d, primary: true) { save() }
                SettingsButton("清空配置", d: d, danger: true) { confirmClear = true }
            }
            if !message.isEmpty {
                Text(message).font(.system(size: 11.5)).foregroundColor(good ? d.accent : d.bad)
            }
        }
    }

    private var advancedOptions: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button((advanced ? "▾　" : "▸　") + "进阶设置（温度 / 连接方式）") { advanced.toggle() }
                .buttonStyle(.plain).foregroundColor(d.dim2).frame(height: 34)
            if advanced {
                Text("温度（0.2 更稳、0.8 更活，解卦建议 0.5 左右）")
                HStack {
                    Slider(value: $editor.draft.temp, in: 0...1.2, step: 0.05).tint(d.accent)
                    Text(String(format: "%.2f", editor.draft.temp))
                }
                Text("连接方式")
                HStack {
                    SettingsButton("直连", d: d, primary: editor.draft.wire == "direct") { editor.draft.wire = "direct" }
                    SettingsButton("本地中转", d: d, primary: editor.draft.wire == "proxy") { editor.draft.wire = "proxy" }
                }
                if LlmService.supportsReadingTasks(editor.draft) {
                    Toggle("优先后台解卦", isOn: $editor.draft.preferAsync).tint(d.accent)
                    Text("锁屏时由服务商继续处理，回到应用可查询结果。")
                        .foregroundColor(d.dim2)
                }
                if editor.draft.wire == "proxy" {
                    Text("中转地址")
                    TextField("", text: $editor.draft.proxy)
                        .focused($editing, equals: .proxy)
                        .modifier(SettingsField(d: d))
                        .id(Field.proxy)
                }
            }
        }.font(.system(size: 12)).padding(.top, 22)
    }

    private func select(_ provider: LlmProvider) {
        xlrEndEditing()
        let stored = customValues.first { $0["k"] == provider.k }
        if editor.draft.base != provider.base || editor.selectedCustom != (provider.url.isEmpty ? provider.k : "") {
            editor.draft.key = provider.base == session.llmCfg.base ? session.llmCfg.key : (stored?["key"] ?? "")
        }
        editor.selectedCustom = provider.url.isEmpty ? provider.k : ""
        editor.draft.base = provider.base
        editor.draft.model = provider.model
        editor.models = []
        message = ""
        adding = false
    }

    private func save() {
        good = false
        editor.draft = editor.draft.trimmed
        message = LlmService.missing(editor.draft)
        guard message.isEmpty else { return }
        LlmService.saveConfig(editor.draft)
        let id = editor.selectedCustom.isEmpty ? customValues.first { $0["base"] == editor.draft.base }?["k"] ?? "" : editor.selectedCustom
        if !id.isEmpty {
            customValues.removeAll { $0["k"] == id }
            customValues.append(["k": id, "base": editor.draft.base, "key": editor.draft.key, "model": editor.draft.model])
            KVStore.put("xlr-svcs", RecStore.dumpRows(customValues))
        }
        session.llmCfg = editor.draft
        session.modelError = ""
        session.refreshDrawer()
        good = true
        message = "已保存 · " + editor.draft.model
        xlrEndEditing()
        if fromGuide {
            fromGuide = false
            session.guideStart = HelpContent.steps.count - 1
            session.showGuide = true
            session.pushTopBar()
        } else {
            session.showToast(message)
        }
    }

    private func test() {
        good = false
        editor.draft = editor.draft.trimmed
        message = LlmService.missing(editor.draft)
        guard message.isEmpty else { return }
        testing = true
        let cfg = editor.draft
        Task {
            defer { testing = false }
            do {
                let reply = try await LlmService.chatOnce(cfg: cfg, sys: "只回一个字：通", user: "测试连接，请只回一个字：通")
                guard cfg == editor.draft else { return }
                good = true
                message = "通了 · 模型回了「\(reply.prefix(16))」"
            } catch {
                if cfg == editor.draft { good = false; message = error.localizedDescription }
            }
        }
    }

    private func pull() {
        editor.draft = editor.draft.trimmed
        pulling = true
        message = ""
        let cfg = editor.draft
        Task {
            defer { pulling = false }
            do {
                let result = try await LlmService.pullModels(cfg: cfg)
                guard cfg == editor.draft else { return }
                editor.models = result
                if editor.draft.model.isEmpty { editor.draft.model = result.first ?? "" }
                good = true
                message = "拉到了 " + String(result.count) + " 个，点一个就选中。"
            } catch {
                guard cfg == editor.draft else { return }
                editor.models = LlmService.fallbackModels[LlmService.guessProvider(editor.draft.base)] ?? []
                good = false
                let why = String(error.localizedDescription.prefix(170))
                if LlmService.isLocalBase(editor.draft.base) {
                    message = "本机模型列表读取失败（" + why + "）。检查服务与接口地址后重试。"
                } else {
                    message = "拉取失败（" + why + "）。" + (editor.models.isEmpty ? "请手动填写模型名。" : "暂用内置常用清单。")
                }
            }
        }
    }
}

/// 只在开合期间订阅显示帧。把进度局限在外层修饰器，避免每帧重新创建输入框和服务商列表。
@MainActor
private final class ModelPanelClock: NSObject, ObservableObject {
    @Published private(set) var position = 0.0
    private var link: CADisplayLink?
    private var lastTime: CFTimeInterval?
    private var phase: ModelDisclosure = .closed
    private var finish: (() -> Void)?

    func play(_ phase: ModelDisclosure, finish: @escaping () -> Void) {
        stop()
        self.phase = phase
        guard phase == .opening || phase == .closing else {
            position = phase == .open ? 1 : 0
            return
        }
        self.finish = finish
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        self.link = link
        link.add(to: .main, forMode: .common)
    }

    @objc private func tick(_ sender: CADisplayLink) {
        let previous = lastTime
        lastTime = sender.timestamp
        guard let previous else { return }
        position = phase.advance(position, elapsed: sender.timestamp - previous)
        if position == (phase.expanded ? 1 : 0) {
            let completion = finish
            stop()
            completion?()
        }
    }

    func stop() {
        link?.invalidate()
        link = nil
        lastTime = nil
        finish = nil
    }
}

private struct ModelPanelReveal: ViewModifier {
    @Binding var phase: ModelDisclosure
    @StateObject private var clock = ModelPanelClock()
    @Environment(\.accessibilityReduceMotion) private var reduced

    func body(content: Content) -> some View {
        let t = CGFloat(reduced || phase == .open ? 1 : clock.position)
        let progress = t * t * (3 - 2 * t)
        content
            .offset(y: (progress - 1) * 16)
            .opacity(0.4 + 0.6 * Double(progress))
            .clipShape(EditorReveal(progress: progress))
            .onAppear { start(phase) }
            .onChange(of: phase) { start($0) }
            .onDisappear { clock.stop() }
    }

    @MainActor private func start(_ target: ModelDisclosure) {
        clock.play(target) {
            guard phase == target else { return }
            phase = target.expanded ? .open : .closed
        }
    }
}

private struct EditorReveal: Shape {
    let progress: CGFloat
    func path(in rect: CGRect) -> Path {
        // 只裁切绘制区域，布局、焦点和滚动仍按表单自然高度计算。
        Path(CGRect(x: rect.minX - 32, y: rect.minY - 6,
                    width: rect.width + 64, height: (rect.height + 38) * progress))
    }
}

private struct SettingsField: ViewModifier {
    let d: SkinDef
    func body(content: Content) -> some View {
        content.font(.system(size: 13.5)).foregroundColor(d.ink)
            .textInputAutocapitalization(.never).disableAutocorrection(true)
            .padding(.horizontal, 12).frame(height: 40)
            .controlGlass(d, radius: 11)
    }
}

// 手指按下时仅加深底色。极短点击也保持 80ms，不挪动文字和命中区域。
private struct ModelSummaryPress: ButtonStyle {
    let d: SkinDef
    let pulse: Int
    @State private var flashing = false

    func makeBody(configuration: Configuration) -> some View {
        let down = configuration.isPressed || flashing
        return configuration.label
            .background {
                d.ink.opacity((d.dark ? 0.083 : 0.052) + (down ? 0.048 : 0))
                    .animation(down ? nil : .xlrOut(0.155), value: down)
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
            .task(id: pulse) {
                guard pulse > 0 else { return }
                flashing = true
                do { try await Task.sleep(nanoseconds: 80_000_000) } catch { return }
                flashing = false
            }
    }
}
