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
        if let cur = info["cur"] as? String { current = cur }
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
            if !list.isEmpty { items = list }
        }
        let nextOpen = (info["open"] as? NSNumber)?.boolValue ?? false
        withAnimation(.spring(response: 0.30, dampingFraction: 0.84)) {
            open = nextOpen
        }
    }

    func pick(_ key: String) {
        if !key.isEmpty {
            xlrHaptic(.light)
            current = key
        }
        withAnimation(.spring(response: 0.24, dampingFraction: 0.88)) {
            open = false
        }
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
                    .padding(.top, 94)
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
        .animation(reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 0.84), value: menu.open)
    }

    private var panel: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return VStack(alignment: .leading, spacing: 2) {
            Text("主题")
                .font(.system(size: 10.5))
                .kerning(1.6)
                .foregroundColor(m.dim2)
                .padding(.leading, 10)
                .padding(.top, 6)
                .padding(.bottom, 4)

            ForEach(menu.items) { item in
                let selected = item.id == menu.current
                Button(action: { menu.pick(item.id) }) {
                    HStack(spacing: 10) {
                        swatch(item)
                        Text(item.name)
                            .font(.system(size: 13, weight: selected ? .semibold : .regular))
                            .foregroundColor(selected ? m.accent : m.ink)
                        Spacer(minLength: 4)
                        Text(item.tag)
                            .font(.system(size: 10))
                            .foregroundColor(m.dim2)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(selected ? m.accent.opacity(m.dark ? 0.22 : 0.12) : Color.clear)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(6)
        .frame(width: 216)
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

    /// 皮肤色珠：外圆为皮肤底色 + 细边，正中一颗皮肤主色圆芯（克制、雅致，不喧宾夺主）
    private func swatch(_ item: SkinMenuItem) -> some View {
        ZStack {
            Circle()
                .fill(item.bg)
                .overlay(
                    Circle()
                        .strokeBorder(Color.primary.opacity(m.dark ? 0.24 : 0.16), lineWidth: 0.7)
                )
            Circle()
                .fill(item.accent)
                .frame(width: 5.5, height: 5.5)
        }
        .frame(width: 15, height: 15)
    }
}
