import Foundation
#if canImport(WidgetKit) && os(iOS)
import WidgetKit
#endif

/// 已占卦象的落宫气象档位（仅在用户实际起卦后使用；未占时不排宫、不判吉凶）。
enum WidgetJxGrade: String, Codable, Equatable {
    case good
    case neutral
    case bad

    static func of(palace: String) -> WidgetJxGrade {
        switch palace {
        case "大安", "速喜", "小吉":
            return .good
        case "留连":
            return .neutral
        default:
            return .bad
        }
    }
}

/// 同步给小组件的「已占那一卦」轻量快照（只有用户在卦台或小组件真正起过卦才会写入）。
struct WidgetCaseSnapshot: Codable, Equatable {
    let id: String
    let q: String
    let gua: String
    let g1: String
    let g2: String
    let g3: String
    let zi: Int
    let ziName: String
    let cat: String
    let quickBrief: String
    let stamp: String
    let jxGrade: WidgetJxGrade
    var statusBadge: String? = nil
}

/// 同步给小组件扩展的模型配置快照（与主 App `LlmConfig` 同源，只存 App Group 共享容器）。
struct WidgetLlmConfig: Codable, Equatable {
    let wire: String
    let base: String
    let model: String
    let key: String
    let temp: Double
    let proxy: String
}

/// 在小组件原地起卦并解卦后，待主 App 回前台时合并入 `RecStore` 卦例本的完整记录。
struct WidgetPendingCase: Codable, Equatable {
    let id: String
    let q: String
    let gua: String
    let cat: String
    let catKey: String
    let src: String
    let zi: Int
    let quick: String
    let ans: String
    let stamp: String
}

/// 当下天时信息（仅包含农历、时辰雅称与时段跨度，绝不预排六宫与吉凶）。
struct ShichenClock: Equatable {
    let date: Date
    let lunarShort: String
    let zi: Int
    let ziName: String
    let alias: String
    let hourRange: String
    let quietLine: String
}

/// 小组件与主 App 之间的 Deep Link 协议（`suiwen://`）。
enum WidgetDeepLink {
    static let scheme = "suiwen"

    enum Route: Equatable {
        case now
        case ask
        case recent(id: String)
    }

    static func url(for route: Route) -> URL {
        var comps = URLComponents()
        comps.scheme = scheme
        switch route {
        case .now:
            comps.host = "now"
        case .ask:
            comps.host = "ask"
        case let .recent(id):
            comps.host = "recent"
            if !id.isEmpty {
                comps.queryItems = [URLQueryItem(name: "id", value: id)]
            }
        }
        return comps.url ?? URL(string: "\(scheme)://now")!
    }

    static func parse(_ url: URL) -> Route? {
        guard let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
              comps.scheme?.lowercased() == scheme else {
            return nil
        }
        let host = (comps.host ?? "").lowercased()
        let query = Dictionary(uniqueKeysWithValues: (comps.queryItems ?? []).compactMap { item -> (String, String)? in
            guard let v = item.value else { return nil }
            return (item.name.lowercased(), v)
        })
        switch host {
        case "now", "":
            return .now
        case "ask":
            return .ask
        case "recent":
            return .recent(id: query["id"] ?? "")
        default:
            return nil
        }
    }
}

/// 天时与文本工具（遵循「不疑不占，占了才有」：仅推演当下时辰与农历，不替未占之时预排落宫）。
enum WidgetDivination {
    /// 与主 App 问卦页同源的十二时辰本名与古雅别名池（按日+时辰散列轮换，每次换日/换时见不同雅称）。
    private static let shichenAliasPools: [[String]] = [
        ["夜半", "子夜", "夜分", "中夜", "未旦", "宵分"],
        ["鸡鸣", "荒鸡"],
        ["平旦", "平明", "旦明", "黎明", "早旦", "日旦", "昧旦", "早晨", "早朝", "昧爽", "旦日", "旦时"],
        ["日出", "日上", "日生", "日始", "日晞", "旭日", "破晓"],
        ["食时", "早食", "宴食", "蚤食"],
        ["隅中", "日禺", "禺中"],
        ["日中", "日正", "日午", "日高", "正午", "亭午", "日当午"],
        ["日昳", "日昃", "日仄", "日侧", "日跌", "日斜"],
        ["晡时", "馎时", "日馎", "日稷", "夕食"],
        ["日入", "日没", "日沉", "日西", "日落", "日逝", "日晏", "日旰", "日晦", "傍晚"],
        ["黄昏", "日夕", "日末", "日暮", "日晚", "日闇", "日堕", "日曛", "曛黄"],
        ["人定", "定昏", "夤夜"]
    ]

    /// 与主 App 问卦页同源的静候心语（按时辰轮换，不带任何吉凶暗示）。
    private static let quietLines: [String] = [
        "六宫在侧，静候一问。",
        "疑而不决，卦以决疑。",
        "心诚则灵，心静则明。",
        "天地不语，静听起落。",
        "机发于心，动于毫芒。",
        "卦不空起，问过便放下。",
        "凝神定虑，不过求个心安。",
        "当下即是局，无事且静观。",
        "起一念，动一机，问便问了。",
        "事有前因，动念方成占。",
        "不疑不占，心定自明。",
        "夜深六宫静，有疑再相问。"
    ]

