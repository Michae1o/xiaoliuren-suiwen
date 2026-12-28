import SwiftUI

/// 原生全局提示胶囊（iOS）。
/// 替换 Kuikly 侧纯黑方块并彻底取消全屏点击拦截：提示显示期间底层交互照常可用。
/// 桥接：Kotlin → Swift `xlrToast`（`msg`: String）。
final class ToastModel: ObservableObject {
    @Published var message: String = ""
    @Published var visible: Bool = false
    private var token: Int = 0

    func show(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            withAnimation(.easeOut(duration: 0.18)) { visible = false }
            return
        }
        token += 1
        let mine = token
        message = trimmed
        withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
            visible = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [weak self] in
            guard let self, self.token == mine else { return }
            withAnimation(.easeOut(duration: 0.22)) {
                self.visible = false
            }
        }
    }
}

struct NativeToastOverlay: View {
    @ObservedObject var m: AskCardModel
    @ObservedObject var toast: ToastModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack {
            Spacer(minLength: 0)
            if toast.visible && !toast.message.isEmpty {
                Text(toast.message)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(m.ink)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .liquidGlass(
                        in: Capsule(),
                        tint: m.surface.opacity(m.dark ? 0.30 : 0.20),
                        strokeColor: m.edge.opacity(m.dark ? 0.22 : 0.40),
                        strokeWidth: 0.6
                    )
                    .shadow(color: Color.black.opacity(m.dark ? 0.28 : 0.12), radius: 14, y: 6)
                    .padding(.horizontal, 28)
                    .padding(.bottom, 96)
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .opacity
                                .combined(with: .scale(scale: 0.94))
                                .combined(with: .offset(y: 12))
                    )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(toast.visible ? toast.message : "")
    }
}
