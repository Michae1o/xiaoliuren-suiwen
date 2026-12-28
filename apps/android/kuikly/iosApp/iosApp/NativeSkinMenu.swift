import SwiftUI
import UIKit

/// 原生皮肤菜单浮层（iOS）。
/// 列表数据由 Kotlin 侧 `SkinMenu.kt` 通过 `xlrSkinMenu` 推过来（保持 `SKINS` 单一真源），
/// 点选或点外部空白时通过 `xlrSkinMenuPick` 回传（`key` 非空 = 换肤并关闭，空串 = 仅关闭）。
struct SkinMenuItem: Identifiable, Equatable {
    let id: String
    let name: String
    let tag: String
    let bg: Color
    let surface: Color
    let accent: Color
}

final class SkinMenuModel: ObservableObject {
    @Published var open: Bool = false
    @Published var current: String = "xuan"
    @Published var items: [SkinMenuItem] = []

    func apply(_ info: [AnyHashable: Any]?) {
        guard let info else { return }
        if let cur = info["cur"] as? String, current != cur { current = cur }
        if let json = info["items"] as? String,
           let data = json.data(using: .utf8),
           let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            var list: [SkinMenuItem] = []
            for obj in arr {
                let k = (obj["k"] as? String) ?? ""
                let n = (obj["n"] as? String) ?? ""
                let t = (obj["t"] as? String) ?? ""
                let bg = Self.argb((obj["bg"] as? NSNumber)?.int64Value ?? 0xFFEFEFEF)
                let sf = Self.argb((obj["sf"] as? NSNumber)?.int64Value ?? 0xFFFFFFFF)
                let ac = Self.argb((obj["ac"] as? NSNumber)?.int64Value ?? 0xFF0F1013)
                if !k.isEmpty {
                    list.append(SkinMenuItem(id: k, name: n, tag: t, bg: bg, surface: sf, accent: ac))
                }
            }
            if !list.isEmpty && list != items { items = list }
        }
        let nextOpen = (info["open"] as? NSNumber)?.boolValue ?? false
        if nextOpen != open { open = nextOpen }
    }

    func pick(_ key: String) {
        guard open else { return }
        if !key.isEmpty {
            xlrHaptic(.light)
            current = key
        }
        open = false
        NotificationCenter.default.post(
            name: Notification.Name("xlrSkinMenuPick"),
            object: nil,
            userInfo: ["key": key]
        )
    }

    private static func argb(_ v: Int64) -> Color {
        let a = Double((v >> 24) & 0xFF) / 255.0
        let r = Double((v >> 16) & 0xFF) / 255.0
        let g = Double((v >> 8) & 0xFF) / 255.0
        let b = Double(v & 0xFF) / 255.0
        return Color(.sRGB, red: r, green: g, blue: b, opacity: a)
    }
}

