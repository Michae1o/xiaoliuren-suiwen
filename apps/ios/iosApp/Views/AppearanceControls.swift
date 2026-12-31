import SwiftUI

struct FogLevelControl: View {
    @ObservedObject var skin: SkinStore

    var body: some View {
        Picker("背景雾气", selection: Binding(get: { skin.fogLevel }, set: { next in
            guard next != skin.fogLevel else { return }
            xlrHaptic()
            skin.updateFogLevel(next)
        })) {
            Text("静态雾景").tag(0)
            Text("轻柔流动").tag(1)
            Text("实时流雾").tag(2)
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("appearance.fog")
    }
}
