import SwiftUI
import UIKit

/// 统一轻触觉反馈（避免跨文件重复定义）
func xlrHaptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
    let gen = UIImpactFeedbackGenerator(style: style)
    gen.prepare()
    gen.impactOccurred()
}

/// 液态玻璃容器：iOS 26+ 启用系统 `GlassEffectContainer`，使相邻玻璃控件共享采样并具备邻近融合/形变能力；
/// 低版本原样透传内容，不引入额外布局影响。
struct LiquidGlassContainer<Content: View>: View {
    var spacing: CGFloat = 10
    @ViewBuilder var content: () -> Content

    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
    }
}

/// 全 App 统一动效曲线（克制、干脆、零发飘）
let xlrSpringUI: Animation = .spring(response: 0.30, dampingFraction: 0.86)
let xlrSpringPress: Animation = .spring(response: 0.22, dampingFraction: 0.84)

// 由 Button 负责松手命中、滑出取消与辅助操作。系统交互玻璃不叠第二次缩放。
struct GlassPressStyle: ButtonStyle {
    let nativeGlass: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder
    func makeBody(configuration: Configuration) -> some View {
        if #available(iOS 26.0, *), nativeGlass {
            configuration.label
        } else {
            configuration.label
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.965 : 1)
                .opacity(configuration.isPressed ? 0.80 : 1)
                .animation(reduceMotion ? nil : (configuration.isPressed ? .easeOut(duration: 0.085) : xlrSpringPress),
                           value: configuration.isPressed)
        }
    }
}

/// 液态玻璃材质修饰器（统一收口全 App 的 iOS 26+ `.glassEffect` 与 iOS 15–25 回退）。
/// ⚠ 统一附加 `.contentShape(shape)`：避免 iOS 26 上 `Color.clear.glassEffect(...)` 边缘透明区域发生点击穿透。
struct LiquidGlassPlate<S: InsettableShape>: ViewModifier {
    let shape: S
    var tint: Color? = nil
    var interactive: Bool = false
    var fallbackFill: Color? = nil
    var strokeColor: Color = Color.primary.opacity(0.10)
    var strokeWidth: CGFloat = 0.6

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            switch (tint, interactive) {
            case let (t?, true):
                content
                    .contentShape(shape)
                    .glassEffect(.regular.tint(t).interactive(), in: shape)
            case let (t?, false):
                content
                    .contentShape(shape)
                    .glassEffect(.regular.tint(t), in: shape)
            case (nil, true):
                content
                    .contentShape(shape)
                    .glassEffect(.regular.interactive(), in: shape)
            case (nil, false):
                content
                    .contentShape(shape)
                    .glassEffect(.regular, in: shape)
            }
        } else {
            if let fill = fallbackFill {
                content
                    .background(shape.fill(fill))
                    .overlay(shape.strokeBorder(strokeColor, lineWidth: strokeWidth))
                    .contentShape(shape)
            } else {
                content
                    .background(.ultraThinMaterial, in: shape)
                    .overlay(shape.strokeBorder(strokeColor, lineWidth: strokeWidth))
                    .contentShape(shape)
            }
        }
    }
}

/// 液态玻璃背景面（给已自行绘制内容层、只挂背景材质的容器使用，如起卦卡/抽屉/浮层菜单）。
struct LiquidGlassSurface<S: InsettableShape>: View {
    let shape: S
    var tint: Color? = nil
    var interactive: Bool = false
    var fallbackFill: Color? = nil
    var strokeColor: Color = Color.primary.opacity(0.10)
    var strokeWidth: CGFloat = 0.6

    var body: some View {
        Color.clear
            .modifier(
                LiquidGlassPlate(
                    shape: shape,
                    tint: tint,
                    interactive: interactive,
                    fallbackFill: fallbackFill,
                    strokeColor: strokeColor,
                    strokeWidth: strokeWidth
                )
            )
    }
}

/// iOS 26+ 液态玻璃形变标识，低版本静默透传。
struct LiquidGlassIDModifier<ID: Hashable & Sendable>: ViewModifier {
    let id: ID
    let namespace: Namespace.ID

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffectID(id, in: namespace)
        } else {
            content
        }
    }
}

/// iOS 17+ SF Symbol 切换过渡，低版本静默透传。
struct SymbolReplaceTransition: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 17.0, *), !reduceMotion {
            content.contentTransition(.symbolEffect(.replace))
        } else {
            content
        }
    }
}

extension View {
    func liquidGlass<S: InsettableShape>(
        in shape: S,
        tint: Color? = nil,
        interactive: Bool = false,
        fallbackFill: Color? = nil,
        strokeColor: Color = Color.primary.opacity(0.10),
        strokeWidth: CGFloat = 0.6
    ) -> some View {
        modifier(
            LiquidGlassPlate(
                shape: shape,
                tint: tint,
                interactive: interactive,
                fallbackFill: fallbackFill,
                strokeColor: strokeColor,
                strokeWidth: strokeWidth
            )
        )
    }

    func liquidGlassID<ID: Hashable & Sendable>(_ id: ID, in namespace: Namespace.ID) -> some View {
        modifier(LiquidGlassIDModifier(id: id, namespace: namespace))
    }

    func symbolReplaceTransition() -> some View {
        modifier(SymbolReplaceTransition())
    }
}
