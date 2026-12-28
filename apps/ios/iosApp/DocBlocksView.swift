import SwiftUI
import UIKit

/// 断辞正文排版 —— 逐条照 Android `DocView.kt` 的 `docBlocks` / `DocBlockView`
/// （小程序 `pages/yi/yi.js` 也是同一套，三端口径一致）。
///
/// 规则：
///   · 空行           ⇒ 段距 7
///   · 【xxx】余下     ⇒ 小标题（13/21 · 500 · 墨色，上 14 下 4）
///   · 首块正文：前面没有小标题且 bigFirst ⇒ kind 1（本机速断：判词 30/42 衬线判定色）
///               否则                    ⇒ kind 2（模型结论：判词同样 30；
///                                          整句不是判词时 ≤16 字用 30/37、更长用 20/31）
///   · 其余           ⇒ 普通正文 13.5/26
///   判词写法 `**判词**（括注）余下` ⇒ 判词判定色、括注 17/28 降灰、余下照常。
///
/// ⚠ 之前这里是 `Text(r.duanci)` 直接贴原串，所以 `**暴雨**` 这种 markdown 标记原样露出来
///   （用户 2026-11-10 点名）。
struct DocBlocksView: View {
    @ObservedObject var m: AskCardModel
    let raw: String
    /// 首块要不要立成大字：本机速断 true、模型断辞 false
    var bigFirst: Bool = true
    /// 窄容器（如侧边详情抽屉）收紧大字判词与括注比例，避免孤字换行
    var compact: Bool = false
    var heightLimit: CGFloat? = nil
    var selectionActive = true
    var streaming = false

    private struct DocumentStyle: Equatable {
        let ink, dim, dim2, verdict: Color
        let compact: Bool
    }
    @State private var document = ReadingDocument<DocumentStyle>()

    private static let reVerdict = try! NSRegularExpression(
        pattern: "^(\\*\\*)?([^（）()]{1,16})（([^（）]{0,44})）(\\*\\*)?(.*)$"
    )

    private static let reBold = try! NSRegularExpression(pattern: "\\*\\*(.+?)\\*\\*")

