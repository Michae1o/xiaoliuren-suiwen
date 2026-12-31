import SwiftUI

struct ModelSettings: View {
    @ObservedObject var session: AppSession
    let d: SkinDef

    @ObservedObject var editor: ModelDraft
    @Environment(\.accessibilityReduceMotion) private var reduced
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
    @FocusState private var editing: Field?

    private var configured: Bool { session.hasModelConfigured }
    private var providers: [LlmProvider] {
        LlmService.providers + customNames.compactMap { row in
            guard let id = row["k"], let name = row["n"] else { return nil }
            let svc = customValues.first { $0["k"] == id }
            return LlmProvider(k: id, n: name, base: svc?["base"] ?? "", model: svc?["model"] ?? "",
                               note: "自定义 · 自己填的地址", url: "")
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            Form {
                providerGrid
                credentials
                modelChoice
                advancedOptions
                Section {
                    Button("清空配置", role: .destructive) { confirmClear = true }
                }.listRowBackground(d.settingsFill)
            }
            .settingsList(d)
            .textInputAutocapitalization(.never)
            .disableAutocorrection(true)
            .onSubmit { editing = nil }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in
                guard let field = editing else { return }
                withAnimation(reduced ? nil : .xlrOut(0.20)) { proxy.scrollTo(field, anchor: .center) }
            }
            .onChange(of: editing) { field in
                guard let field else { return }
                withAnimation(reduced ? nil : .xlrOut(0.20)) { proxy.scrollTo(field, anchor: .center) }
            }
            .task(id: session.revealModelKey) {
                guard session.revealModelKey else { return }
                if !configured && editor.draft.key.isEmpty, let p = providers.first(where: { $0.k == "zhipu" }) {
                    select(p)
                }
                fromGuide = true
                // 直接进入表单，等本次布局提交后再定位输入框。
                await Task.yield()
                guard !Task.isCancelled, session.revealModelKey else { return }
                session.revealModelKey = false
                proxy.scrollTo(Field.key, anchor: .center)
                editing = .key
            }
        }
        .toolbar {
            // 系统底部工具栏在 iOS 26 自动采用液态玻璃。两项操作不随表单滚动。
            ToolbarItemGroup(placement: .bottomBar) {
                Button(testing ? "测试中…" : "测试连接") { test() }
                    .disabled(testing).accessibilityIdentifier("settings.modelTest")
                Spacer()
                if #available(iOS 26, *) {
                    Button("保存") { save() }.buttonStyle(.glassProminent)
                        .accessibilityIdentifier("settings.modelSave")
                } else {
                    Button("保存") { save() }.buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("settings.modelSave")
                }
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") { editing = nil }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if !message.isEmpty && editing == nil {
                Text(message).font(.footnote).foregroundColor(good ? d.accent : d.settingsWarning)
                    .padding(.horizontal, 20).padding(.vertical, 8)
                    .frame(maxWidth: .infinity).background(.regularMaterial)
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

    private var providerGrid: some View {
        Section {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                ForEach(providers) { provider in
                    let selected = editor.selectedCustom.isEmpty
                        ? (!provider.base.isEmpty && provider.base == editor.draft.base)
                        : editor.selectedCustom == provider.k
                    Button { select(provider) } label: {
                        tile(provider.n, note: provider.note, selected: selected)
                    }
                    .tint(selected ? d.accent : d.dim)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .contextMenu {
                        if provider.url.isEmpty {
                            Button("删除服务商", role: .destructive) { removeID = provider.k }
                        }
                    }
                }
                Button { newName = ""; adding.toggle() } label: {
                    tile("＋ 自定义", note: "填写自己的接口地址", selected: false)
                }.tint(d.dim)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.roundedRectangle(radius: 12))
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            if adding {
                HStack {
                    TextField("例如「公司网关」", text: $newName)
                        .focused($editing, equals: .customName)
                    Button("添加") {
                        let k = UUID().uuidString
                        customNames.append(["k": k, "n": newName.trimmingCharacters(in: .whitespacesAndNewlines)])
                        KVStore.put("xlr-customs", RecStore.dumpRows(customNames))
                        if let p = providers.first(where: { $0.k == k }) { select(p) }
                    }
                    .buttonStyle(.borderless)
                    .disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }.id(Field.customName).listRowBackground(d.settingsFill)
            }
        } header: {
            HStack {
                Text("1　选一个服务商").accessibilityIdentifier("settings.providers")
                Spacer()
                Button(configured ? "重新看配置引导" : "查看配置引导") {
                    xlrEndEditing()
                    session.guideStart = 0
                    session.showGuide = true
                    session.pushTopBar()
                }.buttonStyle(.borderless)
            }.textCase(nil)
        } footer: {
            Text("起卦和排盘在本机完成。配置后可使用「让模型解卦」。")
        }
    }

