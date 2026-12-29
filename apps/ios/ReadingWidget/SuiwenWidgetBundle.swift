import SwiftUI
import WidgetKit
#if canImport(AppIntents)
import AppIntents
#endif

// MARK: - 主屏时间线提供者（仅按时辰/零点更新天时；绝不预排落宫）

@available(iOS 17.0, *)
struct SuiwenHomeProvider: AppIntentTimelineProvider {
    typealias Entry = SuiwenWidgetEntry
    typealias Intent = SuiwenWidgetConfigIntent

    func placeholder(in context: Context) -> SuiwenWidgetEntry {
        makeEntry(for: Date(), skinKey: "hei", quietOnly: false, hideQuestion: false)
    }

    func snapshot(for configuration: SuiwenWidgetConfigIntent, in context: Context) async -> SuiwenWidgetEntry {
        makeEntry(
            for: Date(),
            skinKey: configuration.skinChoice.resolveSkinKey(),
            quietOnly: configuration.quietOnly,
            hideQuestion: configuration.hideQuestion
        )
    }

    func timeline(for configuration: SuiwenWidgetConfigIntent, in context: Context) async -> Timeline<SuiwenWidgetEntry> {
        let now = Date()
        let skinKey = configuration.skinChoice.resolveSkinKey()
        let quietOnly = configuration.quietOnly
        let hideQuestion = configuration.hideQuestion

        var dates: [Date] = [now]
        dates.append(contentsOf: WidgetDivination.shichenBoundaryDates(from: now, count: 12))

        let entries = dates.map { dt in
            makeEntry(for: dt, skinKey: skinKey, quietOnly: quietOnly, hideQuestion: hideQuestion)
        }
        let refreshAfter = dates.last ?? now.addingTimeInterval(3600 * 6)
        return Timeline(entries: entries, policy: .after(refreshAfter))
    }

    private func makeEntry(for date: Date, skinKey: String, quietOnly: Bool, hideQuestion: Bool) -> SuiwenWidgetEntry {
        SuiwenWidgetEntry(
            date: date,
            clock: WidgetDivination.shichenClock(for: date),
            latestCase: WidgetSharedStore.loadLatestCase(),
            skinKey: skinKey,
            quietOnly: quietOnly,
            hideQuestion: hideQuestion
        )
    }
}

// MARK: - 锁屏 & StandBy 时间线提供者（支持长按自定义表盘风格与点击行为）

@available(iOS 17.0, *)
struct SuiwenLockProvider: AppIntentTimelineProvider {
    typealias Entry = SuiwenWidgetEntry
    typealias Intent = SuiwenLockConfigIntent

    func placeholder(in context: Context) -> SuiwenWidgetEntry {
        makeEntry(for: Date(), dialStyle: .astrolabe, quietOnly: false, tapToAsk: true)
    }

    func snapshot(for configuration: SuiwenLockConfigIntent, in context: Context) async -> SuiwenWidgetEntry {
        makeEntry(
            for: Date(),
            dialStyle: configuration.dialStyle,
            quietOnly: configuration.quietOnly,
            tapToAsk: configuration.tapToAsk
        )
    }

    func timeline(for configuration: SuiwenLockConfigIntent, in context: Context) async -> Timeline<SuiwenWidgetEntry> {
        let now = Date()
        var dates: [Date] = [now]
        dates.append(contentsOf: WidgetDivination.shichenBoundaryDates(from: now, count: 12))
        let entries = dates.map { dt in
            makeEntry(
                for: dt,
                dialStyle: configuration.dialStyle,
                quietOnly: configuration.quietOnly,
                tapToAsk: configuration.tapToAsk
            )
        }
        let refreshAfter = dates.last ?? now.addingTimeInterval(3600 * 6)
        return Timeline(entries: entries, policy: .after(refreshAfter))
    }

    private func makeEntry(
        for date: Date,
        dialStyle: LockDialStyle,
        quietOnly: Bool,
        tapToAsk: Bool
    ) -> SuiwenWidgetEntry {
        SuiwenWidgetEntry(
            date: date,
            clock: WidgetDivination.shichenClock(for: date),
            latestCase: WidgetSharedStore.loadLatestCase(),
            skinKey: WidgetSharedStore.loadSkin(),
            quietOnly: quietOnly,
            hideQuestion: true,
            lockDialStyle: dialStyle.rawValue,
            lockTapToAsk: tapToAsk
        )
    }
}

// MARK: - 小组件注册

@available(iOS 17.0, *)
struct SuiwenHomeWidget: Widget {
    static let kind = "cn.luoshen.xiaoliuren.widget.home"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: Self.kind,
            intent: SuiwenWidgetConfigIntent.self,
            provider: SuiwenHomeProvider()
        ) { entry in
            SuiwenHomeWidgetView(entry: entry)
        }
        .configurationDisplayName("遂问")
        .description("未占时静候天时，占后静呈最近一卦。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

@available(iOS 17.0, *)
struct SuiwenLockWidget: Widget {
    static let kind = "cn.luoshen.xiaoliuren.widget.lock"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: Self.kind,
            intent: SuiwenLockConfigIntent.self,
            provider: SuiwenLockProvider()
        ) { entry in
            SuiwenLockWidgetView(entry: entry)
        }
        .configurationDisplayName("遂问 · 锁屏")
        .description("微型浑天星盘与北斗星签，长按可切换表盘风格。")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

@main
struct SuiwenWidgetBundle: WidgetBundle {
    var body: some Widget {
        ReadingWidget()
        if #available(iOS 17.0, *) {
            SuiwenHomeWidget()
            SuiwenLockWidget()
        }
    }
}