struct NativeSkinMenuOverlay: View {
    @ObservedObject var m: AskCardModel
    @ObservedObject var menu: SkinMenuModel
    let topInset: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .topTrailing) {
            if menu.open {
                /* 不压暗背景，方便用户点选时直接对照页面换肤效果 */
                Color.clear
                    .contentShape(Rectangle())
                    .ignoresSafeArea()
                    .onTapGesture { menu.pick("") }

                panel
                    .padding(.top, topInset + 48)
                    .padding(.trailing, 16)
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .asymmetric(
                                insertion: .opacity
                                    .combined(with: .scale(scale: 0.94, anchor: .topTrailing))
                                    .combined(with: .offset(y: -6)),
                                removal: .opacity
                                    .combined(with: .scale(scale: 0.96, anchor: .topTrailing))
                            )
                    )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        .allowsHitTesting(menu.open)
        .accessibilityAction(.escape) { menu.pick("") }
        .animation(reduceMotion ? .easeOut(duration: 0.13) : (menu.open ? xlrSpringUI : .easeOut(duration: 0.18)),
                   value: menu.open)
    }

    private var panel: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let columns = [
            GridItem(.flexible(), spacing: 9),
            GridItem(.flexible(), spacing: 9)
        ]
        return VStack(alignment: .leading, spacing: 10) {
            Text("主题")
                .font(.system(size: 14, weight: .medium, design: .serif))
                .kerning(1.2)
                .foregroundColor(m.ink)
                .padding(.leading, 4)

            LiquidGlassContainer(spacing: 9) {
                LazyVGrid(columns: columns, spacing: 9) {
                    ForEach(menu.items) { item in
                        galleryCard(item, selected: item.id == menu.current)
                    }
                }
            }
        }
        .padding(12)
        .frame(width: 276)
        .background {
            LiquidGlassSurface(
                shape: shape,
                tint: m.surface.opacity(m.dark ? 0.22 : 0.14),
                strokeColor: m.edge.opacity(m.dark ? 0.22 : 0.45),
                strokeWidth: 0.6
            )
        }
        .clipShape(shape)
        .shadow(color: Color.black.opacity(m.dark ? 0.30 : 0.14), radius: 18, y: 8)
    }

    private func isDarkSkin(_ id: String) -> Bool {
        id == "hei" || id == "mg"
    }

    private func cardGradient(_ item: SkinMenuItem) -> [Color] {
        switch item.id {
        case "bw":    return [Color(red: 1.00, green: 1.00, blue: 1.00), Color(red: 0.93, green: 0.93, blue: 0.94), Color(red: 0.86, green: 0.86, blue: 0.89)]
        case "hei":   return [Color(red: 0.16, green: 0.16, blue: 0.19), Color(red: 0.10, green: 0.10, blue: 0.13), Color(red: 0.06, green: 0.07, blue: 0.09)]
        case "glass": return [Color(red: 0.99, green: 0.94, blue: 0.97), Color(red: 0.93, green: 0.90, blue: 0.98), Color(red: 0.88, green: 0.93, blue: 0.99)]
        case "xuan":  return [Color(red: 0.996, green: 0.992, blue: 0.976), Color(red: 0.96, green: 0.94, blue: 0.89), Color(red: 0.91, green: 0.87, blue: 0.81)]
        case "qing":  return [Color(red: 0.95, green: 0.97, blue: 0.97), Color(red: 0.86, green: 0.92, blue: 0.91), Color(red: 0.77, green: 0.86, blue: 0.84)]
        case "dou":   return [Color(red: 0.98, green: 0.95, blue: 0.93), Color(red: 0.91, green: 0.82, blue: 0.78), Color(red: 0.85, green: 0.72, blue: 0.67)]
        case "dh":    return [Color(red: 0.99, green: 0.96, blue: 0.93), Color(red: 0.95, green: 0.89, blue: 0.82), Color(red: 0.90, green: 0.80, blue: 0.72)]
        case "mg":    return [Color(red: 0.20, green: 0.13, blue: 0.08), Color(red: 0.29, green: 0.18, blue: 0.11), Color(red: 0.42, green: 0.26, blue: 0.14)]
        default:      return [item.surface, item.bg]
        }
    }

    private func galleryCard(_ item: SkinMenuItem, selected: Bool) -> some View {
        let cardShape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        let dark = isDarkSkin(item.id)
        let titleColor: Color = {
            switch item.id {
            case "bw":   return Color(red: 0.05, green: 0.05, blue: 0.06)
            case "hei":  return Color(red: 0.93, green: 0.93, blue: 0.95)
            case "xuan": return Color(red: 0.11, green: 0.10, blue: 0.09)
            case "mg":   return Color(red: 0.95, green: 0.83, blue: 0.57)
            default:     return item.accent
            }
        }()
        let subColor = dark ? Color.white.opacity(0.76) : Color.black.opacity(0.64)
        let strokeColor: Color = selected
            ? item.accent.opacity(dark ? 0.90 : 0.78)
            : (dark ? Color.white.opacity(0.16) : Color.black.opacity(0.10))

        return Button(action: { menu.pick(item.id) }) {
            ZStack(alignment: .topTrailing) {
                VStack(spacing: 2) {
                    Text(item.name)
                        .font(.system(size: 15, weight: .semibold, design: .serif))
                        .kerning(0.6)
                        .foregroundColor(titleColor)
                        .lineLimit(1)
                    Text(item.tag)
                        .font(.system(size: 11))
                        .foregroundColor(subColor)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 8)

                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(titleColor)
                        .padding(.top, 7)
                        .padding(.trailing, 8)
                }
            }
            .frame(height: 66)
            .background(
                LinearGradient(
                    colors: cardGradient(item),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(cardShape)
            .liquidGlass(
                in: cardShape,
                tint: item.bg.opacity(dark ? 0.28 : 0.18),
                interactive: true,
                fallbackFill: Color.clear,
                strokeColor: strokeColor,
                strokeWidth: 0
            )
            .overlay(
                cardShape
                    .strokeBorder(strokeColor, lineWidth: selected ? 1.5 : 0.7)
                    .allowsHitTesting(false)
            )
            .contentShape(cardShape)
        }
        .buttonStyle(GlassPressStyle(nativeGlass: true))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.name + "，" + item.tag)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
