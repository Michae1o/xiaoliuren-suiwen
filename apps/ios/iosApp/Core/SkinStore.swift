import SwiftUI
import UIKit

/// 八套皮肤定义（与 Android/Kuikly `Skin.kt` 逐色值对齐）。
struct SkinDef: Identifiable, Equatable {
    var id: String { key }
    let key: String
    let name: String
    let tag: String
    let dark: Bool
    let bg: Color
    let surface: Color
    let surface2: Color
    let ink: Color
    let dim: Color
    let dim2: Color
    let line: Color
    let line2: Color
    let accent: Color
    let onAccent: Color
    let accentBg: Color
    let accentBg2: Color
    let accentLine: Color
    let jyc: Color
    let ok: Color
    let warn: Color
    let bad: Color

    func veil(_ alpha: Double) -> Color {
        if dark { return .white.opacity(min(0.24, alpha * 0.30)) }
        return (key == "glass" ? Color.white : surface).opacity(alpha)
    }

    func glassFill(control: Bool = false) -> Color {
        let opacity: Double
        switch key {
        case "glass": opacity = 0.27
        case "bw": opacity = 0.38
        case "hei": opacity = 0.58
        case "mg": opacity = 0.70
        case "xuan": opacity = 0.66
        case "qing": opacity = 0.52
        case "dou": opacity = 0.60
        default: opacity = 0.64
        }
        return (key == "glass" ? Color.white : surface).opacity(opacity + (control ? 0.12 : 0))
    }

    var glassEdge: Color {
        if dark { return ink.opacity(key == "hei" ? 0.16 : 0.20) }
        return .white.opacity(key == "glass" ? 0.82 : key == "bw" ? 0.62 : 0.72)
    }
    var cardLine: Color { line2 }

    static func hex(_ v: UInt32, _ a: Double = 1.0) -> Color {
        Color(.sRGB,
              red: Double((v >> 16) & 0xFF) / 255.0,
              green: Double((v >> 8) & 0xFF) / 255.0,
              blue: Double(v & 0xFF) / 255.0,
              opacity: a)
    }

    static func rgba(_ r: Double, _ g: Double, _ b: Double, _ a: Double) -> Color {
        Color(.sRGB, red: r / 255.0, green: g / 255.0, blue: b / 255.0, opacity: a)
    }

