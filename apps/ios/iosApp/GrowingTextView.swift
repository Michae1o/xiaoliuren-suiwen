import SwiftUI
import UIKit

/// 原生输入框（UITextView 包一层）。
///
/// 为什么不用 SwiftUI 的 `TextEditor`：
///   ① 它没有「无背景」的开关（`.scrollContentBackground` 是 iOS 16 才有的，本工程最低 15）；
///   ② 排版参数（行高/内边距）压不干净，占位字和正文对不齐 —— 而这张卡要跟 Kotlin 那版逐像素对。
///   UITextView 能直接给 `textContainerInset = .zero`、`lineFragmentPadding = 0`，
///   行高用 NSParagraphStyle 固定，跟 Kotlin 的 `lineHeight` 完全一致。
struct GrowingTextView: UIViewRepresentable {

    @Binding var text: String
    var fontSize: CGFloat
    var lineHeight: CGFloat
    var color: UIColor
    var maxLines: Int
    /// 文本高度变了（pt）——父级用它撑卡
    var onHeight: (CGFloat) -> Void
    /// 回车键（键盘右下角「发送」）按下时回调：起卦用它
    var onSubmit: (() -> Void)? = nil
    /// 键盘上方加一条「完成」工具条（抽屉里的输入框用：点了能收键盘）
    var showsDoneBar: Bool = false
    /// 开始/结束编辑（记录详情用它决定：写「实际情况」的时候要把底下那根接着问栏收起来）
    var onFocus: ((Bool) -> Void)? = nil
    /// 能不能输入。卡不在壹页时置 false ⇒ 顺手 resign，键盘不可能再挂在这张卡上
    ///
    var editable: Bool = true
    /// 递增时若当前可编辑，自动拉起焦点与键盘（供小组件「问一事…」深链直达输入）。
    var focusToken: Int = 0

    private final class InputView: UITextView {
        var widthChanged: ((UITextView) -> Void)?
        private var lastWidth: CGFloat = 0

        override func layoutSubviews() {
            super.layoutSubviews()
            guard bounds.width > 1, bounds.width != lastWidth else { return }
            lastWidth = bounds.width
            widthChanged?(self)
        }
    }

