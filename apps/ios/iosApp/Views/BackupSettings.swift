import SwiftUI
import UniformTypeIdentifiers

private struct RecordsFile: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    let data: Data
    init(_ text: String) { data = Data(text.utf8) }
    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        data = bytes
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct BackupSettings: View {
    @ObservedObject var session: AppSession
    @ObservedObject var drawer: DrawerModel
    let d: SkinDef
    let cleanup: Bool
    @State private var document: RecordsFile?
    @State private var filename = ""
    @State private var exporting = false
    @State private var importing = false
    @State private var message = ""
    @State private var confirm: ClearAction?

    private enum ClearAction: String, Identifiable {
        case cases = "把全部卦例移入回收站？"
        case rules = "永久清空全部准则？"
        case all = "重置模型配置、主题和震动反馈，并永久删除卦例及回收站？"
        var id: String { rawValue }
    }

    var body: some View {
        Form {
            if cleanup { storage } else { backup }
            if !message.isEmpty {
                Section { Text(message).font(.callout).foregroundStyle(.secondary) }
                    .listRowBackground(d.settingsFill)
            }
        }
        .settingsList(d)
        .onAppear { session.refreshDrawer() }
        .fileExporter(isPresented: $exporting, document: document, contentType: .json, defaultFilename: filename) { result in
            do { message = "已导出 " + (try result.get()).lastPathComponent }
            catch { message = "未能导出文件。" }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let imported = try RecStore.importBackup(Data(contentsOf: url))
                message = "已导入 \(imported.cases) 则卦例、\(imported.rules) 条准则，重复记录已跳过。"
                session.refreshDrawer()
            } catch { message = "未能读取备份，请选择卦例本或准则 JSON 文件。" }
        }
        .alert(item: $confirm) { action in
            Alert(title: Text(action.rawValue), primaryButton: .destructive(Text("确认")) { clear(action) },
                  secondaryButton: .cancel(Text("取消")))
        }
    }

    @ViewBuilder private var backup: some View {
        Section {
            exportRow("卦例本", count: drawer.recs.count, unit: "则", symbol: "book.closed", cases: true)
            exportRow("准则", count: drawer.rules.count, unit: "条", symbol: "list.bullet", cases: false)
        } header: { Text("导出本机数据") }
          footer: { Text("卦例和准则分别保存为 JSON 文件，导出时选择保存位置。") }
        .listRowBackground(d.settingsFill)

        Section {
            Button { importing = true } label: {
                Label("导入", systemImage: "square.and.arrow.down")
            }
            .accessibilityLabel("导入")
        } header: { Text("从备份恢复") }
          footer: { Text("选择备份文件后，只合并新记录。重复项会自动跳过，已有内容会保留。") }
        .listRowBackground(d.settingsFill)
    }

    private func exportRow(_ title: String, count: Int, unit: String, symbol: String, cases: Bool) -> some View {
        HStack(spacing: 12) {
            Label(title, systemImage: symbol)
            Spacer(minLength: 4)
            Text("\(count) \(unit)").foregroundStyle(.secondary).monospacedDigit()
            Button("导出") {
                filename = "道家小六壬-" + title
                document = RecordsFile(cases ? RecStore.exportCasesText() : RecStore.exportRulesText())
                exporting = true
            }.accessibilityHint("导出" + title)
        }
    }

    @ViewBuilder private var storage: some View {
        Section("本机记录") {
            metric("卦例本", drawer.recs.count, "则")
            metric("回收站", drawer.dead.count, "则")
            metric("准则", drawer.rules.count, "条")
        }.listRowBackground(d.settingsFill)

        Section {
            Button("清空卦例本", role: .destructive) { confirm = .cases }.disabled(drawer.recs.isEmpty)
            Button("清空准则", role: .destructive) { confirm = .rules }.disabled(drawer.rules.isEmpty)
        } header: { Text("清理数据") }
          footer: { Text("清空的卦例可从回收站恢复，清空的准则无法恢复。") }
        .listRowBackground(d.settingsFill)

        Section {
            Button("重置", role: .destructive) { confirm = .all }
        } header: { Text("全部重置") }
          footer: { Text("永久删除卦例和回收站内容，清空模型配置，重置主题与震动反馈。准则会保留。") }
        .listRowBackground(d.settingsFill)
    }

    private func metric(_ title: String, _ count: Int, _ unit: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text("\(count) \(unit)").monospacedDigit().foregroundStyle(.secondary)
        }
    }

    private func clear(_ action: ClearAction) {
        switch action {
        case .cases: session.cancelRecordTasks(); RecStore.clearAll(); message = "卦例本已移入回收站"
        case .rules: RecStore.clearRules(); message = "准则已清空"
        case .all:
            session.cancelRecordTasks()
            session.modelEditor.clear()
            LlmService.clearConfig()
            UserDefaults.standard.removeObject(forKey: TouchFeedback.enabledKey)
            RecStore.wipeCases()
            session.llmCfg = LlmConfig()
            session.applySkin("bw")
            session.resetToAsk()
            session.closeDrawer()
            session.settingsEntry = nil
            session.pushTopBar()
            session.showToast("已重置")
        }
        session.refreshDrawer()
    }
}
