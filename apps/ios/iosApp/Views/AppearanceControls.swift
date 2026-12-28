import SwiftUI
import UIKit

/// 只接管雾气档位的横拖和点按。竖向手势交给滚动页。
private struct HorizontalPan: UIViewRepresentable {
    let tap: (CGFloat) -> Void
    let move: (CGFloat) -> Void
    let finish: (Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isAccessibilityElement = false
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.track(_:)))
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        view.addGestureRecognizer(pan)
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tap(_:)))
        tap.require(toFail: pan)
        view.addGestureRecognizer(tap)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) { context.coordinator.owner = self }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var owner: HorizontalPan
        init(_ owner: HorizontalPan) { self.owner = owner }

        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            guard let pan = gesture as? UIPanGestureRecognizer else { return false }
            let delta = pan.translation(in: pan.view)
            return abs(delta.x) > abs(delta.y)
        }

        func gestureRecognizer(_ gesture: UIGestureRecognizer,
                               shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            guard let scroll = other.view as? UIScrollView else { return false }
            return scroll.panGestureRecognizer === other
        }

        @objc func tap(_ gesture: UITapGestureRecognizer) {
            owner.tap(gesture.location(in: gesture.view).x)
        }

        @objc func track(_ pan: UIPanGestureRecognizer) {
            switch pan.state {
            case .began, .changed: owner.move(pan.translation(in: pan.view).x)
            case .ended:
                owner.move(pan.translation(in: pan.view).x)
                owner.finish(true)
            case .cancelled, .failed: owner.finish(false)
            default: break
            }
        }
    }
}

/// 42pt 三档选择器。只有松手吸附后才切换纹理或启动 Metal。
struct FogLevelControl: View {
    @ObservedObject var skin: SkinStore
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var drag: StopDrag?
    private let labels = ["静态雾景", "轻柔流动", "实时流雾"]

    var body: some View {
        let d = skin.def
        let position = drag?.position ?? CGFloat(skin.fogLevel)
        GeometryReader { geo in
            let cell = geo.size.width / 3
            let inset = min(3.5, cell / 4)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill((d.key == "glass" ? Color.white : d.surface).opacity(d.dark ? 0.52 : 0.42))
                    .overlay(Capsule().strokeBorder(d.ink.opacity(d.dark ? 0.15 : 0.11), lineWidth: 0.85))
                Capsule()
                    .fill(d.accent.opacity((d.dark ? 0.25 : 0.13) + (drag == nil ? 0 : 0.05)))
                    .overlay(Capsule().strokeBorder(d.accent.opacity(d.dark ? 0.40 : 0.25), lineWidth: 0.85))
                    .frame(width: max(0, cell - 2 * inset), height: 42 - 2 * inset)
                    .scaleEffect(x: drag == nil || reduced ? 1 : 0.975, y: drag == nil || reduced ? 1 : 0.94)
                    .animation(reduced ? nil : .xlrOut(drag == nil ? 0.42 : 0.10), value: drag == nil)
                    .offset(x: inset + cell * position)
                HStack(spacing: 0) {
                    ForEach(labels.indices, id: \.self) { index in
                        let on = skin.fogLevel == index
                        Text(labels[index]).font(.system(size: 12, weight: on ? .semibold : .regular))
                            .foregroundColor(on ? (d.dark ? d.ink : d.accent) : d.dim2)
                            .lineLimit(1).minimumScaleFactor(0.85)
                            .frame(width: cell, height: 42)
                    }
                }
                HorizontalPan(tap: { x in
                    guard cell > 0 else { return }
                    let target = min(2, max(0, Int(x / cell)))
                    if target != skin.fogLevel { xlrHaptic() }
                    settle(target)
                }, move: { translation in
                    var next = drag ?? StopDrag(at: skin.fogLevel)
                    let previous = next.nearest
                    next.move(translation: translation, stride: cell, last: 2)
                    if next.nearest != previous { xlrHaptic() }
                    drag = next
                }, finish: { accepted in
                    settle(accepted ? (drag?.nearest ?? skin.fogLevel) : skin.fogLevel)
                }).frame(width: geo.size.width, height: 42)
            }
            .contentShape(Capsule())
        }
        .frame(height: 42)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("背景雾气")
        .accessibilityIdentifier("appearance.fog")
        .accessibilityValue(Text(labels[skin.fogLevel]))
        .accessibilityAdjustableAction { direction in
            let target = direction == .increment ? skin.fogLevel + 1 : skin.fogLevel - 1
            guard labels.indices.contains(target) else { return }
            xlrHaptic()
            settle(target)
        }
    }

    private func settle(_ target: Int) {
        withAnimation(reduced ? nil : .xlrOut(0.36)) {
            drag = nil
            if target != skin.fogLevel { skin.updateFogLevel(target) }
        }
    }
}
