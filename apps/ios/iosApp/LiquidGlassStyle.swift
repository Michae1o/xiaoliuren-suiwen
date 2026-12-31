import SwiftUI
import UIKit

/// 触摸开始时预热，完成有效操作才触发。连续的翻页刻度复用同一个反馈器。
@MainActor
enum TouchFeedback {
    static let enabledKey = "xlr.hapticsEnabled"
    private static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
    }

    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)

    private static func generator(_ style: UIImpactFeedbackGenerator.FeedbackStyle) -> UIImpactFeedbackGenerator {
        switch style {
        case .heavy: return heavy
        case .medium: return medium
        default: return light
        }
    }

    static func prepare(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        guard isEnabled else { return }
        generator(style).prepare()
    }

    static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        guard isEnabled, UIApplication.shared.applicationState == .active else { return }
        let feedback = generator(style)
        feedback.impactOccurred()
        if style == .light { feedback.prepare() }
    }
}

@MainActor
func xlrHaptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
    TouchFeedback.impact(style)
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

extension Animation {
    static func xlrOut(_ seconds: Double) -> Animation {
        .timingCurve(0.22, 1, 0.36, 1, duration: seconds)
    }
    static func xlrIn(_ seconds: Double) -> Animation {
        .timingCurve(0.4, 0, 1, 1, duration: seconds)
    }
}

/// 可操作的控件交给系统 ButtonStyle，材质本身不再响应第二次按压。
enum GlassButtonShape {
    case circle, capsule, rounded(CGFloat)

    var border: ButtonBorderShape {
        switch self {
        case .circle:
            if #available(iOS 17.0, *) { return .circle }
            return .capsule
        case .capsule: return .capsule
        case .rounded(let radius): return .roundedRectangle(radius: radius)
        }
    }
}

extension View {
    @ViewBuilder func nativeGlassButton(_ shape: GlassButtonShape = .capsule,
                                       size: ControlSize = .regular,
                                       prominent: Color? = nil) -> some View {
        if #available(iOS 26.0, *) {
            if let tint = prominent {
                buttonStyle(.glassProminent).tint(tint).buttonBorderShape(shape.border).controlSize(size)
            } else {
                buttonStyle(.glass).buttonBorderShape(shape.border).controlSize(size)
            }
        } else if let tint = prominent {
            buttonStyle(.borderedProminent).tint(tint).buttonBorderShape(shape.border).controlSize(size)
        } else {
            buttonStyle(.bordered).buttonBorderShape(shape.border).controlSize(size)
        }
    }
}

/// 直接把字形和标题交给系统玻璃作前景。单独给透明背景加玻璃时，
/// GlassEffectContainer 可能把相邻的文字也采样进折射层，出现重影。
struct InteractiveGlassSurface<S: InsettableShape>: ViewModifier {
    let shape: S

    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.clear.interactive(), in: shape)
        } else {
            content.overlay(shape.strokeBorder(Color.white.opacity(0.28), lineWidth: 0.6).allowsHitTesting(false))
        }
    }
}

/// 静态玻璃只作背景，保留输入、选区和拖动的原生手势。
struct LiquidGlassSurface<S: InsettableShape>: View {
    let shape: S
    var tint: Color? = nil
    var fallbackFill: Color? = nil
    var strokeColor: Color = Color.primary.opacity(0.10)
    var strokeWidth: CGFloat = 0.6

    var body: some View {
        Group {
            if #available(iOS 26.0, *) {
                if let tint {
                    Color.clear.glassEffect(.regular.tint(tint), in: shape)
                } else {
                    Color.clear.glassEffect(.regular, in: shape)
                }
            } else {
                ZStack {
                    if let fill = fallbackFill { shape.fill(fill) }
                    else { shape.fill(.ultraThinMaterial) }
                    shape.strokeBorder(strokeColor, lineWidth: strokeWidth)
                }
            }
        }.allowsHitTesting(false)
    }
}

/// iOS 17+ SF Symbol 切换过渡，低版本静默透传。
struct SymbolReplaceTransition: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) {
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
        fallbackFill: Color? = nil,
        strokeColor: Color = Color.primary.opacity(0.10),
        strokeWidth: CGFloat = 0.6
    ) -> some View {
        background(LiquidGlassSurface(shape: shape, tint: tint, fallbackFill: fallbackFill,
                                      strokeColor: strokeColor, strokeWidth: strokeWidth))
    }

    func symbolReplaceTransition() -> some View {
        modifier(SymbolReplaceTransition())
    }
}

// 原版阅读卡由平面底色、上下高光、侧光及内描边组成。与系统控件的液态玻璃分开。
private struct ReadingPlate: ViewModifier {
    let d: SkinDef
    let radius: CGFloat
    let control: Bool

    private var profile: (top: Double, side: Double, bottom: Double, tint: Double) {
        switch d.key {
        case "bw": return (0.48, 0.15, 0.055, 0.045)
        case "hei": return (0.30, 0.12, 0.035, 0.035)
        case "glass": return (0.68, 0.24, 0.055, 0.07)
        default: return (0.64, 0.26, 0.12, 0.12)
        }
    }

    func body(content: Content) -> some View {
        let rim = d.dark ? d.ink : Color.white
        let shape = RoundedRectangle(cornerRadius: radius)
        content
            .background {
                ZStack {
                    d.glassFill(control: control)
                    LinearGradient(stops: [
                        .init(color: rim.opacity(profile.top), location: 0),
                        .init(color: rim.opacity(profile.top * 0.12), location: 0.012),
                        .init(color: .clear, location: 0.045),
                        .init(color: .clear, location: 0.94),
                        .init(color: d.ink.opacity(profile.bottom * 0.35), location: 0.99),
                        .init(color: d.ink.opacity(profile.bottom), location: 1)
                    ], startPoint: .top, endPoint: .bottom)
                    LinearGradient(stops: [
                        .init(color: rim.opacity(profile.side), location: 0),
                        .init(color: .clear, location: 0.025),
                        .init(color: .clear, location: 0.975),
                        .init(color: d.accent.opacity(profile.tint), location: 1)
                    ], startPoint: .leading, endPoint: .trailing)
                }
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(d.glassEdge, lineWidth: 1).allowsHitTesting(false))
    }
}

