import SwiftUI
import WidgetKit

/// 小组件八套皮肤的底色、文字和星图配色。
struct WidgetPalette {
    let key: String
    let name: String
    let dark: Bool
    let bgTop: Color
    let bgBottom: Color
    let frostTopLeft: Color
    let frostBottomRight: Color
    let ink: Color
    let dim: Color
    let dim2: Color
    /// 浑天经纬环与刻度细丝颜色
    let reticle: Color
    /// 二十八宿星链细丝与星点颜色
    let constellation: Color
    /// 北斗主星辉光色（香槟金 / 朱砂 / 紫微等）
    let starGlow: Color
    /// 北斗主星炽热星核色
    let starCore: Color
    let ok: Color
    let warn: Color
    let bad: Color

    /// 纸墨印刻类浅色皮肤（宣纸/敦煌/豆沙/黑白）对北斗星核增强对比度，保证浅底上依旧璀璨清晰
    var isLightEngraved: Bool {
        !dark
    }

    func gradeColor(_ grade: WidgetJxGrade) -> Color {
        switch grade {
        case .good:    return ok
        case .neutral: return warn
        case .bad:     return bad
        }
    }

    private static func hex(_ v: UInt32, _ a: Double = 1.0) -> Color {
        Color(.sRGB,
              red: Double((v >> 16) & 0xFF) / 255.0,
              green: Double((v >> 8) & 0xFF) / 255.0,
              blue: Double(v & 0xFF) / 255.0,
              opacity: a)
    }

    static let all: [WidgetPalette] = [
        WidgetPalette(
            key: "hei", name: "黑夜", dark: true,
            bgTop: hex(0x1E273B), bgBottom: hex(0x0E1320),
            frostTopLeft: hex(0x6D84B8, 0.28), frostBottomRight: hex(0xD8B979, 0.10),
            ink: hex(0xF6F3EB), dim: hex(0xC5CAD8), dim2: hex(0x8D95AA),
            reticle: hex(0xDCE4F7, 0.15), constellation: hex(0xEFE3C8, 0.56),
            starGlow: hex(0xF3CF82), starCore: hex(0xFFFDF8),
            ok: hex(0xF3CF82), warn: hex(0xD6C39A), bad: hex(0xE08A7E)
        ),
        WidgetPalette(
            key: "mg", name: "莫高窟", dark: true,
            bgTop: hex(0x2B1C14), bgBottom: hex(0x140C08),
            frostTopLeft: hex(0xE5B751, 0.22), frostBottomRight: hex(0x4E8594, 0.15),
            ink: hex(0xF7ECDA), dim: hex(0xCEBA9E), dim2: hex(0x9A856B),
            reticle: hex(0xF4E2C6, 0.15), constellation: hex(0xF2D9A6, 0.56),
            starGlow: hex(0x68CEC9), starCore: hex(0xF5FFFE),
            ok: hex(0x68CEC9), warn: hex(0xF5C765), bad: hex(0xD86B5E)
        ),
        WidgetPalette(
            key: "glass", name: "梦幻", dark: false,
            bgTop: hex(0xECE9F8), bgBottom: hex(0xDDD9F0),
            frostTopLeft: hex(0xFFFFFF, 0.72), frostBottomRight: hex(0x96C5E8, 0.30),
            ink: hex(0x171C2B), dim: hex(0x4C546B), dim2: hex(0x788199),
            reticle: hex(0x3B3566, 0.14), constellation: hex(0x5E4FA1, 0.52),
            starGlow: hex(0x715CB8), starCore: hex(0x3B2B78),
            ok: hex(0x147A60), warn: hex(0x947318), bad: hex(0xB8433D)
        ),
        WidgetPalette(
            key: "xuan", name: "宣纸", dark: false,
            bgTop: hex(0xF7F3EB), bgBottom: hex(0xEAE3D4),
            frostTopLeft: hex(0xFFFFFF, 0.75), frostBottomRight: hex(0xD8B49A, 0.22),
            ink: hex(0x1C1A17), dim: hex(0x5C564D), dim2: hex(0x8A8277),
            reticle: hex(0x2B2620, 0.13), constellation: hex(0x4A4238, 0.50),
            starGlow: hex(0xA63D2A), starCore: hex(0x7D2617),
            ok: hex(0x2E6149), warn: hex(0x937025), bad: hex(0xA63D2A)
        ),
        WidgetPalette(
            key: "qing", name: "青瓷", dark: false,
            bgTop: hex(0xEDF5F3), bgBottom: hex(0xDCEAE7),
            frostTopLeft: hex(0xFFFFFF, 0.76), frostBottomRight: hex(0x86C0B9, 0.26),
            ink: hex(0x132220), dim: hex(0x48615D), dim2: hex(0x748D89),
            reticle: hex(0x1B3B38, 0.13), constellation: hex(0x2B6B66, 0.50),
            starGlow: hex(0x246E68), starCore: hex(0x124A46),
            ok: hex(0x246E68), warn: hex(0x8F7222), bad: hex(0xAD4A41)
        ),
        WidgetPalette(
            key: "dh", name: "敦煌", dark: false,
            bgTop: hex(0xF6EDE4), bgBottom: hex(0xE8D8C9),
            frostTopLeft: hex(0xFFFFFF, 0.70), frostBottomRight: hex(0x8AAEB9, 0.22),
            ink: hex(0x30241D), dim: hex(0x6C584C), dim2: hex(0x947F71),
            reticle: hex(0x4A3525, 0.14), constellation: hex(0x6B4E3D, 0.50),
            starGlow: hex(0x9B4B3B), starCore: hex(0x732E20),
            ok: hex(0x3D7164), warn: hex(0x8E6E30), bad: hex(0xB03B34)
        ),
        WidgetPalette(
            key: "dou", name: "豆沙", dark: false,
            bgTop: hex(0xF7F0E9), bgBottom: hex(0xE9DDD1),
            frostTopLeft: hex(0xFFFFFF, 0.72), frostBottomRight: hex(0xD6A392, 0.24),
            ink: hex(0x29211E), dim: hex(0x6D5D54), dim2: hex(0x96857B),
            reticle: hex(0x3D2E28, 0.13), constellation: hex(0x6E554B, 0.48),
            starGlow: hex(0xA8523A), starCore: hex(0x7D3521),
            ok: hex(0x5A6E48), warn: hex(0x91702A), bad: hex(0xAF4B42)
        ),
        WidgetPalette(
            key: "bw", name: "黑白", dark: false,
            bgTop: hex(0xF5F6F8), bgBottom: hex(0xE6E8EE),
            frostTopLeft: hex(0xFFFFFF, 0.85), frostBottomRight: hex(0xC6CBD8, 0.28),
            ink: hex(0x0E0F12), dim: hex(0x4E505A), dim2: hex(0x828592),
            reticle: hex(0x14151A, 0.13), constellation: hex(0x2C2E36, 0.48),
            starGlow: hex(0x202228), starCore: hex(0x0B0C0E),
            ok: hex(0x18181C), warn: hex(0x686872), bad: hex(0x8A8A94)
        )
    ]