    private static func stripBold(_ s: String) -> String {
        guard s.contains("**") else { return s }
        return reBold.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: s.utf16.count), withTemplate: "$1")
    }

    var body: some View {
        // 结果页和卦例详情共用一份可跨段选字的原生文档。
        SelectableBodyText(attributedText: selectableDocument(), limit: heightLimit,
                           active: selectionActive, streaming: streaming)
    }

    private func selectableDocument() -> NSAttributedString {
        let style = DocumentStyle(ink: m.ink, dim: m.dim, dim2: m.dim2, verdict: m.jyc, compact: compact)
        return document.render(raw, bigFirst: bigFirst, style: style, draw: drawBlock)
    }

    private func drawBlock(_ b: ReadingBlock, _ result: NSMutableAttributedString, _ pendingGap: inout CGFloat) {
        func append(_ text: String, size: CGFloat, color: Color,
                    weight: UIFont.Weight = .regular, serif: Bool = false,
                    lineHeight: CGFloat? = nil, before: CGFloat = 0, after: CGFloat = 0,
                    kern: CGFloat = 0, markdown: Bool = false) {
            let paragraph = NSMutableParagraphStyle()
            paragraph.paragraphSpacingBefore = pendingGap + before
            paragraph.paragraphSpacing = after
            if let height = lineHeight {
                paragraph.minimumLineHeight = height
                paragraph.maximumLineHeight = height
            }
            let base = UIFont.systemFont(ofSize: size, weight: weight)
            let font = serif ? UIFont(descriptor: base.fontDescriptor.withDesign(.serif) ?? base.fontDescriptor, size: size) : base
            if result.length > 0 { result.append(NSAttributedString(string: "\n")) }
            let parsed: AttributedString? = markdown ? (try? AttributedString(
                markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
            )) : nil
            let visible = parsed.map { String($0.characters) } ?? text
            let span = NSMutableAttributedString(string: visible, attributes: [
                .font: font, .foregroundColor: UIColor(color),
                .paragraphStyle: paragraph, .kern: kern
            ])
            if let parsed = parsed {
                var offset = 0
                for run in parsed.runs {
                    let length = String(parsed[run.range].characters).utf16.count
                    var traits = font.fontDescriptor.symbolicTraits
                    if run.inlinePresentationIntent?.contains(.stronglyEmphasized) == true { traits.insert(.traitBold) }
                    if run.inlinePresentationIntent?.contains(.emphasized) == true { traits.insert(.traitItalic) }
                    if let descriptor = font.fontDescriptor.withSymbolicTraits(traits) {
                        span.addAttribute(.font, value: UIFont(descriptor: descriptor, size: size),
                                          range: NSRange(location: offset, length: length))
                    }
                    offset += length
                }
            }
            result.append(span)
            pendingGap = 0
        }
        let leadSize: CGFloat = compact ? 22 : 30
        let longLeadSize: CGFloat = compact ? 19 : 20
        let noteSize: CGFloat = compact ? 13.5 : 17
        let bodySize: CGFloat = compact ? 14 : 13.5
        let bodyLineH: CGFloat = compact ? 25 : 26
        let leadKern: CGFloat = compact ? 0.6 : 1.0
        switch b {
        case .gap: pendingGap += bigFirst ? (compact ? 8 : 7) : 10
        case .note(let text):
            append(text, size: compact ? 13 : 13.5, color: m.dim2, lineHeight: 21, before: 3, after: 3, kern: 0.3)
        case .h(let text):
            append(Self.stripBold(text), size: 13, color: m.ink,
                   weight: compact ? .semibold : .medium,
                   lineHeight: compact ? nil : 21, before: compact ? 16 : 14, after: compact ? 5 : 4)
        case .p(let text, let kind):
            guard kind == 1 || kind == 2 else {
                append(text, size: bodySize, color: m.dim, lineHeight: bodyLineH, markdown: true)
                return
            }
            let clean = Self.stripBold(text)
            if let v = Self.verdict(clean) {
                if compact {
                    append(v.lead, size: leadSize, color: m.jyc, weight: .medium, serif: true,
                           lineHeight: 30, after: 2, kern: leadKern)
                    if !v.note.isEmpty {
                        append(v.note, size: noteSize, color: m.dim2, weight: .regular,
                               lineHeight: 20, before: 0, after: 6, kern: 0.4)
                    }
                } else {
                    append(v.lead, size: leadSize, color: m.jyc, weight: .medium, serif: true, lineHeight: 42, kern: leadKern)
                    result.append(NSAttributedString(string: "（" + v.note + "）", attributes: [
                        .font: UIFont.systemFont(ofSize: noteSize), .foregroundColor: UIColor(m.dim2),
                        .baselineOffset: 6, .paragraphStyle: result.attribute(.paragraphStyle, at: result.length - 1, effectiveRange: nil) ?? NSParagraphStyle.default
                    ]))
                }
                if !v.tail.isEmpty { append(v.tail, size: bodySize, color: m.dim, lineHeight: bodyLineH, before: 2, markdown: true) }
            } else {
                append(clean, size: kind == 1 || clean.count <= 16 ? leadSize : longLeadSize,
                       color: m.jyc, weight: .medium, serif: true,
                       lineHeight: compact ? 30 : (kind == 1 ? 42 : clean.count <= 16 ? 37 : 31), after: compact ? 6 : 0, kern: leadKern)
            }
        }
    }

    private struct Verdict {
        let lead: String, note: String, tail: String
    }

    private static func verdict(_ s: String) -> Verdict? {
        let ns = s as NSString
        guard let mm = Self.reVerdict.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else {
            return nil
        }
        return Verdict(lead: Self.stripBold(ns.substring(with: mm.range(at: 2))),
                       note: ns.substring(with: mm.range(at: 3)),
                       tail: Self.stripBold(ns.substring(with: mm.range(at: 5))))
    }
}

// 追问输入和流式回调会让父视图更新。只在文本或样式变化时创建历史问答的富文本。
fileprivate struct BodyTextStyle: Equatable {
    let size: CGFloat
    let color: Color
    let spacing: CGFloat
    let weight: UIFont.Weight
    let serif: Bool
    let boldRuns: Bool

    @MainActor func render(_ text: String) -> NSAttributedString {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        let font = serif ? UIFont(descriptor: base.fontDescriptor.withDesign(.serif) ?? base.fontDescriptor, size: size) : base
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = spacing
        let foreground = UIColor(color)
        let result = NSMutableAttributedString(string: "")
        let parts = boldRuns ? text.components(separatedBy: "**") : [text]
        for (i, part) in parts.enumerated() {
            let face = i % 2 == 1 ? UIFont.systemFont(ofSize: size, weight: .medium) : font
            result.append(NSAttributedString(string: part, attributes: [
                .font: face, .foregroundColor: foreground, .paragraphStyle: paragraph
            ]))
        }
        return result
    }
}

fileprivate enum BodyTextContent {
    case formatted(NSAttributedString)
    case plain(String, BodyTextStyle)
}

