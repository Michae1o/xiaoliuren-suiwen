import SwiftUI

extension SkinDef {
    var settingsLine: Color { ink.opacity(dark ? 0.15 : 0.11) }
    var settingsFill: Color { surface.opacity(dark ? 0.84 : 0.87) }

    var settingsWarning: Color {
        switch key {
        case "bw", "hei": return ink
        case "mg": return Self.hex(0xFFADA0)
        default: return bad
        }
    }
}

extension View {
    /// iOS 16 起可以独立指定系统列表的底色。旧系统保留原生分组背景。
    @ViewBuilder func settingsList(_ d: SkinDef) -> some View {
        if #available(iOS 16, *) {
            scrollContentBackground(.hidden)
                .background(d.bg.ignoresSafeArea())
                .scrollDismissesKeyboard(.interactively)
        } else {
            self
        }
    }
}

struct SettingsNorth: View {
    let skin: SkinDef
    var body: some View {
        BundleArtwork.image("north", in: "splash-orbit/\(skin.key)")
            .scaledToFit().accessibilityHidden(true)
    }
}
