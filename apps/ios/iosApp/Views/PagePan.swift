import SwiftUI
import UIKit

/// 只在三页轨道内识别横拖。分段控件、输入、玻璃按钮与系统选区始终优先。
struct PagePan: UIViewRepresentable {
    let enabled: Bool
    let topBoundary: CGFloat
    let begin: (CGFloat) -> Void
    let move: (CGFloat) -> Void
    let end: (CGFloat, Bool) -> Void

    func makeUIView(context: Context) -> Region { Region(self) }
    func updateUIView(_ view: Region, context: Context) { view.pan = self }
    static func dismantleUIView(_ view: Region, coordinator: ()) { view.detach() }

    final class Region: UIView, UIGestureRecognizerDelegate {
        var pan: PagePan
        private lazy var gesture: UIPanGestureRecognizer = {
            let g = UIPanGestureRecognizer(target: self, action: #selector(track(_:)))
            g.maximumNumberOfTouches = 1
            g.cancelsTouchesInView = false
            g.delaysTouchesBegan = false
            g.delegate = self
            return g
        }()

        init(_ pan: PagePan) {
            self.pan = pan
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
        }
        required init?(coder: NSCoder) { return nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            detach()
            window?.addGestureRecognizer(gesture)
        }

        func detach() { gesture.view?.removeGestureRecognizer(gesture) }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            let point = touch.location(in: self)
            guard pan.enabled, bounds.contains(point), point.y > pan.topBoundary else { return false }
            var candidate = touch.view
            while let view = candidate {
                if view is UIControl || (view as? UITextView)?.isEditable == true { return false }
                candidate = view.superview
            }
            return true
        }

        override func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard pan.enabled else { return false }
            if SelectionTextView.hasSelection {
                SelectionTextView.dismissUnlessHandle(at: recognizer.location(in: window))
                return false
            }
            let speed = gesture.velocity(in: self)
            return abs(speed.x) > abs(speed.y) * 1.15
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        @objc private func track(_ g: UIPanGestureRecognizer) {
            let dx = g.translation(in: self).x
            switch g.state {
            case .began: pan.begin(dx)
            case .changed: pan.move(dx)
            case .ended: pan.end(g.velocity(in: self).x, !pan.enabled)
            case .cancelled, .failed: pan.end(0, true)
            default: break
            }
        }
    }
}

/// 读取动画途中真实的位置，用于在松手归位之前再次接手。逐帧写入不触发页面重建。
final class PagePosition {
    var x: CGFloat?
}
struct PageOrigin: PreferenceKey {
    static var defaultValue: CGFloat? { nil }
    static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) {
        if let x = nextValue() { value = x }
    }
}