    private func tile(_ title: String, note: String, selected: Bool) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Text(title).font(.subheadline.weight(.medium)).foregroundColor(d.ink)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark").font(.caption.weight(.semibold)).foregroundColor(d.accent)
                        .accessibilityHidden(true)
                }
            }
            Text(note).font(.caption).foregroundColor(d.dim)
                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
        .multilineTextAlignment(.leading)
    }

    @ViewBuilder private var credentials: some View {
        Section("2　核对接口地址") {
            TextField("接口地址（Base URL）", text: $editor.draft.base)
                .keyboardType(.URL)
                .accessibilityIdentifier("settings.modelBaseURL")
                .focused($editing, equals: .address).id(Field.address)
        }.listRowBackground(d.settingsFill)
        Section {
            HStack {
                Group {
                    if showKey { TextField("API Key", text: $editor.draft.key) }
                    else { SecureField("API Key", text: $editor.draft.key) }
                }
                .accessibilityIdentifier("settings.modelAPIKey")
                .focused($editing, equals: .key)
                Button(showKey ? "隐藏" : "显示") { showKey.toggle() }.buttonStyle(.borderless)
            }.id(Field.key)
        } header: { Text("3　把 API Key 粘进来").textCase(nil) }
          footer: {
            if let p = providers.first(where: { $0.base == editor.draft.base && !$0.url.isEmpty }),
               let url = URL(string: p.url) {
                Link("去哪里拿 ↗", destination: url)
            }
        }
        .listRowBackground(d.settingsFill)
    }

    private var modelChoice: some View {
        Section {
            TextField(editor.models.isEmpty ? "模型名称" : "输入关键词筛选，或填写模型名", text: $editor.draft.model)
                .accessibilityIdentifier("settings.modelName")
                .focused($editing, equals: .model).id(Field.model)
            Button(pulling ? "拉取中…" : "拉取可用模型") { pull() }.disabled(pulling)
            if !editor.models.isEmpty {
                let matches = ModelReply.filteredModels(editor.models, query: editor.draft.model)
                ForEach(matches, id: \.self) { model in
                    Button { editor.draft.model = model } label: {
                        HStack {
                            Text(model).foregroundColor(d.ink).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            if editor.draft.model == model { Image(systemName: "checkmark") }
                        }
                    }
                }
            }
        } header: { Text("4　挑一个模型") }
          footer: { Text("清单里没有时，可以按服务商提供的名称手动填写。") }
        .listRowBackground(d.settingsFill)
    }

    private var advancedOptions: some View {
        Section {
            DisclosureGroup("进阶设置", isExpanded: $advanced) {
                VStack(alignment: .leading) {
                    HStack {
                        Text("温度")
                        Spacer()
                        Text(String(format: "%.2f", editor.draft.temp)).monospacedDigit().foregroundStyle(.secondary)
                    }
                    Slider(value: $editor.draft.temp, in: 0...1.2, step: 0.05)
                    Text("0.2 更稳，0.8 更活，解卦建议 0.5 左右。").font(.footnote).foregroundStyle(.secondary)
                }
                Picker("连接方式", selection: $editor.draft.wire) {
                    Text("直连").tag("direct")
                    Text("本地中转").tag("proxy")
                }.pickerStyle(.segmented)
                if LlmService.supportsReadingTasks(editor.draft) {
                    Toggle(isOn: $editor.draft.preferAsync) {
                        Text("优先后台解卦")
                        Text("锁屏时由服务商继续处理，回到应用可查询结果。")
                    }
                }
                if editor.draft.wire == "proxy" {
                    TextField("中转地址", text: $editor.draft.proxy)
                        .keyboardType(.URL)
                        .focused($editing, equals: .proxy).id(Field.proxy)
                }
            }
        }.listRowBackground(d.settingsFill)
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