    static func of(_ key: String) -> WidgetPalette {
        all.first { $0.key == key } ?? all[0]
    }
}

extension View {
    /// 保留各皮肤的渐变和角落光色，只替换表面高光。整层仍允许 WidgetKit 移除。
    @ViewBuilder
    func xlrWidgetBackground(_ palette: WidgetPalette) -> some View {
        let backdrop = ZStack {
            LinearGradient(
                colors: [palette.bgTop, palette.bgBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [palette.frostTopLeft, Color.clear],
                center: .topLeading,
                startRadius: 4,
                endRadius: 210
            )
            RadialGradient(
                colors: [palette.frostBottomRight, Color.clear],
                center: .bottomTrailing,
                startRadius: 8,
                endRadius: 190
            )
            if #available(iOS 26.0, *) {
                // 玻璃只覆盖边缘，避免整面折射把青瓷、宣纸等浅色底板提亮成白色。
                Color.clear
                    .glassEffect(.clear, in: ContainerRelativeShape())
                    .environment(\.colorScheme, palette.dark ? .dark : .light)
                    .mask(ContainerRelativeShape().strokeBorder(lineWidth: 2.5))
                    .allowsHitTesting(false)
            } else {
                // 顶部与左侧微折射光泽带（对齐主端 ReadingPlate 光学曲线）
                LinearGradient(
                    stops: [
                        .init(color: .white.opacity(palette.dark ? 0.20 : 0.62), location: 0.0),
                        .init(color: .white.opacity(palette.dark ? 0.03 : 0.14), location: 0.06),
                        .init(color: .clear, location: 0.24),
                        .init(color: .clear, location: 0.88),
                        .init(color: .white.opacity(palette.dark ? 0.05 : 0.22), location: 1.0)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                // 内层柔光玻璃厚边（模拟模压玻璃圆角弧面折射）
                ContainerRelativeShape()
                    .inset(by: 2.2)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                .white.opacity(palette.dark ? 0.14 : 0.50),
                                .white.opacity(palette.dark ? 0.02 : 0.08),
                                .white.opacity(palette.dark ? 0.09 : 0.30)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.8
                    )
                // 外层锐利镜面高光唇线
                ContainerRelativeShape()
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                .white.opacity(palette.dark ? 0.38 : 0.90),
                                .white.opacity(palette.dark ? 0.08 : 0.28),
                                .white.opacity(palette.dark ? 0.22 : 0.55)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.8
                    )
            }
        }
        if #available(iOS 17.0, *) {
            self.containerBackground(for: .widget) {
                backdrop
            }
        } else {
            self.background(backdrop)
        }
    }

    @ViewBuilder
    func xlrWidgetAccentable() -> some View {
        if #available(iOS 16.0, *) {
            self.widgetAccentable()
        } else {
            self
        }
    }
}
