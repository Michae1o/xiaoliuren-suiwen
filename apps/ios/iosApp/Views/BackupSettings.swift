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
    @State private var document: RecordsFile?
    @State private var filename = ""
    @State private var exporting = false
    @State private var importing = false
    @State private var message = ""
    @State private var confirm: ClearAction?

    private enum ClearAction: String, Identifiable {
        case cases = "把全部卦例移入回收站？"
        case rules = "永久清空全部准则？"
        case all = "重置模型配置、主题并永久删除卦例及回收站？"
        var id: String { rawValue }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                row("卦例本", "记下来的卦。复盘时会用最近六条已反馈的卦例作校准。",
                    count: "\(drawer.recs.count) 则", action: .cases)
                row("准则", "复盘里你逐条确认过的修正，复盘和卦例本追问时会交给模型。导得走，换机器不至于从零调教。",
                    count: "\(drawer.rules.count) 条", action: .rules)
                row("旧数据导入", "从早期版本或别的机器带来的备份。只往里加，不覆盖本机已有的，重复的自动跳过。")
                HStack {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("全部重置").font(.system(size: 13.5, weight: .medium))
                        Text("清掉模型配置、主题选择和卦例本，保留准则。").foregroundColor(d.dim2)
                    }
                    Spacer()
                    SettingsButton("重置", d: d, danger: true) { confirm = .all }
                }.padding(.vertical, 10)
                if !message.isEmpty { Text(message).foregroundColor(d.accent).padding(.top, 10) }
            }.font(.system(size: 11)).lineSpacing(5)
                .padding(.horizontal, 16).padding(.vertical, 12)
        }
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

    private func row(_ title: String, _ detail: String, count: String = "", action: ClearAction? = nil) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text(title).font(.system(size: 13.5, weight: .medium))
                    Text(detail).foregroundColor(d.dim2).fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Text(count).foregroundColor(d.dim2).fixedSize()
            }
            HStack {
                if let action {
                    SettingsButton("导出", d: d) {
                        filename = "道家小六壬-" + title
                        document = RecordsFile(action == .cases ? RecStore.exportCasesText() : RecStore.exportRulesText())
                        exporting = true
                    }
                    SettingsButton("清空", d: d, danger: true) { confirm = action }
                } else {
                    SettingsButton("导入", d: d) { importing = true }
                }
            }
        }.padding(.vertical, 10)
            .overlay(alignment: .bottom) { Rectangle().fill(d.line).frame(height: 1) }
    }

    private func clear(_ action: ClearAction) {
        switch action {
        case .cases: session.cancelRecordTasks(); RecStore.clearAll(); message = "卦例本已移入回收站"
        case .rules: RecStore.clearRules(); message = "准则已清空"
        case .all:
            session.cancelRecordTasks()
            session.modelEditor.clear()
            LlmService.clearConfig()
            RecStore.wipeCases()
            session.llmCfg = LlmConfig()
            session.applySkin("bw")
            session.resetToAsk()
            session.showSettings = false
            session.pushTopBar()
            session.showToast("已重置")
        }
        session.refreshDrawer()
    }
}