    static let all: [SkinDef] = [
        SkinDef(
            key: "bw", name: "黑白", tag: "浅 · 无色相", dark: false,
            bg: hex(0xEFEFEF), surface: hex(0xFFFFFF), surface2: hex(0xECECEE),
            ink: hex(0x0B0B0C), dim: hex(0x3F3F46), dim2: hex(0x6A6A72),
            line: rgba(11, 11, 12, 0.13), line2: rgba(11, 11, 12, 0.30),
            accent: hex(0x0F1013), onAccent: hex(0xFFFEFA),
            accentBg: rgba(15, 16, 19, 0.06), accentBg2: rgba(15, 16, 19, 0.12),
            accentLine: rgba(15, 16, 19, 0.26),
            jyc: hex(0x0B0B0C), ok: hex(0x0B0B0C), warn: hex(0x5F5F66), bad: hex(0x7A7A82)
        ),
        SkinDef(
            key: "hei", name: "黑夜", tag: "深 · 无色相", dark: true,
            bg: hex(0x131316), surface: hex(0x1C1C21), surface2: hex(0x26262C),
            ink: hex(0xEDEDF1), dim: hex(0xC2C2CB), dim2: hex(0x9D9DA8),
            line: rgba(237, 237, 241, 0.14), line2: rgba(237, 237, 241, 0.28),
            accent: hex(0xE8E8EC), onAccent: hex(0x131316),
            accentBg: rgba(232, 232, 236, 0.10), accentBg2: rgba(232, 232, 236, 0.20),
            accentLine: rgba(232, 232, 236, 0.32),
            jyc: hex(0xEDEDF1), ok: hex(0xF2F2F5), warn: hex(0xA9A9B3), bad: hex(0x8B8B95)
        ),
        SkinDef(
            key: "glass", name: "梦幻", tag: "浅 · 流光", dark: false,
            bg: hex(0xF7F5FB), surface: rgba(255, 255, 255, 0.60), surface2: rgba(255, 255, 255, 0.36),
            ink: hex(0x151A24), dim: hex(0x454C5E), dim2: hex(0x6B7385),
            line: rgba(255, 255, 255, 0.66), line2: rgba(21, 26, 36, 0.16),
            accent: hex(0x7766AE), onAccent: hex(0xFFFEFA),
            accentBg: rgba(119, 102, 174, 0.08), accentBg2: rgba(119, 102, 174, 0.14),
            accentLine: rgba(119, 102, 174, 0.28),
            jyc: hex(0x8B6B0B), ok: hex(0x10735A), warn: hex(0x8A6A12), bad: hex(0xB03A34)
        ),
        SkinDef(
            key: "xuan", name: "宣纸", tag: "浅 · 朱砂", dark: false,
            bg: hex(0xF5F3EE), surface: hex(0xFDFBF7), surface2: hex(0xEFECE5),
            ink: hex(0x1B1A17), dim: hex(0x615D55), dim2: hex(0x74706B),
            line: rgba(27, 26, 23, 0.13), line2: rgba(27, 26, 23, 0.26),
            accent: hex(0x9C3B28), onAccent: hex(0xFFFEFA),
            accentBg: rgba(156, 59, 40, 0.07), accentBg2: rgba(156, 59, 40, 0.14),
            accentLine: rgba(156, 59, 40, 0.30),
            jyc: hex(0x1A778A), ok: hex(0x3D6748), warn: hex(0x7D6120), bad: hex(0x8F3325)
        ),
        SkinDef(
            key: "qing", name: "青瓷", tag: "浅 · 靛青", dark: false,
            bg: hex(0xEEF2F1), surface: hex(0xF8FBFA), surface2: hex(0xE3EAE8),
            ink: hex(0x15201E), dim: hex(0x4D615E), dim2: hex(0x6B7C79),
            line: rgba(21, 32, 30, 0.13), line2: rgba(21, 32, 30, 0.26),
            accent: hex(0x2F6F6B), onAccent: hex(0xFFFEFA),
            accentBg: rgba(47, 111, 107, 0.08), accentBg2: rgba(47, 111, 107, 0.16),
            accentLine: rgba(47, 111, 107, 0.32),
            jyc: hex(0xB24B52), ok: hex(0x2F6F6B), warn: hex(0x8A6D1F), bad: hex(0xA8433A)
        ),
        SkinDef(
            key: "dou", name: "豆沙", tag: "浅 · 陶土", dark: false,
            bg: hex(0xF6F1EA), surface: hex(0xFFFCF8), surface2: hex(0xECE4D9),
            ink: hex(0x2A2320), dim: hex(0x6B5C53), dim2: hex(0x84766C),
            line: rgba(42, 35, 32, 0.13), line2: rgba(42, 35, 32, 0.26),
            accent: hex(0xA8543C), onAccent: hex(0xFFFEFA),
            accentBg: rgba(168, 84, 60, 0.08), accentBg2: rgba(168, 84, 60, 0.16),
            accentLine: rgba(168, 84, 60, 0.32),
            jyc: hex(0x2E778B), ok: hex(0x5D6B47), warn: hex(0x8A6A24), bad: hex(0xA8433A)
        ),
        SkinDef(
            key: "dh", name: "敦煌", tag: "浅 · 壁上丹青", dark: false,
            bg: hex(0xF5EEE8), surface: hex(0xFCF7F2), surface2: hex(0xEADDD3),
            ink: hex(0x342922), dim: hex(0x6E5B50), dim2: hex(0x817064),
            line: rgba(58, 42, 28, 0.15), line2: rgba(58, 42, 28, 0.30),
            accent: hex(0x914F40), onAccent: hex(0xFFFEFA),
            accentBg: rgba(145, 79, 64, 0.07), accentBg2: rgba(145, 79, 64, 0.15),
            accentLine: rgba(145, 79, 64, 0.34),
            jyc: hex(0x3C647B), ok: hex(0x467568), warn: hex(0x86672E), bad: hex(0xA8322B)
        ),
        SkinDef(
            key: "mg", name: "莫高窟", tag: "深 · 提灯入窟", dark: true,
            bg: hex(0x2A1A12), surface: hex(0x3A2A1E), surface2: hex(0x4A3422),
            ink: hex(0xF2E6D0), dim: hex(0xC8B496), dim2: hex(0xAF997A),
            line: rgba(242, 230, 208, 0.14), line2: rgba(242, 230, 208, 0.28),
            accent: hex(0xE5B751), onAccent: hex(0x131316),
            accentBg: rgba(229, 183, 81, 0.10), accentBg2: rgba(229, 183, 81, 0.20),
            accentLine: rgba(229, 183, 81, 0.38),
            jyc: hex(0x87A3E4), ok: hex(0x57C3C2), warn: hex(0xE5B751), bad: hex(0xC0554A)
        )
    ]

