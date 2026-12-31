import SwiftUI
import UIKit

/// 系统分段控件自己处理玻璃胶囊的按下和拖动。旁听横拖，仅在松手时提交最终格。
struct AskModePicker: UIViewRepresentable {
    @ObservedObject var model: AskCardModel

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeUIView(context: Context) -> UISegmentedControl {
        let control = UISegmentedControl(items: model.modeTitles)
        control.apportionsSegmentWidthsByContent = false
        control.semanticContentAttribute = .forceLeftToRight
        control.accessibilityIdentifier = "ask.mode"
        control.selectedSegmentIndex = model.mode
        control.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .valueChanged)

        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.drag(_:)))
        pan.cancelsTouchesInView = false
        pan.delaysTouchesBegan = false
        pan.delaysTouchesEnded = false
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        control.addGestureRecognizer(pan)
        return control
    }

    func updateUIView(_ control: UISegmentedControl, context: Context) {
        context.coordinator.model = model
        // 时钟更新、键盘移动或 SwiftUI 重排时，不把正在跟手的胶囊重设回原位。
        guard !context.coordinator.dragging, !control.isTracking else { return }
        if control.selectedSegmentIndex != model.mode { control.selectedSegmentIndex = model.mode }
        if #unavailable(iOS 26.0) {
            control.selectedSegmentTintColor = UIColor(model.pill)
            control.setTitleTextAttributes([.foregroundColor: UIColor(model.ink)], for: .selected)
            control.setTitleTextAttributes([.foregroundColor: UIColor(model.dim)], for: .normal)
        }
    }

    @MainActor final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var model: AskCardModel
        private(set) var dragging = false
        init(model: AskCardModel) { self.model = model }

        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            guard let pan = gesture as? UIPanGestureRecognizer else { return false }
            let delta = pan.translation(in: pan.view)
            return abs(delta.x) > abs(delta.y)
        }

        func gestureRecognizer(_ gesture: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        @objc func changed(_ control: UISegmentedControl) {
            if !dragging { commit(control.selectedSegmentIndex) }
        }

        @objc func drag(_ pan: UIPanGestureRecognizer) {
            guard let control = pan.view as? UISegmentedControl else { return }
            let index = SegmentLayout.index(at: pan.location(in: control).x, width: control.bounds.width,
                                            count: control.numberOfSegments) ?? model.mode
            switch pan.state {
            case .began, .changed:
                dragging = true
                // iOS 26 的原生滑块在两格之间连续移动，不中途强制吸附。
                if #available(iOS 26.0, *), control.isTracking { return }
                if control.selectedSegmentIndex != index { control.selectedSegmentIndex = index }
            case .ended, .cancelled, .failed:
                let final = pan.state == .ended ? index : model.mode
                // 等 UISegmentedControl 自己的 touch-up 完成，避免它覆盖松手位置。
                DispatchQueue.main.async { [weak self, weak control] in
                    guard let self, let control else { return }
                    self.dragging = false
                    control.selectedSegmentIndex = final
                    self.commit(final)
                }
            default: break
            }
        }

        private func commit(_ index: Int) {
            guard model.modeTitles.indices.contains(index), model.mode != index else { return }
            xlrHaptic()
            model.selectMode(index)
        }
    }
}
