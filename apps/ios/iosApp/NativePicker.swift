import SwiftUI

/// 原生选择器（起卦时辰 / 事类 / 年 / 月 / 日）。
///
/// 为什么搬到 Swift（2026-11-09 用户三点）：
///   ① 自绘弹层是**一次性把所有选项铺开**的，不是可滚动的系统控件；
///   ② 观感不是 iOS 原生选择器；
///   ③ 它是画在页面里的一层，点它的空白处会漏到后面那颗按钮上。
/// 这里用系统 `Picker(...).pickerStyle(.wheel)`（底下就是 UIPickerView）+ sheet：
/// 模态（吃掉全部点击）、天然可滚动、动效跟系统一致。
///
struct NativePickerSheet: View {
    @ObservedObject var c: PickerCenter

    var body: some View {
        VStack(spacing: 0) {
            LiquidGlassContainer(spacing: 10) {
                HStack {
                    SizedGlassButton(label: .text("取消", 15), foreground: .secondary, inset: 14) {
                        xlrHaptic()
                        c.finish(cancelled: true)
                    }.fixedSize(horizontal: true, vertical: false).frame(height: 34)
                    Spacer()
                    Text(c.title).font(.headline)
                    Spacer()
                    SizedGlassButton(label: .text("完成", 15), foreground: .primary, inset: 14) {
                        xlrHaptic()
                        c.finish(cancelled: false)
                    }.fixedSize(horizontal: true, vertical: false).frame(height: 34)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 8)

            Picker("", selection: $c.index) {
                ForEach(Array(c.labels.enumerated()), id: \.offset) { i, s in
                    Text(s).tag(i)
                }
            }
            .pickerStyle(.wheel)
            .labelsHidden()
            .frame(maxWidth: .infinity)
            .frame(height: 216)

            Spacer(minLength: 8)
        }
        .modifier(SheetChrome())
        .onDisappear {
            // 下滑关闭时释放尚未提交的选择。
            c.finish(cancelled: true)
        }
    }
}

/// iOS 16+ 才有 detents / 拖动指示；deployment target 是 15，按版本套。
private struct SheetChrome: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 16.0, *) {
            content
                .presentationDetents([.height(300)])
                .presentationDragIndicator(.visible)
        } else {
            content
        }
    }
}

final class PickerCenter: ObservableObject {
    static let shared = PickerCenter()

    @Published var show = false
    @Published var index = 0
    @Published var title = ""
    @Published var labels: [String] = []

    private var values: [String] = []
    /// 已经「结束」过就不再重复回传（下滑关掉时 onDisappear 会再走一遍 finish）
    private var pending = false
    private var onPick: ((String) -> Void)?

    func present(title: String, values: [String], labels: [String], selected: String,
                 onPick: @escaping (String) -> Void) {
        self.onPick = onPick
        self.title = title
        self.labels = labels
        self.values = values
        index = values.firstIndex(of: selected) ?? 0
        pending = true
        show = true
    }

    func finish(cancelled: Bool) {
        guard pending else { return }
        pending = false
        show = false
        defer { onPick = nil }
        if !cancelled, values.indices.contains(index) { onPick?(values[index]) }
    }
}
