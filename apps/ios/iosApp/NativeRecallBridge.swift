import Foundation
import SwiftUI
import UIKit
import UserNotifications

struct RecallReport: Identifiable {
    let id = UUID()
    let lenses: [RecallLensPayload]
    let selected: String
}

struct RecallReminderNotice: Identifiable {
    let id, title, message: String
    let offerNanos: UInt64 = 8_000_000_000
    let hintNanos: UInt64 = 5_200_000_000
    let period: RecallStats.Period
}

enum NativeRecallBridge {
    static let command = Notification.Name("xlrRecallCommand")

    static func send(_ action: String, key: String? = nil, active: Bool? = nil) {
        var data: [String: Any] = ["action": action]
        if let key = key { data["key"] = key }
        if let active = active { data["active"] = NSNumber(value: active) }
        NotificationCenter.default.post(name: command, object: nil, userInfo: data)
    }
}

/// A rolling queue merges Sundays and month ends, with month taking precedence on the same day.
actor RecallSystemSchedule {
    static let shared = RecallSystemSchedule()
    private let center = UNUserNotificationCenter.current()
    private let prefix = "xlr.recall.system."
    private var generation = 0

    func setEnabled(_ enabled: Bool) async {
        generation += 1
        let revision = generation
        let pending = await center.pendingNotificationRequests()
        guard revision == generation else { return }
        let ours = pending.filter { $0.identifier.hasPrefix(prefix) }
        guard enabled else {
            center.removePendingNotificationRequests(withIdentifiers: ours.map(\.identifier))
            return
        }
        let auth = await center.notificationSettings().authorizationStatus
        guard revision == generation, auth == .authorized || auth == .provisional || auth == .ephemeral else { return }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        let now = Date()
        let otherSlots = pending.count - ours.count
        let capacity = max(0, min(56, 64 - otherSlots))
        var day = cal.startOfDay(for: now)
        var desired: [UNNotificationRequest] = []
        while desired.count < capacity {
            guard let fire = cal.date(bySettingHour: 21, minute: 0, second: 0, of: day),
                  let nextDay = cal.date(byAdding: .day, value: 1, to: day) else { break }
            let monthly = cal.component(.day, from: nextDay) == 1
            if fire > now && (monthly || cal.component(.weekday, from: day) == 1) {
                let parts = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                let id = "\(prefix)\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"
                let content = UNMutableNotificationContent()
                content.title = monthly ? "本月回观" : "本周回观"
                content.body = "打开遂问，回顾这段时间的卦例。"
                content.sound = .default
                content.userInfo = ["monthly": monthly]
                let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
                desired.append(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
            }
            day = nextDay
        }
        let existing = Set(ours.map(\.identifier))
        let wanted = Set(desired.map(\.identifier))
        center.removePendingNotificationRequests(withIdentifiers: Array(existing.subtracting(wanted)))
        // Refresh only missing dates, so resuming at 21:00 doesn't reset a queued notification.
        for request in desired where !existing.contains(request.identifier) {
            guard revision == generation else { return }
            do { try await center.add(request) }
            catch { NSLog("Recall notification scheduling failed: %@", error.localizedDescription) }
            if revision != generation && !UserDefaults.standard.bool(forKey: "xlr.recallSystemNotifications") {
                center.removePendingNotificationRequests(withIdentifiers: [request.identifier])
                return
            }
        }
    }
}

/// 捕获用户点击「本周回观 / 本月回观」系统通知的代理：
/// 仅在用户开启过系统提醒时挂载，不破坏侧载冷启动保护；点击通知后在首页空闲时展示对应的回观提醒。
final class RecallNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = RecallNotificationDelegate()
    private var installed = false

    func installIfNeeded() {
        guard !installed else { return }
        installed = true
        UNUserNotificationCenter.current().delegate = self
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        if notification.request.identifier.hasPrefix("xlr.recall.system.") {
            completionHandler([.banner, .sound])
        } else {
            completionHandler([])
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let req = response.notification.request
        if req.identifier.hasPrefix("xlr.recall.system.") {
            let monthly = (req.content.userInfo["monthly"] as? Bool)
                ?? req.content.title.contains("本月")
            let delivered = response.notification.date
            DispatchQueue.main.async {
                // 冷启动时 SwiftUI 可能还没安装通知订阅；先记住用户实际点击的周期。
                RecallState.shared.enqueue(monthly: monthly, delivered: delivered)
            }
        }
        completionHandler()
    }
}

struct RecallSystemControls: ViewModifier {
    static let key = "xlr.recallSystemNotifications"
    /// 「这个功能曾经真的开过」——只有它为真时，启动期才允许去碰 UNUserNotificationCenter。
    /// 侧载（自签）包里那个接口有一条会直接抛异常的老路（bundleProxyForCurrentProcess is nil），
    /// 而默认值是关的，没必要每次冷启动都去踩它。
    static let armedKey = "xlr.recall.system.armed"
    @Binding var enabled: Bool
    @State private var requesting = false
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .task { await sync() }
            .onChange(of: scenePhase) { phase in
                if phase == .active { Task { await sync() } }
            }
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("xlrRecallSystemQuery"))
                .receive(on: RunLoop.main)) { _ in
                Task { await sync() }
            }
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("xlrRecallSystemToggle"))
                .receive(on: RunLoop.main)) { note in
                guard let value = note.userInfo?["enabled"] as? NSNumber else { return }
                Task { await change(value.boolValue) }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                if enabled { Task { await sync() } }
            }
    }

    @MainActor
    private func sync() async {
        let armed = UserDefaults.standard.bool(forKey: Self.armedKey)
        guard enabled || armed else {
            // 从没开过 ⇒ 冷启动一次都不碰通知中心
            NativeRecallBridge.send("systemNotificationsState", active: false)
            return
        }
        RecallNotificationDelegate.shared.installIfNeeded()
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        let active = enabled && (status == .authorized || status == .provisional || status == .ephemeral)
        NativeRecallBridge.send("systemNotificationsState", active: active)
        await RecallSystemSchedule.shared.setEnabled(active)
        if active {
            UserDefaults.standard.set(true, forKey: Self.armedKey)
        } else if !enabled {
            // 收尾清完再落旗，下次冷启动就能彻底不碰
            UserDefaults.standard.set(false, forKey: Self.armedKey)
        }
    }

    @MainActor
    private func change(_ value: Bool) async {
        guard !requesting else { return }
        if !value {
            enabled = false
            UserDefaults.standard.set(false, forKey: Self.key)
            await sync()
            return
        }
        requesting = true
        defer { requesting = false }
        enabled = true
        UserDefaults.standard.set(true, forKey: Self.key)
        RecallNotificationDelegate.shared.installIfNeeded()
        let center = UNUserNotificationCenter.current()
        let status = await center.notificationSettings().authorizationStatus
        if status == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
        } else if status == .denied, let url = URL(string: UIApplication.openSettingsURLString) {
            await UIApplication.shared.open(url)
        }
        await sync()
    }
}

