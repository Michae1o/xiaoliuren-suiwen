import SwiftUI

struct SettingsFAQ: View {
    let d: SkinDef
    @State private var query = ""
    @State private var expanded: String?

    private var term: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var results: [(String, String)] {
        HelpContent.questions.filter {
            term.isEmpty || $0.0.localizedCaseInsensitiveContains(term) || $0.1.localizedCaseInsensitiveContains(term)
        }
    }

    var body: some View {
        List {
            if results.isEmpty {
                Section {
                    Text("没有匹配的问题").foregroundStyle(.secondary)
                    Button("查看全部") { query = ""; xlrEndEditing() }
                }.listRowBackground(d.settingsFill)
            } else {
                Section(term.isEmpty ? "全部问题" : "搜索结果") {
                    ForEach(results, id: \.0) { question, answer in
                        DisclosureGroup(isExpanded: Binding(
                            get: { expanded == question },
                            set: { on in
                                xlrEndEditing()
                                expanded = on ? question : nil
                            }
                        )) {
                            Text(answer).font(.callout).lineSpacing(4).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true).padding(.vertical, 4)
                        } label: {
                            Text(question).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }.listRowBackground(d.settingsFill)
            }
        }
        .listStyle(.insetGrouped)
        .settingsList(d)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "搜索问题或关键词")
        .onChange(of: term) { _ in expanded = nil }
    }
}

struct SettingsAbout: View {
    let d: SkinDef
    let version: String

    var body: some View {
        List {
            Section {
                VStack(spacing: 8) {
                    SettingsNorth(skin: d).frame(width: 110, height: 84)
                    Text("遂问").font(.system(.title, design: .serif).weight(.medium)).kerning(5)
                    Text("v" + version).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 12).listRowBackground(Color.clear)
            }
            Section {
                HStack(spacing: 0) {
                    principle("无事不卦")
                    Divider()
                    principle("心动即卦")
                    Divider()
                    principle("一事不二卦")
                }.padding(.vertical, 6)
                Text("本软件以邵一尘先生的小六壬神通·卜法卷为基础，部分功能及生成内容由人工智能技术辅助完成，结果仅供参考。所有内容仅供交流、学习使用，不用于商业用途；如涉及版权争议，请权利人联系删除，造成不便敬请谅解。").font(.callout).lineSpacing(5).padding(.vertical, 6)
            }.listRowBackground(d.settingsFill)
            Section("免责声明") {
                ForEach(HelpContent.notes, id: \.self) { note in
                    Text(note).font(.callout).lineSpacing(4).padding(.vertical, 4)
                }
            }.listRowBackground(d.settingsFill)
        }
        .listStyle(.insetGrouped)
        .settingsList(d)
    }

    private func principle(_ text: String) -> some View {
        Text(text).font(.system(.subheadline, design: .serif)).foregroundStyle(d.accent)
            .lineLimit(1).minimumScaleFactor(0.85).frame(maxWidth: .infinity)
    }
}
