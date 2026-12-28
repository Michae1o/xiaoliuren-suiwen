import SwiftUI
import UIKit
import shared

@main
struct iOSApp: App {
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init() {
        // 把宿主的「存储 / 网络 / 触感 / 剪贴板 / 导出」接到共享层的 Platform 上。
        // 对应安卓 MainActivity 里那一段赋值；不接的话共享层会静默降级（能显示，但存不了、连不上模型）。
        PlatformIos.shared.install()
        ReadingBackground.shared.install()
        UiMotion.shared.update(reduced: UIAccessibility.isReduceMotionEnabled, active: true)
        PlatformIos.shared.setHourCycle { Self.detectHourCycle() }
        // 若用户开过回观系统提醒，启动第一时间挂上通知点击代理（冷启动点通知也能收到 didReceive）；
        // 从没开过时完全不碰 UNUserNotificationCenter，保留侧载包冷启动保护。
        if UserDefaults.standard.bool(forKey: RecallSystemControls.key) ||
           UserDefaults.standard.bool(forKey: RecallSystemControls.armedKey) {
            RecallNotificationDelegate.shared.installIfNeeded()
        }
    }

    private static func detectHourCycle() -> String {
        let pat = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current) ?? ""
        var inQuote = false
        for ch in pat {
            if ch == "'" {
                inQuote.toggle()
                continue
            }
            if inQuote { continue }
            switch ch {
            case "k": return "h24"
            case "H": return "h23"
            case "h": return "h12"
            case "K": return "h11"
            default: break
            }
        }
        return "h23"
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .onAppear { UiMotion.shared.update(reduced: reduceMotion, active: phase == .active) }
                .onChange(of: phase) { value in
                    UiMotion.shared.update(reduced: reduceMotion, active: value == .active)
                }
                .onChange(of: reduceMotion) { value in
                    UiMotion.shared.update(reduced: value, active: phase == .active)
                }
            /* ⛔ 这里不要再 .ignoresSafeArea()：它默认忽略**所有**安全区，包括键盘，
               结果是键盘弹出来时容器一点不变矮、输入卡原地不动（安卓是 adjustResize，
               窗口真变矮所以会顶起来）。让 ContentView 自己按需忽略 container 区。 */
        }
    }
}