/// 用户从卦例抽屉主动打开时可切换两期，提醒打开时只呈现对应的那一期。
@MainActor
final class RecallState: ObservableObject {
    static let shared = RecallState()
    @Published var report: RecallReport?
    @Published var reminder: RecallReminderNotice?
    @Published var notifications = false
    @Published private(set) var queued: [RecallStats.Period] = []

    func enqueue(monthly: Bool, delivered: Date) {
        let anchor = RecallStats.calendar.startOfDay(for: delivered)
        guard !queued.contains(where: { $0.monthly == monthly && $0.anchor == anchor }) else { return }
        if let current = reminder?.period, current.monthly == monthly && current.anchor == anchor { return }
        queued.append(.init(anchor: anchor, monthly: monthly))
    }
    private var offeredOn = ""

    func openFromDrawer() {
        let rows = RecStore.load(), now = Date()
        let lenses = [false, true].map { monthly in
            RecallStats.lens(rows: rows, period: .init(anchor: now, monthly: monthly))
        }
        report = RecallReport(lenses: lenses, selected: "week")
    }

    func offerIfNeeded(now: Date = Date()) {
        guard reminder == nil, report == nil else { return }
        while let requested = queued.first {
            if present(requested) { return }
            queued.removeFirst()
        }
        guard offeredOn != RecallStats.stamp(now) else { return }
        for monthly in [true, false] {
            guard let period = RecallStats.Period.reminder(now: now, monthly: monthly) else { continue }
            guard (KVStore.get(period.seenKey) ?? "") < RecallStats.stamp(period.anchor) else { continue }
            if present(period) { return }
        }
    }

