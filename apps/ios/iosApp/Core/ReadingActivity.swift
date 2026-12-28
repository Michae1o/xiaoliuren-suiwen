import ActivityKit
import UIKit

/// ActivityKit 不参与请求调度。关闭实时活动、系统拒绝展示或侧载时去掉扩展均不影响解卦。
@available(iOS 16.2, *)
@MainActor
enum ReadingActivity {
    private typealias Live = Activity<ReadingAttributes>

    private static func content(_ phase: ReadingActivityPhase) -> ActivityContent<ReadingAttributes.ContentState> {
        // 进程被挂起后不会继续本地更新。过期后 UI 应引导用户回应用核对。
        ActivityContent(state: .init(phase: phase),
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
                // end 会立即撤下灵动岛。先展示完成态，再在锁屏短暂保留入口。
                if phase == .completed && UIApplication.shared.applicationState == .background {
                    await activity.update(content(phase))
                    try? await Task.sleep(nanoseconds: 2_000_000_000)
                }
                await activity.end(content(phase), dismissalPolicy: .after(Date().addingTimeInterval(30)))
            case .dismissed:
                await activity.end(nil, dismissalPolicy: .immediate)
            default:
                await activity.update(content(phase))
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
