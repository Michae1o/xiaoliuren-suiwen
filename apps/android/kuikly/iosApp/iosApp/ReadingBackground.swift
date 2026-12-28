import UIKit
import shared

/// 每条解卦在发请求前取得一次有限的后台执行时间。所有调用与 Kotlin 任务表都在主线程。
@MainActor
final class ReadingBackground: NSObject {
    static let shared = ReadingBackground()
    private final class Lease {
        var token: UIBackgroundTaskIdentifier = .invalid
    }
    private var leases: [String: Lease] = [:]

    func install() {
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(stateChanged(_:)),
                           name: Notification.Name("xlrReadingState"), object: nil)
        center.addObserver(self, selector: #selector(background(_:)),
                           name: UIApplication.didEnterBackgroundNotification, object: nil)
        center.addObserver(self, selector: #selector(foreground(_:)),
                           name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    @objc private func background(_ note: Notification) {
        PlatformIos.shared.readingBackground()
        // 系统拒绝时间申请时不会再回调到期处理。
        for (id, lease) in leases where lease.token == .invalid {
            PlatformIos.shared.expireReading(recordId: id)
            release(id, lease)
        }
    }

    @objc private func foreground(_ note: Notification) {
        PlatformIos.shared.readingForeground()
        if #available(iOS 16.2, *) {
            ReadingActivity.reconcile(active: Set(leases.keys))
        }
    }

    @objc private func stateChanged(_ note: Notification) {
        guard let id = note.userInfo?["id"] as? String,
              let raw = note.userInfo?["phase"] as? String,
              let phase = ReadingPhase(rawValue: raw) else { return }
        switch phase {
        case .started:
            if let old = leases[id] { release(id, old) }
            let lease = Lease()
            leases[id] = lease
            lease.token = UIApplication.shared.beginBackgroundTask(withName: "Suiwen.Reading") { [weak self, weak lease] in
                guard let self, let lease, self.leases[id] === lease else { return }
                // 到期时同步保存草稿或异步任务号。Kotlin 会发回终态，兜底释放也只执行一次。
                PlatformIos.shared.expireReading(recordId: id)
                self.release(id, lease)
            }
            if #available(iOS 16.2, *) { ReadingActivity.start(id: id) }
        default:
            let lease = leases[id]
            // 先把完成状态交给系统。即使 ActivityKit 未及时回调，到期处理仍能归还时间。
            let finish: () -> Void = { [weak self] in
                if !phase.running, let lease { self?.release(id, lease) }
            }
            if #available(iOS 16.2, *) {
                ReadingActivity.change(id: id, phase: phase, done: finish)
            } else {
                finish()
            }
        }
    }

    private func release(_ id: String, _ lease: Lease) {
        guard leases[id] === lease else { return }
        leases.removeValue(forKey: id)
        if lease.token != .invalid { UIApplication.shared.endBackgroundTask(lease.token) }
    }
}