    private static let lunarMonths: [String] = [
        "正月", "二月", "三月", "四月", "五月", "六月",
        "七月", "八月", "九月", "十月", "冬月", "腊月"
    ]

    private static let lunarDays: [String] = [
        "初一", "初二", "初三", "初四", "初五", "初六", "初七", "初八", "初九", "初十",
        "十一", "十二", "十三", "十四", "十五", "十六", "十七", "十八", "十九", "二十",
        "廿一", "廿二", "廿三", "廿四", "廿五", "廿六", "廿七", "廿八", "廿九", "三十"
    ]

    private static let shichenRanges: [String] = [
        "23:00 - 01:00", "01:00 - 03:00", "03:00 - 05:00", "05:00 - 07:00",
        "07:00 - 09:00", "09:00 - 11:00", "11:00 - 13:00", "13:00 - 15:00",
        "15:00 - 17:00", "17:00 - 19:00", "19:00 - 21:00", "21:00 - 23:00"
    ]

    static func shichenAliasPool(zi: Int) -> [String] {
        shichenAliasPools[max(0, min(11, zi - 1))]
    }

    static func shichenAlias(zi: Int, date: Date = Date(), calendar: Calendar = .current) -> String {
        let pool = shichenAliasPool(zi: zi)
        guard pool.count > 1 else { return pool.first ?? "" }
        // 按公历年月日 + 时辰做轻量确定性散列：同一时辰内稳态不闪烁，每日每辰自动轮换古雅别名
        let y = UInt64(bitPattern: Int64(calendar.component(.year, from: date)))
        let m = UInt64(bitPattern: Int64(calendar.component(.month, from: date)))
        let d = UInt64(bitPattern: Int64(calendar.component(.day, from: date)))
        let z = UInt64(max(1, min(12, zi)))
        var h = (y &* 10000 &+ m &* 100 &+ d) &* 31 &+ z
        h ^= h >> 30
        h &*= 0xbf58476d1ce4e5b9
        h ^= h >> 27
        h &*= 0x94d049bb133111eb
        h ^= h >> 31
        let candidates = pool.count > 1 ? Array(pool.dropFirst()) : pool
        let idx = Int(h % UInt64(candidates.count))
        return candidates[idx]
    }

    static func shichenHourRange(zi: Int) -> String {
        shichenRanges[max(0, min(11, zi - 1))]
    }

    static func formatLunarShort(_ lunar: LunarDate?) -> String {
        guard let lunar else { return "" }
        let mIdx = max(0, min(11, lunar.m - 1))
        let dIdx = max(0, min(29, lunar.d - 1))
        let leap = lunar.leap == 1 ? "闰" : ""
        return "\(leap)\(lunarMonths[mIdx])\(lunarDays[dIdx])"
    }

    static func cleanQuickBrief(_ raw: String, maxChars: Int = 44) -> String {
        let stripped = raw
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "【结论】", with: "")
            .replacingOccurrences(of: "【先看】", with: "")
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first(where: { !$0.isEmpty && !($0.hasPrefix("【") && $0.hasSuffix("】")) }) ?? ""
        guard stripped.count > maxChars else { return stripped }
        return String(stripped.prefix(maxChars - 1)) + "…"
    }

    /// 仅用于按时辰交界（01/03/.../23 时）与零点换日（00:00:01）更新天时显示。
    static func shichenBoundaryDates(from now: Date, count: Int = 12, calendar: Calendar = .current) -> [Date] {
        guard count > 0 else { return [] }
        let startOfToday = calendar.startOfDay(for: now)
        var candidates: [Date] = []
        for dayOffset in 0...2 {
            guard let dayBase = calendar.date(byAdding: .day, value: dayOffset, to: startOfToday) else { continue }
            for hour in [0, 1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23] {
                if let dt = calendar.date(bySettingHour: hour, minute: 0, second: 1, of: dayBase), dt > now {
                    candidates.append(dt)
                }
            }
        }
        return Array(candidates.prefix(count))
    }

    /// 获取当下天时（只取农历与时辰，绝不排盘）。
    static func shichenClock(for date: Date, calendar: Calendar = .current) -> ShichenClock {
        let y = calendar.component(.year, from: date)
        let m = calendar.component(.month, from: date)
        let d = calendar.component(.day, from: date)
        let hour = calendar.component(.hour, from: date)
        let zi = JudgeEngine.ziOf(hour: hour)
        let lunar = JudgeEngine.lunarOf(y: y, m: m, d: d)
        return ShichenClock(
            date: date,
            lunarShort: formatLunarShort(lunar),
            zi: zi,
            ziName: JudgeData.zhi[zi - 1],
            alias: shichenAlias(zi: zi, date: date, calendar: calendar),
            hourRange: shichenHourRange(zi: zi),
            quietLine: quietLines[max(0, min(11, zi - 1))]
        )
    }
}

