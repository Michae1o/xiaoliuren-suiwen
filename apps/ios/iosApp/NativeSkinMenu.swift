import SwiftUI
import UIKit

/// 菜单只管理开合。色卡和选中状态直接取自原生主题，展开时不再重建整套数据。
final class SkinMenuModel: ObservableObject {
    @Published var open = false

    @MainActor func pick(_ key: String) {
        if !key.isEmpty {
            xlrHaptic(.light)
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
}

struct NativeSkinMenuOverlay: View {
    @Environment(\.readingLayout) private var layout
    let skin: SkinDef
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
                    .padding(.top, layout.menuTop)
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
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return VStack(alignment: .leading, spacing: 10) {
            Text("主题")
                .font(.system(size: 14, weight: .medium, design: .serif))
                .kerning(1.2)
                .foregroundColor(skin.ink)
                .padding(.leading, 4)

            // 八张卡全部同屏。固定双列一次完成布局，避免展开时再测量懒网格。
            // 采样间距小于卡片间距，八张卡共享容器但各自保留折射边缘。
            LiquidGlassContainer(spacing: 4) {
                VStack(spacing: 9) {
                    ForEach(0..<((SkinDef.all.count + 1) / 2), id: \.self) { row in
                        HStack(spacing: 9) {
                            galleryCard(SkinDef.all[2 * row])
                            if 2 * row + 1 < SkinDef.all.count {
                                galleryCard(SkinDef.all[2 * row + 1])
                            } else {
                                Color.clear.frame(maxWidth: .infinity, maxHeight: 66)
                            }
                        }
                    }
                }
            }
        }
        .padding(12)
        .frame(width: 276)
        .background {
            LiquidGlassSurface(
                shape: shape,
                tint: skin.surface.opacity(skin.dark ? 0.22 : 0.14),
                strokeColor: skin.glassEdge.opacity(skin.dark ? 0.22 : 0.45),
                strokeWidth: 0.6
            )
        }
        .shadow(color: Color.black.opacity(skin.dark ? 0.30 : 0.14), radius: 18, y: 8)
    }

    private func cardGradient(_ item: SkinDef) -> [Color] {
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

    private func galleryCard(_ item: SkinDef) -> some View {
        let cardShape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        let selected = item.id == skin.id
        let titleColor: Color = {
            switch item.id {
            case "bw":   return Color(red: 0.05, green: 0.05, blue: 0.06)
            case "hei":  return Color(red: 0.93, green: 0.93, blue: 0.95)
            case "xuan": return Color(red: 0.11, green: 0.10, blue: 0.09)
            case "mg":   return Color(red: 0.95, green: 0.83, blue: 0.57)
            default:     return item.accent
            }
        }()
        let subColor = item.dark ? Color.white.opacity(0.78) : Color.black.opacity(0.62)
        return Button(action: { menu.pick(item.id) }) {
            ZStack(alignment: .topTrailing) {
                VStack(spacing: 2) {
                    Text(item.name)
                        .font(.system(size: 15, weight: .semibold, design: .serif))
                        .kerning(0.6)
                        .foregroundColor(titleColor)
                        .lineLimit(1)
                    Text(item.tag)
                        .font(.system(size: 10))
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
            .modifier(InteractiveGlassSurface(shape: cardShape))
            .background {
                cardShape.fill(LinearGradient(colors: cardGradient(item),
                                              startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            .overlay {
                if selected {
                    cardShape.strokeBorder(titleColor.opacity(0.52), lineWidth: 1.3)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(cardShape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityLabel(Text(item.name))
        .accessibilityIdentifier("theme.\(item.id)")
    }
}