extension View {
    func readingPlate(_ d: SkinDef, radius: CGFloat = 24) -> some View {
        modifier(ReadingPlate(d: d, radius: radius, control: false))
    }

    // 输入框、开关等自带交互的控件不再叠加玻璃的缩放。
    @ViewBuilder func controlGlass(_ d: SkinDef, radius: CGFloat = 99) -> some View {
        if #available(iOS 26.0, *) {
            liquidGlass(in: RoundedRectangle(cornerRadius: radius, style: .continuous),
                        tint: d.surface.opacity(d.dark ? 0.17 : 0.10))
        } else {
            modifier(ReadingPlate(d: d, radius: radius, control: true))
        }
    }
}

struct ReadingPress: ButtonStyle {
    var scale: CGFloat = 0.97
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? scale : 1)
            .opacity(reduceMotion && configuration.isPressed ? 0.75 : 1)
            .animation(reduceMotion ? nil : .interpolatingSpring(mass: 1, stiffness: 520, damping: 35.57),
                       value: configuration.isPressed)
    }
}

/// 需要精确尺寸的控件直接约束系统 UIButton。玻璃与命中区域使用同一 bounds，
/// 不在系统样式外再做一层缩放、亮度、手势或描边。
struct SizedGlassButton: UIViewRepresentable {
    enum Label: Equatable {
        case text(String, CGFloat, CGFloat = 0)
        case symbol(String, CGFloat)
    }

    let label: Label
    let foreground: Color
    var prominent: Color? = nil
    var inset: CGFloat = 0
    var radius: CGFloat? = nil
    var enabled: Bool = true
    var accessory: String? = nil
    var accessibilityName: String? = nil
    var identifier: String? = nil
    let action: () -> Void

    // SwiftUI 重新求值（包括手指拖动）时避免反复重置 UIButton 高亮和玻璃动画。
    struct Face: Equatable {
        let label: Label
        let foreground: Color
        let prominent: Color?
        let inset: CGFloat
        let radius: CGFloat?
        let accessory: String?
    }

    final class Coordinator: NSObject {
        var face: Face?
        var action: () -> Void
        init(_ action: @escaping () -> Void) { self.action = action }
        @objc func fire() { action() }
    }

    func makeCoordinator() -> Coordinator { Coordinator(action) }

    func makeUIView(context: Context) -> UIButton {
        let button = UIButton(type: .system)
        button.addTarget(context.coordinator, action: #selector(Coordinator.fire), for: .primaryActionTriggered)
        button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        button.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        button.setContentHuggingPriority(.defaultLow, for: .vertical)
        return button
    }

    func updateUIView(_ button: UIButton, context: Context) {
        context.coordinator.action = action
        let active = enabled && context.environment.isEnabled
        if button.isEnabled != active { button.isEnabled = active }
        button.accessibilityIdentifier = identifier
        button.accessibilityLabel = accessibilityName
        let face = Face(label: label, foreground: foreground, prominent: prominent,
                        inset: inset, radius: radius, accessory: accessory)
        guard context.coordinator.face != face else { return }
        context.coordinator.face = face
        var config: UIButton.Configuration
        if #available(iOS 26.0, *) {
            config = prominent == nil ? .glass() : .prominentGlass()
        } else {
            config = prominent == nil ? .gray() : .filled()
        }
        config.cornerStyle = radius == nil ? .capsule : .fixed
        if let radius { config.background.cornerRadius = radius }
        config.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: inset, bottom: 0, trailing: inset)
        config.baseForegroundColor = UIColor(foreground)
        if let prominent { config.baseBackgroundColor = UIColor(prominent) }
        switch label {
        case let .symbol(name, size):
            let symbol = UIImage.SymbolConfiguration(pointSize: size, weight: .regular)
            config.preferredSymbolConfigurationForImage = symbol
            config.image = UIImage(systemName: name, withConfiguration: symbol)
        case let .text(title, size, kern):
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: size, weight: .medium), .kern: kern
            ]
            config.attributedTitle = AttributedString(NSAttributedString(string: title, attributes: attributes))
            if let accessory {
                let symbol = UIImage.SymbolConfiguration(pointSize: 9, weight: .medium)
                config.image = UIImage(systemName: accessory, withConfiguration: symbol)
                config.imagePadding = 5
                config.imagePlacement = accessory == "chevron.left" ? .leading : .trailing
            }
        }
        button.configuration = config
        button.titleLabel?.numberOfLines = 1
        button.titleLabel?.adjustsFontSizeToFitWidth = true
        button.titleLabel?.minimumScaleFactor = 0.85
    }
}

extension SizedGlassButton {
    /// 让可见玻璃面占满分配给按钮的宽度与高度，不依赖不同系统的默认边距。
    func fillingRow(height: CGFloat) -> some View {
        GeometryReader { geo in
            self.frame(width: geo.size.width, height: height)
        }.frame(height: height)
    }
}

/// 原版是同一块系统交互玻璃，两个 Button 保留独立点击与辅助功能。
struct SharedGlassCapsule: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular.interactive(), in: Capsule())
        } else {
            content.liquidGlass(in: Capsule())
        }
    }
}