/// Read-only UIKit text supplies the iOS selection handles (not a copy-all menu).
/// It expands inside the outer ScrollView instead of introducing nested scrolling.
struct SelectableBodyText: UIViewRepresentable {
    private let content: BodyTextContent

    var limit: CGFloat?
    var active = true
    var streaming = false

    init(attributedText: NSAttributedString, limit: CGFloat? = nil, active: Bool = true, streaming: Bool = false) {
        content = .formatted(attributedText)
        self.limit = limit
        self.active = active
        self.streaming = streaming
    }

    init(_ text: String, size: CGFloat, color: Color, spacing: CGFloat = 0,
         weight: UIFont.Weight = .regular, serif: Bool = false, boldRuns: Bool = false, active: Bool = true) {
        self.active = active
        content = .plain(text, BodyTextStyle(size: size, color: color, spacing: spacing, weight: weight,
                                             serif: serif, boldRuns: boldRuns))
    }

    func makeUIView(context: Context) -> SelectionTextView {
        let view = SelectionTextView()
        view.isEditable = false
        view.isSelectable = active
        view.delegate = view
        view.isScrollEnabled = limit != nil
        view.contentInsetAdjustmentBehavior = .never
        view.alwaysBounceVertical = false
        view.backgroundColor = .clear
        view.textContainerInset = limit == nil ? .zero : UIEdgeInsets(top: 12, left: 18, bottom: 12, right: 18)
        view.textContainer.lineFragmentPadding = 0
        view.dataDetectorTypes = []
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.required, for: .vertical)
        return view
    }

    func updateUIView(_ view: SelectionTextView, context: Context) {
        if view.heightLimit != limit {
            view.heightLimit = limit
            view.invalidateIntrinsicContentSize()
        }
        view.updateDocument(content, active: active, streaming: streaming)
    }

    @available(iOS 16.0, *)
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: SelectionTextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width > 0 else { return nil }
        return CGSize(width: width, height: uiView.fittedHeight(width))
    }

    static func dismantleUIView(_ view: SelectionTextView, coordinator: ()) {
        view.clearSelection()
        view.delegate = nil
    }
}