    func makeUIView(context: Context) -> UITextView {
        let tv = InputView()
        tv.widthChanged = { [weak coordinator = context.coordinator] in
            coordinator?.measureHeight($0, deferred: true)
        }
        tv.backgroundColor = .clear
        tv.textContainerInset = .zero
        tv.textContainer.lineFragmentPadding = 0
        tv.isScrollEnabled = true
        tv.showsVerticalScrollIndicator = false
        tv.autocorrectionType = .no
        tv.spellCheckingType = .no
        tv.returnKeyType = .send
        tv.delegate = context.coordinator
        tv.setContentHuggingPriority(.defaultLow, for: .vertical)
        if showsDoneBar {
            let bar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 0, height: 44))
            bar.items = [
                UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil),
                UIBarButtonItem(title: "完成", style: .done,
                                target: context.coordinator, action: #selector(Coordinator.done)),
            ]
            bar.sizeToFit()
            tv.inputAccessoryView = bar
        }
        return tv
    }

    func updateUIView(_ tv: UITextView, context: Context) {
        context.coordinator.parent = self
        /* 卡不在壹页：先把焦点交出去再禁编辑 —— 顺序反过来的话 resign 会被 isEditable 挡掉，
           键盘就会挂在一个看不见的输入框上。 */
        if !editable {
            if tv.isFirstResponder { tv.resignFirstResponder() }
            if tv.isEditable { tv.isEditable = false }
        } else if !tv.isEditable {
            tv.isEditable = true
        }
        // SwiftUI 的父层隐藏不一定传递给 UIKit 子视图，离屏输入框不能留在读屏导航中。
        if tv.isAccessibilityElement != editable { tv.isAccessibilityElement = editable }
        if tv.accessibilityElementsHidden != !editable { tv.accessibilityElementsHidden = !editable }
        if tv.isUserInteractionEnabled != editable { tv.isUserInteractionEnabled = editable }
        let replaced = tv.text != text
        if replaced { tv.text = text }
        let needsStyle = tv.font?.pointSize != fontSize || tv.textColor != color ||
            context.coordinator.lastLineHeight != lineHeight
        if replaced || needsStyle {
            let font = UIFont.systemFont(ofSize: fontSize)
            if tv.font != font { tv.font = font }
            if tv.textColor != color { tv.textColor = color }
            tv.typingAttributes = attrs()
            context.coordinator.lastLineHeight = lineHeight
        }
        if editable && focusToken != context.coordinator.lastFocusToken {
            context.coordinator.lastFocusToken = focusToken
            if !tv.isFirstResponder {
                DispatchQueue.main.async {
                    if tv.isEditable && !tv.isFirstResponder {
                        tv.becomeFirstResponder()
                    }
                }
            }
        }
        context.coordinator.measureHeight(tv, deferred: true)
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    private func attrs() -> [NSAttributedString.Key: Any] {
        let ps = NSMutableParagraphStyle()
        ps.minimumLineHeight = lineHeight
        ps.maximumLineHeight = lineHeight
        return [
            .font: UIFont.systemFont(ofSize: fontSize),
            .foregroundColor: color,
            .paragraphStyle: ps,
        ]
    }

    static func measure(_ s: String, width: CGFloat, size: CGFloat, lineHeight: CGFloat, maxLines: Int) -> CGFloat {
        let f = UIFont.systemFont(ofSize: size)
        let r = (s as NSString).boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: f],
            context: nil
        )
        let lines = min(CGFloat(maxLines), max(1, ceil(r.height / lineHeight)))
        return lines * lineHeight
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: GrowingTextView
        var lastLineHeight: CGFloat?
        var lastFocusToken: Int = 0
        private struct Measurement: Equatable {
            let text: String
            let width, size, lineHeight: CGFloat
            let maxLines: Int
        }
        private var last: Measurement?
        private var reported: CGFloat?

        init(_ p: GrowingTextView) { parent = p }

        // UITextView 的输入、SwiftUI 的状态回传、布局回调常指向同一份内容。
        // 每份只测一次，只在行数变化时撑卡。已过期的异步结果不得把新高度顶回去。
        func measureHeight(_ tv: UITextView, deferred: Bool) {
            guard tv.bounds.width > 1 else { return }
            let input = Measurement(text: tv.text ?? "", width: tv.bounds.width, size: parent.fontSize,
                                    lineHeight: parent.lineHeight, maxLines: parent.maxLines)
            guard input != last else { return }
            last = input
            let height = GrowingTextView.measure(input.text.isEmpty ? " " : input.text, width: input.width,
                                                 size: input.size, lineHeight: input.lineHeight, maxLines: input.maxLines)
            guard height != reported else { return }
            let publish = { [weak self] in
                guard let self, self.last == input, self.reported != height else { return }
                self.reported = height
                self.parent.onHeight(height)
            }
            if deferred { DispatchQueue.main.async { publish() } }
            else { publish() }
        }

        func textView(_ tv: UITextView, shouldChangeTextIn range: NSRange,
                      replacementText text: String) -> Bool {
            if text == "\n" {
                parent.onSubmit?()
                return false
            }
            return true
        }
        @objc func done() {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                            to: nil, from: nil, for: nil)
        }
        func textViewDidBeginEditing(_ tv: UITextView) {
            parent.onFocus?(true)
        }

        func textViewDidEndEditing(_ tv: UITextView) {
            parent.onFocus?(false)
        }

        func textViewDidChange(_ tv: UITextView) {
            parent.text = tv.text
            measureHeight(tv, deferred: false)
        }
    }
}