    static func of(_ key: String) -> SkinDef {
        all.first { $0.key == key } ?? all[0]
    }
}

@MainActor
final class SkinStore: ObservableObject {
    private static let keySkin = "K_SKIN"
    private static let keyPrevLight = "K_SKIN_PREVLIGHT"
    private static let keyFogLevel = "K_FOG_LEVEL"
    private static let keyFogFrozen = "K_FOG_FROZEN"
    private static let darkSkins: Set<String> = ["hei", "mg"]

    @Published var cur: String = "bw"
    @Published var fogLevel: Int = 0
    @Published var pngFrozen: Bool = false
    @Published var realtimeFrozen: Bool = false
    private var prevLight: String = "xuan"

    var def: SkinDef { SkinDef.of(cur) }
    var isDark: Bool { def.dark }

    var fogMoving: Bool {
        fogLevel > 0 && !isFogFrozen(fogLevel)
    }

    init() {
        load()
    }

    func load() {
        pngFrozen = KVStore.get("\(Self.keyFogFrozen)_1") == "true"
        realtimeFrozen = KVStore.get("\(Self.keyFogFrozen)_2") == "true"
        if let raw = KVStore.get(Self.keyFogLevel), let lv = Int(raw) {
            fogLevel = max(0, min(2, lv))
        } else {
            fogLevel = 0
        }
        if let k = KVStore.get(Self.keySkin), SkinDef.all.contains(where: { $0.key == k }) {
            cur = k
        }
        if !isDark {
            prevLight = cur
        } else if let p = KVStore.get(Self.keyPrevLight),
           SkinDef.all.contains(where: { $0.key == p }),
           !Self.darkSkins.contains(p) {
            prevLight = p
        }
        WidgetSharedStore.saveSkin(cur)
    }

    func apply(_ key: String) {
        guard SkinDef.all.contains(where: { $0.key == key }) else { return }
        // 首次从默认黑白切换到夜间也要记住来源，重启后仍能切回去。
        if !isDark { prevLight = cur }
        cur = key
        if !isDark { prevLight = key }
        KVStore.put(Self.keySkin, key)
        KVStore.put(Self.keyPrevLight, prevLight)
        WidgetSharedStore.saveSkin(key)
    }

    func toggleDayNight() {
        if Self.darkSkins.contains(cur) {
            apply(prevLight)
        } else {
            apply("hei")
        }
    }

    func updateFogLevel(_ level: Int) {
        fogLevel = max(0, min(2, level))
        KVStore.put(Self.keyFogLevel, "\(fogLevel)")
    }

    func isFogFrozen(_ level: Int) -> Bool {
        switch level {
        case 1: return pngFrozen
        case 2: return realtimeFrozen
        default: return false
        }
    }

    func toggleFogFrozen(_ level: Int) {
        guard level == 1 || level == 2 else { return }
        let next = !isFogFrozen(level)
        if level == 1 { pngFrozen = next } else { realtimeFrozen = next }
        KVStore.put("\(Self.keyFogFrozen)_\(level)", next ? "true" : "false")
    }

    /// 同步色板到既有 AskCardModel（保持 NativeAskCard / NativeDrawer / DocBlocksView 零改动复用）。
    func sync(to ask: AskCardModel) {
        let d = def
        ask.ink = d.ink
        ask.dim = d.dim
        ask.dim2 = d.dim2
        ask.line = d.line
        ask.face = d.glassFill()
        ask.edge = d.glassEdge
        ask.ctl = d.glassFill()
        ask.track = d.veil(0.26)
        ask.pill = d.veil(0.96)
        ask.primary = d.ink
        ask.onPrimary = d.bg
        ask.accent = d.accent
        ask.jyc = d.jyc
        ask.surface = d.surface
        ask.dark = d.dark
    }
}