final class SelectionTextView: UITextView, UITextViewDelegate {
    static let activityChanged = Notification.Name("xlrSelectionChanged")
    private static weak var owner: SelectionTextView? {
        didSet {
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: SelectionTextView.activityChanged, object: nil)
            }
        }
    }
    static func dismissUnlessHandle(at point: CGPoint) {
        guard let owner, let range = owner.selectedTextRange else { cancelSelection(); return }
        let local = owner.convert(point, from: owner.window)
        let nearHandle = [range.start, range.end].contains { endpoint in
            owner.caretRect(for: endpoint).insetBy(dx: -30, dy: -32).contains(local)
        }
        if !nearHandle { cancelSelection() }
    }
    static var hasSelection: Bool { owner != nil }
    static func cancelSelection() { owner?.clearSelection() }

    private var changing = false
    private var streaming = false
    private var outsideTap: UITapGestureRecognizer?
    private weak var pausedScroll: UIScrollView?
    private var streamCaret: UIView?
    private weak var previousDocument: NSAttributedString?
    private var plainSource: (text: String, style: BodyTextStyle)?
    private var measurement: (width: CGFloat, height: CGFloat)?

    private func caretView() -> UIView {
        if let streamCaret { return streamCaret }
        let bar = UIView()
        bar.isUserInteractionEnabled = false
        bar.layer.cornerRadius = 0.75
        addSubview(bar)
        streamCaret = bar
        return bar
    }

    fileprivate func updateDocument(_ content: BodyTextContent, active: Bool, streaming: Bool) {
        self.streaming = active && streaming
        if !active && (isSelectable || Self.owner === self) { clearSelection() }
        if isSelectable != active { isSelectable = active }
        if accessibilityElementsHidden != !active { accessibilityElementsHidden = !active }
        if isAccessibilityElement != active { isAccessibilityElement = active }
        let next: NSAttributedString
        switch content {
        case .formatted(let document):
            plainSource = nil
            next = document
        case .plain(let text, let style):
            if let plainSource, style == plainSource.style, text.utf8.elementsEqual(plainSource.text.utf8) {
                updateCursor()
                return
            }
            plainSource = (text, style)
            next = style.render(text)
        }
        if previousDocument !== next && !attributedText.isEqual(to: next) {
            measurement = nil
            let previous = attributedText.string
            let selected = selectedRange
            let offset = contentOffset
            changing = true
            attributedText = next
            if active, selected.location != NSNotFound, selected.length > 0,
               NSMaxRange(selected) <= next.length, NSMaxRange(selected) <= (previous as NSString).length,
               (next.string as NSString).substring(with: selected) == (previous as NSString).substring(with: selected) {
                selectedRange = selected
            } else {
                selectedRange = NSRange(location: 0, length: 0)
            }
            changing = false
            invalidateIntrinsicContentSize()
            if isScrollEnabled && !previous.isEmpty {
                layoutIfNeeded()
                setContentOffset(CGPoint(x: 0, y: min(max(0, offset.y), max(0, contentSize.height - bounds.height))), animated: false)
            }
            previousDocument = next
            updateSelection()
        } else {
            previousDocument = next
            updateCursor()
        }
    }

    func textViewDidChangeSelection(_ textView: UITextView) {
        if !changing { updateSelection() }
    }

    private func updateSelection() {
        if isSelectable && selectedRange.length > 0 && window != nil {
            if Self.owner !== self {
                Self.owner?.clearSelection()
                Self.owner = self
                // 拖手柄时仅暂停外层纵向滚动，保留 UITextView 自己的选字和滚动。
                var parent = superview
                while let view = parent {
                    if let scroll = view as? UIScrollView, scroll.isScrollEnabled {
                        pausedScroll = scroll
                        scroll.isScrollEnabled = false
                        break
                    }
                    parent = view.superview
                }
                let tap = UITapGestureRecognizer(target: self, action: #selector(tapOutside(_:)))
                tap.cancelsTouchesInView = false
                tap.delaysTouchesEnded = false
                window?.addGestureRecognizer(tap)
                outsideTap = tap
            }
        } else if Self.owner === self {
            releaseSelection()
        }
        updateCursor()
    }

    @objc private func tapOutside(_ tap: UITapGestureRecognizer) {
        if !bounds.contains(tap.location(in: self)) { clearSelection() }
    }

    private func releaseSelection() {
        if let tap = outsideTap { tap.view?.removeGestureRecognizer(tap) }
        outsideTap = nil
        pausedScroll?.isScrollEnabled = true
        pausedScroll = nil
        if Self.owner === self { Self.owner = nil }
    }

    func clearSelection() {
        releaseSelection()
        if selectedRange.length > 0 { selectedRange = NSRange(location: 0, length: 0) }
        if isFirstResponder { resignFirstResponder() }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { releaseSelection() }
        updateCursor()
    }

    private func updateCursor() {
        guard streaming, window != nil, selectedRange.length == 0, attributedText.length > 0, bounds.width > 0 else {
            hideCursor()
            return
        }
        let caret = caretRect(for: endOfDocument)
        guard !caret.isNull, !caret.isInfinite else { hideCursor(); return }
        let streamCaret = caretView()
        let h = min(16, max(8, caret.height))
        streamCaret.frame = CGRect(x: caret.minX, y: caret.midY - h / 2, width: 1.5, height: h)
        streamCaret.backgroundColor = attributedText.attribute(.foregroundColor, at: attributedText.length - 1, effectiveRange: nil) as? UIColor ?? .label
        streamCaret.isHidden = false
        if UIAccessibility.isReduceMotionEnabled {
            streamCaret.layer.removeAnimation(forKey: "streamBlink")
        } else if streamCaret.layer.animation(forKey: "streamBlink") == nil {
            let pulse = CABasicAnimation(keyPath: "opacity")
            pulse.fromValue = 1
            pulse.toValue = 0.15
            pulse.autoreverses = true
            pulse.duration = 0.55
            pulse.repeatCount = .infinity
            streamCaret.layer.add(pulse, forKey: "streamBlink")
        }
    }


    private func hideCursor() {
        guard let streamCaret, !streamCaret.isHidden else { return }
        streamCaret.isHidden = true
        streamCaret.layer.removeAnimation(forKey: "streamBlink")
    }

    var heightLimit: CGFloat?
    func fittedHeight(_ width: CGFloat) -> CGFloat {
        // SwiftUI 的 sizeThatFits 和 UIKit 的 intrinsicContentSize 会在同一轮询问同一宽度。
        if measurement?.width != width {
            let size = sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
            measurement = (width, ceil(size.height))
        }
        return min(measurement?.height ?? 0, heightLimit ?? .greatestFiniteMagnitude)
    }

    private var measuredWidth: CGFloat = 0
    override var intrinsicContentSize: CGSize {
        guard bounds.width > 0 else { return super.intrinsicContentSize }
        return CGSize(width: UIView.noIntrinsicMetric,
                      height: fittedHeight(bounds.width))
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        updateCursor()
        if abs(bounds.width - measuredWidth) > 0.5 {
            measuredWidth = bounds.width
            invalidateIntrinsicContentSize()
        }
    }
}