    private func present(_ period: RecallStats.Period) -> Bool {
        let lens = makeLens(period)
        guard lens.total > 0 else { return false }
        reminder = RecallReminderNotice(id: period.key + ":" + RecallStats.stamp(period.anchor),
                                        title: lens.label + "回观",
                                        message: "\(period.rangeLabel()) · \(lens.total) 则卦例", period: period)
        return true
    }

    private func makeLens(_ period: RecallStats.Period) -> RecallLensPayload {
        let cal = RecallStats.calendar
        let noon = cal.date(bySettingHour: 12, minute: 0, second: 0, of: period.anchor) ?? period.anchor
        return RecallStats.lens(rows: RecStore.load(), period: .init(anchor: noon, monthly: period.monthly),
                                prior: period.anchor < cal.startOfDay(for: Date()))
    }

    func acknowledge(_ item: RecallReminderNotice) {
        guard item.id == reminder?.id else { return }
        offeredOn = RecallStats.stamp(Date())
        queued.removeAll { $0.anchor == item.period.anchor && $0.monthly == item.period.monthly }
        let stamp = RecallStats.stamp(item.period.anchor)
        if stamp > (KVStore.get(item.period.seenKey) ?? "") { KVStore.put(item.period.seenKey, stamp) }
    }

    func finish(_ item: RecallReminderNotice, open: Bool) {
        guard item.id == reminder?.id else { return }
        acknowledge(item)
        reminder = nil
        if open {
            let lens = makeLens(item.period)
            if lens.total > 0 { report = RecallReport(lenses: [lens], selected: lens.key) }
        }
    }
}

struct RecallHost: ViewModifier {
    @ObservedObject var state: RecallState
    let d: SkinDef
    let eligible: Bool
    @Environment(\.scenePhase) private var phase
    @AppStorage(RecallSystemControls.key) private var enabled = false
    @State private var exiting = false

    private var canOffer: Bool { eligible && phase == .active && state.report == nil }

    func body(content: Content) -> some View {
        content
            // 右拖时露出的底页沿用自己的配色，避免回观退场后系统玻璃再变色一次。
            .environment(\.colorScheme, d.dark ? .dark : .light)
            .allowsHitTesting(state.report == nil)
            .accessibilityHidden(state.report != nil)
            .overlay(alignment: .top) {
                if canOffer, let item = state.reminder {
                    NativeRecallReminder(item: item, ink: d.ink, dim: d.dim, accent: d.accent,
                        surface: d.surface, dark: d.dark,
                        acknowledge: { state.acknowledge(item) },
                        open: { state.finish(item, open: true) },
                        dismiss: { state.finish(item, open: false) })
                        .id(item.id)
                        .padding(.horizontal, 16).padding(.top, 96)
                        .frame(maxHeight: .infinity, alignment: .top).ignoresSafeArea()
                }
            }
            .overlay {
                if let report = state.report {
                    NativeRecallPresentation(report: report, exiting: exiting, onClose: { exiting = true },
                                             onExitFinished: { state.report = nil; exiting = false })
                        .id(report.id)
                }
            }
            .preferredColorScheme(state.report != nil || d.dark ? .dark : .light)
            .modifier(RecallSystemControls(enabled: $enabled))
            .onReceive(NotificationCenter.default.publisher(for: NativeRecallBridge.command)
                .receive(on: RunLoop.main)) { note in
                let value = (note.userInfo?["active"] as? NSNumber)?.boolValue ?? false
                switch note.userInfo?["action"] as? String {
                case "systemNotificationsState": state.notifications = value
                default: break
                }
            }
            .onChange(of: state.queued.count) { count in
                if count > 0 && canOffer && state.reminder == nil { state.offerIfNeeded() }
            }
            .onChange(of: state.reminder?.id) { id in
                if id == nil && canOffer && !state.queued.isEmpty { state.offerIfNeeded() }
            }
            .task(id: canOffer) { @MainActor in
                guard canOffer else { state.reminder = nil; return }
                do {
                    try await Task.sleep(nanoseconds: 420_000_000)
                    while !Task.isCancelled {
                        state.offerIfNeeded()
                        try await Task.sleep(nanoseconds: 30_000_000_000)
                    }
                } catch { return }
            }
    }
}
