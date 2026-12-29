import ActivityKit
import UIKit

/// ActivityKit 不参与请求调度。关闭实时活动、系统拒绝展示或侧载时去掉扩展均不影响解卦。
@available(iOS 16.2, *)
@MainActor
enum ReadingActivity {
    private typealias Live = Activity<ReadingAttributes>

    private static func content(_ phase: ReadingActivityPhase, turn: Int = 0) -> ActivityContent<ReadingAttributes.ContentState> {
        // 进程被挂起后不会继续本地更新。过期后 UI 应引导用户回应用核对。
        ActivityContent(state: .init(phase: phase, turn: turn),
                        staleDate: phase.running ? Date().addingTimeInterval(60) : nil)
    }

    static func start(id: String) {
        if let previous = live(id) {
            Task { await previous.update(content(.started)) }
            return
        }
        guard UIApplication.shared.applicationState == .active,
              ActivityAuthorizationInfo().areActivitiesEnabled,
              let plugins = Bundle.main.builtInPlugInsURL,
              FileManager.default.fileExists(atPath: plugins.appendingPathComponent("ReadingWidget.appex").path),
              let link = ReadingLink.url(id: id) else { return }
        let attributes = ReadingAttributes(link: link, started: Date())
        _ = try? Live.request(attributes: attributes, content: content(.started), pushType: nil)
    }

    private static func live(_ id: String) -> Live? {
        Live.activities.first {
            $0.attributes.link.lastPathComponent == id &&
                ($0.activityState == .active || $0.activityState == .stale)
        }
    }

    static func change(id: String, phase: ReadingActivityPhase, done: @escaping () -> Void) {
        guard let activity = live(id) else { done(); return }
        Task {
            defer { done() }
            switch phase {
            case .completed, .interrupted, .waiting:
                let finalContent = content(phase, turn: activity.content.state.turn ?? 0)
                // end 会立即撤下灵动岛。给用户留出点按时间，也为系统收尾留出一秒。
                let app = UIApplication.shared
                let hold = min(phase == .completed ? 5.0 : 2.0, app.backgroundTimeRemaining - 1)
                if app.applicationState == .background && phase != .waiting && hold > 0 {
                    await activity.update(finalContent)
                    try? await Task.sleep(nanoseconds: UInt64(hold * 1_000_000_000))
                    // 用户可能已回到卦例重试，复用了这条实时活动。
                    guard activity.content.state.phase == phase else { return }
                }
                await activity.end(finalContent, dismissalPolicy: .after(Date().addingTimeInterval(30)))
            case .dismissed:
                await activity.end(nil, dismissalPolicy: .immediate)
            default:
                let turn = (activity.content.state.turn ?? 0) + 1
                await activity.update(content(phase, turn: turn))
            }
        }
    }

    static func reconcile(active: Set<String>) {
        // 冷启动时收起进程结束前残留的流式任务，已恢复查询的异步任务继续使用原活动。
        for item in Live.activities where !active.contains(item.attributes.link.lastPathComponent) {
            if item.activityState == .active || item.activityState == .stale {
                Task { await item.end(nil, dismissalPolicy: .immediate) }
            }
        }
    }
}
