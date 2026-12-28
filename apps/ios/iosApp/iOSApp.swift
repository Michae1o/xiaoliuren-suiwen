import SwiftUI

@main
struct iOSApp: App {

    init() {
        // 若用户开过回观系统提醒，启动第一时间挂上通知点击代理；
        // 从没开过时完全不碰 UNUserNotificationCenter，保留侧载包冷启动保护。
        if UserDefaults.standard.bool(forKey: RecallSystemControls.key) ||
           UserDefaults.standard.bool(forKey: RecallSystemControls.armedKey) {
            RecallNotificationDelegate.shared.installIfNeeded()
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