/// 主 App 与 WidgetExtension 的共享存储层（带 App Group 侧载优雅降级与刷新去重）。
enum WidgetSharedStore {
    private static let keySkin = "xlr.widget.skin"
    private static let keySkinDirtyFromWidget = "xlr.widget.skin.dirty"
    private static let keyLatestCase = "xlr.widget.latest_case"
    private static let keyLlmConfig = "xlr.widget.llm_config"
    private static let keyPendingCases = "xlr.widget.pending_cases"

    static let skinOrder: [String] = ["hei", "mg", "xuan", "qing", "dh", "dou", "glass", "bw"]

    static var appGroupId: String {
        if let raw = Bundle.main.object(forInfoDictionaryKey: "XLR_APP_GROUP") as? String,
           !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           !raw.contains("$(") {
            return raw
        }
        return "group.cn.guatai.xiaoliuren.ios"
    }

    static var hasAppGroupContainer: Bool {
        #if canImport(Darwin)
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupId) != nil
        #else
        false
        #endif
    }

    static func defaults() -> UserDefaults {
        if hasAppGroupContainer, let shared = UserDefaults(suiteName: appGroupId) {
            return shared
        }
        return .standard
    }

    static func saveSkin(_ key: String, fromWidget: Bool = false) {
        let store = defaults()
        let changed = store.string(forKey: keySkin) != key
        if changed {
            store.set(key, forKey: keySkin)
        }
        if fromWidget {
            store.set(true, forKey: keySkinDirtyFromWidget)
        } else if store.bool(forKey: keySkinDirtyFromWidget) {
            store.set(false, forKey: keySkinDirtyFromWidget)
        }
        if changed || fromWidget {
            reloadTimelines()
        }
    }

    static func loadSkin() -> String {
        defaults().string(forKey: keySkin) ?? "hei"
    }

    /// 在小组件内一键轮换下一套皮肤，并标记待主 App 回到前台时双向同步。
    @discardableResult
    static func cycleSkin() -> String {
        let current = loadSkin()
        let idx = skinOrder.firstIndex(of: current) ?? 0
        let next = skinOrder[(idx + 1) % skinOrder.count]
        saveSkin(next, fromWidget: true)
        return next
    }

    /// 主 App 启动或回前台时读取：若用户在小组件切过皮肤，返回最新皮肤键并清标记。
    static func consumeWidgetSkinChange() -> String? {
        let store = defaults()
        guard store.bool(forKey: keySkinDirtyFromWidget) else { return nil }
        store.set(false, forKey: keySkinDirtyFromWidget)
        return store.string(forKey: keySkin)
    }

    static func saveLatestCase(_ snapshot: WidgetCaseSnapshot?) {
        let store = defaults()
        if loadLatestCase() == snapshot { return }
        guard let snapshot else {
            store.removeObject(forKey: keyLatestCase)
            reloadTimelines()
            return
        }
        if let data = try? JSONEncoder().encode(snapshot) {
            store.set(data, forKey: keyLatestCase)
            reloadTimelines()
        }
    }

    static func loadLatestCase() -> WidgetCaseSnapshot? {
        guard let data = defaults().data(forKey: keyLatestCase) else { return nil }
        return try? JSONDecoder().decode(WidgetCaseSnapshot.self, from: data)
    }

    static func saveLlmConfig(_ cfg: WidgetLlmConfig?) {
        let store = defaults()
        guard let cfg else {
            store.removeObject(forKey: keyLlmConfig)
            return
        }
        if let data = try? JSONEncoder().encode(cfg) {
            store.set(data, forKey: keyLlmConfig)
        }
    }

    static func loadLlmConfig() -> WidgetLlmConfig? {
        guard let data = defaults().data(forKey: keyLlmConfig) else { return nil }
        return try? JSONDecoder().decode(WidgetLlmConfig.self, from: data)
    }

    static func enqueuePendingCase(_ record: WidgetPendingCase) {
        let store = defaults()
        var list = loadPendingCases()
        list.removeAll { $0.id == record.id }
        list.append(record)
        if list.count > 12 { list = Array(list.suffix(12)) }
        if let data = try? JSONEncoder().encode(list) {
            store.set(data, forKey: keyPendingCases)
        }
    }

    static func loadPendingCases() -> [WidgetPendingCase] {
        guard let data = defaults().data(forKey: keyPendingCases),
              let list = try? JSONDecoder().decode([WidgetPendingCase].self, from: data) else {
            return []
        }
        return list
    }

    static func consumePendingCases() -> [WidgetPendingCase] {
        let list = loadPendingCases()
        if !list.isEmpty {
            defaults().removeObject(forKey: keyPendingCases)
        }
        return list
    }

    static func reloadTimelines() {
        #if canImport(WidgetKit) && os(iOS)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }
}
