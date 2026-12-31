import SwiftUI

struct ThemeSettings: View {
    @ObservedObject var session: AppSession
    @ObservedObject var skin: SkinStore
    private var d: SkinDef { skin.def }

    var body: some View {
        Form {
            Section {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 132, maximum: 220), spacing: 12)], spacing: 12) {
                    ForEach(SkinDef.all) { item in
                        Button {
                            guard d.key != item.key else { return }
                            xlrHaptic()
                            session.applySkin(item.key)
                        } label: {
                            tile(item)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(item.name)
                        .accessibilityValue(item.tag)
                        .accessibilityIdentifier("settings.skin." + item.key)
                        .accessibilityAddTraits(d.key == item.key ? .isSelected : [])
                    }
                }
                // 为系统分组的四个圆角留出内距，避免外侧选中线被列表裁掉。
                .padding(.horizontal, 5).padding(.vertical, 8)
                .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            }

            Section {
                Toggle(isOn: Binding(get: { d.dark }, set: { dark in
                    if dark != d.dark { session.toggleDayNight() }
                })) {
                    Label("深色外观", systemImage: "moon")
                }
                .tint(d.key == "hei" ? d.dim2 : d.accent)
                .accessibilityIdentifier("settings.dayNight")
            }.listRowBackground(d.settingsFill)
        }.settingsList(d)
    }

    private func tile(_ item: SkinDef) -> some View {
        let on = item.key == d.key
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 0) {
                if on {
                    Image(systemName: "checkmark")
                        .font(.subheadline.weight(.bold)).foregroundColor(item.accent)
                        .accessibilityHidden(true)
                }
                Spacer(minLength: 0)
                SettingsNorth(skin: item).frame(width: 80, height: 54)
            }
            Text(item.name)
                .font(.system(.headline, design: .serif)).kerning(1)
                .foregroundColor(item.ink)
            Text(item.tag).font(.caption).foregroundColor(item.dim)
        }
        .padding(.horizontal, 15).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { ThemeMist(skin: item) }
        .clipShape(shape)
        .overlay(shape.strokeBorder(on ? item.accent : item.ink.opacity(0.12), lineWidth: on ? 1.5 : 0.6))
        .contentShape(shape)
    }
}

struct MotionSettings: View {
    @ObservedObject var skin: SkinStore
    @Binding var hapticsEnabled: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var d: SkinDef { skin.def }
    private var frozen: Bool { skin.isFogFrozen(skin.fogLevel) }
    private var explanation: String {
        if skin.fogLevel == 0 { return "淡雾静置，减少动态消耗。" }
        if reduced { return "已跟随系统减弱动效，雾景暂时静止。" }
        if frozen { return "已停在当前画面，关闭冻结后继续流动。" }
        if skin.fogLevel == 1 || !XLRRealtimeFog.available { return "雾气沿平滑路径缓缓游移。" }
        return "雾形持续变化、交织流动。"
    }

    var body: some View {
        Form {
            Section {
                // 预览与分段选择器共用一个透明行，避免分隔线和露在预览下方的分组底色。
                VStack(spacing: 12) {
                    ZStack {
                        FogBackdropView(skin: skin, suspended: false, preview: true)
                            .mask { Rectangle().padding(12).blur(radius: 7) }
                        SettingsNorth(skin: d).frame(width: 145, height: 105)
                    }
                    .frame(maxWidth: .infinity).frame(height: 180)
                    .accessibilityHidden(true)
                    FogLevelControl(skin: skin)
                }
                .listRowSeparator(.hidden)
                if skin.fogLevel > 0 {
                    Toggle("冻结雾气", isOn: Binding(get: { frozen }, set: { value in
                        if value != frozen { skin.toggleFogFrozen(skin.fogLevel) }
                    }))
                    .accessibilityIdentifier("appearance.freeze")
                    .listRowSeparator(.hidden)
                }
            } header: { Text("背景雾气") }
              footer: { Text(explanation) }
            .listRowBackground(Color.clear)

            Section {
                Toggle(isOn: $hapticsEnabled) { Label("震动反馈", systemImage: "waveform") }
                    .accessibilityIdentifier("appearance.haptics")
            } header: { Text("操作触感") }
              footer: { Text("用于点按、滑动和起卦等操作。") }
            .listRowBackground(d.settingsFill)
        }.settingsList(d)
    }
}
