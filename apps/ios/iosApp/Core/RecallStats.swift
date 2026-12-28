import Foundation

struct RecallLensPayload: Decodable, Identifiable {
    struct Category: Decodable {
        let label: String
        let count: Int
    }
    struct Point: Decodable {
        let day, dayIndex, cluster, clusterIndex, clusterCount, status, statusIndex, statusCount: Int
    }
    struct Season: Decodable {
        let term, tagline: String
        let ink, accent, second, glow: UInt32
    }

    let key, label, start, end: String
    let dayCount, total, noted: Int
    let categories: [Category]
    let trace: [Point]
    let season: Season?
    var id: String { key }
}

// 回观只读本地卦例。节气采用原版 2024–2028 香港天文台分钟表，仅影响月报画面。
private enum SeasonPalette {
    static let terms: [RecallLensPayload.Season] = [
        .init(term: "春分", tagline: "昼夜平分", ink: 0xff132b26, accent: 0xffbce6ac, second: 0xff69a78b, glow: 0xff366753),
        .init(term: "清明", tagline: "万物清明", ink: 0xff122925, accent: 0xffbed7bd, second: 0xff64a499, glow: 0xff396960),
        .init(term: "谷雨", tagline: "雨生百谷", ink: 0xff142824, accent: 0xffcbd59d, second: 0xff60aba6, glow: 0xff42684b),
        .init(term: "立夏", tagline: "万物并秀", ink: 0xff14291e, accent: 0xffd2e7a7, second: 0xff84ad63, glow: 0xff335d40),
        .init(term: "小满", tagline: "青穗初盈", ink: 0xff222c18, accent: 0xffece497, second: 0xff9db064, glow: 0xff576d36),
        .init(term: "芒种", tagline: "风吹麦浪", ink: 0xff302a17, accent: 0xfff0cd83, second: 0xffc5a45f, glow: 0xff76653a),
        .init(term: "夏至", tagline: "昼长至极", ink: 0xff302019, accent: 0xffffe08b, second: 0xffe2995d, glow: 0xff8d5034),
        .init(term: "小暑", tagline: "温风初至", ink: 0xff30201c, accent: 0xffffd294, second: 0xffdf8a67, glow: 0xff8b453a),
        .init(term: "大暑", tagline: "流火盛时", ink: 0xff311d1e, accent: 0xffffc47f, second: 0xffe77760, glow: 0xff923b36),
        .init(term: "立秋", tagline: "一叶知秋", ink: 0xff2d271b, accent: 0xffefc68a, second: 0xff9aa371, glow: 0xff655c3b),
        .init(term: "处暑", tagline: "暑气渐收", ink: 0xff242b26, accent: 0xffded0a4, second: 0xff8fafa3, glow: 0xff4d6451),
        .init(term: "白露", tagline: "露凝为白", ink: 0xff1c2b2c, accent: 0xffd4e3d8, second: 0xff91b6b0, glow: 0xff435e5b),
        .init(term: "秋分", tagline: "秋色平分", ink: 0xff2b2622, accent: 0xffdfc996, second: 0xffb3886a, glow: 0xff705642),
        .init(term: "寒露", tagline: "清露微寒", ink: 0xff202731, accent: 0xffdce2d4, second: 0xff94a8bc, glow: 0xff414f70),
        .init(term: "霜降", tagline: "霜色入林", ink: 0xff28252f, accent: 0xffe9deda, second: 0xffa8a9cc, glow: 0xff615368),
        .init(term: "立冬", tagline: "万物渐藏", ink: 0xff172431, accent: 0xffc8ddd9, second: 0xff819ead, glow: 0xff38536a),
        .init(term: "小雪", tagline: "雪意初临", ink: 0xff141d30, accent: 0xffdce5fb, second: 0xff93b6e3, glow: 0xff47628f),
        .init(term: "大雪", tagline: "雪满长空", ink: 0xff1b2231, accent: 0xffedf0ff, second: 0xffa4b4d2, glow: 0xff576782),
        .init(term: "冬至", tagline: "长夜向明", ink: 0xff262432, accent: 0xfff6dfab, second: 0xff928bad, glow: 0xff6a5278),
        .init(term: "小寒", tagline: "霜月初深", ink: 0xff1a2536, accent: 0xffe0e7f2, second: 0xff97b7c5, glow: 0xff425a7c),
        .init(term: "大寒", tagline: "岁寒将尽", ink: 0xff20283a, accent: 0xffecedf4, second: 0xffa5a3c4, glow: 0xff52597b),
        .init(term: "立春", tagline: "草木知春", ink: 0xff1e3027, accent: 0xffc8dba5, second: 0xff82b596, glow: 0xff486d55),
        .init(term: "雨水", tagline: "春雨润物", ink: 0xff192b2e, accent: 0xffc7e0cc, second: 0xff74acb2, glow: 0xff43706d),
        .init(term: "惊蛰", tagline: "春雷始鸣", ink: 0xff212839, accent: 0xffd8d8b7, second: 0xffa39dc4, glow: 0xff545e7e),
    ]
    static let minutes: [Int: [Int]] = [
        2024: [1060449, 1202207, 2041627, 2191213, 3051023, 3201106, 4041502, 4192200, 5050810, 5202100, 6051210, 6210451, 7062220, 7221544, 8070809, 8222255, 9071111, 9222044, 10080300, 10230615, 11070620, 11220356, 12062317, 12211721],
        2025: [1051033, 1200400, 2032210, 2181807, 3051607, 3201701, 4042049, 4200356, 5051357, 5210255, 6051757, 6211042, 7070405, 7222129, 8071352, 8230434, 9071652, 9230219, 10080841, 10231151, 11071204, 11220936, 12070505, 12212303],
        2026: [1051623, 1200945, 2040402, 2182352, 3052159, 3202246, 4050240, 4200939, 5051949, 5210837, 6052348, 6211625, 7070957, 7230313, 8071943, 8231019, 9072241, 9230805, 10081429, 10231738, 11071752, 11221523, 12071053, 12220450],
        2027: [1052210, 1201530, 2040946, 2190533, 3060340, 3210425, 4050817, 4201518, 5060125, 5211418, 6060526, 6212211, 7071537, 7230905, 8080127, 8231614, 9080428, 9231402, 10082017, 10232333, 11072339, 11222116, 12071638, 12221042],
        2028: [1060355, 1202122, 2041531, 2191126, 3050925, 3201017, 4041403, 4192109, 5050712, 5202010, 6051116, 6210402, 7062130, 7221454, 8070721, 8222201, 9071022, 9221945, 10080209, 10230513, 11070527, 11220254, 12062225, 12211620],
    ]

    static func season(_ date: Date) -> RecallLensPayload.Season {
        var hk = Calendar(identifier: .gregorian)
        hk.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        if let times = minutes[hk.component(.year, from: date)] {
            let day = hk.component(.month, from: date) * 100 + hk.component(.day, from: date)
            let minute = day * 10000 + hk.component(.hour, from: date) * 100 + hk.component(.minute, from: date)
            return terms[(18 + times.prefix { $0 <= minute }.count) % 24]
        }
        let t = (date.timeIntervalSince1970 / 86400 + 2440587.5 - 2451545) / 36525
        let mean = 280.46646 + t * (36000.76983 + 0.0003032 * t)
        let anomaly = 357.52911 + t * (35999.05029 - 0.0001537 * t)
        func sine(_ angle: Double) -> Double { sin(angle * .pi / 180) }
        let center = (1.914602 - t * (0.004817 + 0.000014 * t)) * sine(anomaly)
            + (0.019993 - 0.000101 * t) * sine(anomaly * 2) + 0.000289 * sine(anomaly * 3)
        let angle = mean + center - 0.00569 - 0.00478 * sine(125.04 - 1934.136 * t)
        return terms[(Int(floor(angle / 15)) % 24 + 24) % 24]
    }
}

enum RecallStats {
    static var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2
        cal.timeZone = .current
        return cal
    }

    static func stamp(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    struct Period {
        let anchor: Date
        let monthly: Bool
        var key: String { monthly ? "month" : "week" }
        var seenKey: String { "recall.reminder.\(key).shown" }
        var interval: DateInterval { calendar.dateInterval(of: monthly ? .month : .weekOfYear, for: anchor)! }

        // 周日或月末 21 点，次日仍可看上一期。周、月重合时优先月报。
        static func reminder(now: Date, monthly: Bool) -> Period? {
            let cal = calendar
            let day = cal.startOfDay(for: now)
            let span = Period(anchor: day, monthly: monthly).interval
            if day == span.start {
                return Period(anchor: cal.date(byAdding: .day, value: -1, to: day)!, monthly: monthly)
            }
            guard cal.component(.hour, from: now) >= 21,
                  cal.date(byAdding: .day, value: 1, to: day) == span.end else { return nil }
            return Period(anchor: day, monthly: monthly)
        }

        func rangeLabel() -> String {
            let cal = calendar
            let first = interval.start, last = interval.end.addingTimeInterval(-1)
            let m = cal.component(.month, from: first), n = cal.component(.month, from: last)
            let a = cal.component(.day, from: first), b = cal.component(.day, from: last)
            if monthly { return "\(m) 月" }
            return m == n ? "\(m) 月 \(a)–\(b) 日" : "\(m)/\(a)–\(n)/\(b)"
        }
    }

    private struct Mark {
        let day: Int
        let category: String
        let status: Int
    }

    static func lens(rows: [RawRec], period: Period, prior: Bool = false) -> RecallLensPayload {
        let interval = period.interval
        let count = calendar.dateComponents([.day], from: interval.start, to: interval.end).day!
        var days: [String: Int] = [:]
        for i in 0..<count {
            days[stamp(calendar.date(byAdding: .day, value: i, to: interval.start)!)] = i
        }
        var ids = Set<String>()
        var marks: [Mark] = []
        var counts: [String: Int] = [:]
        for row in rows where (row["deleted"] ?? "").isEmpty {
            func value(_ name: String) -> String { (row[name] ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
            let stamp = value("t")
            guard let day = days[String(stamp.prefix(10))],
                  stamp.count == 10 || stamp.dropFirst(10).first == " " || stamp.dropFirst(10).first == "T" else { continue }
            let id = value("id")
            if !id.isEmpty && !ids.insert(id).inserted { continue }
            let label = value("cat").isEmpty ? "未分类" : value("cat")
            marks.append(Mark(day: day, category: label, status: value("note").isEmpty ? 1 : 0))
            counts[label, default: 0] += 1
        }
        let sorted = counts.keys.sorted {
            if counts[$0] == counts[$1] { return $0 < $1 }
            return counts[$0]! > counts[$1]!
        }
        let categories: [RecallLensPayload.Category] = sorted.map {
            .init(label: String($0.prefix { !$0.isNewline }.prefix(48)), count: counts[$0]!)
        }
        let label = (prior ? "上" : "本") + (period.monthly ? "月" : "周")
        return RecallLensPayload(key: period.key, label: label, start: stamp(interval.start),
                                 end: stamp(interval.end.addingTimeInterval(-1)), dayCount: count,
                                 total: marks.count, noted: marks.filter { $0.status == 0 }.count,
                                 categories: categories, trace: trace(marks, sorted),
                                 season: period.monthly ? SeasonPalette.season(period.anchor) : nil)
    }

    private static func trace(_ marks: [Mark], _ categories: [String]) -> [RecallLensPayload.Point] {
        let labels = Array(categories.prefix(categories.count > 9 ? 8 : 9))
        let sorted = marks.sorted { $0.day < $1.day }
        let sample = sorted.count <= 72 ? sorted : (0..<72).map { sorted[(2 * $0 + 1) * sorted.count / 144] }
        func cluster(_ m: Mark) -> Int { labels.firstIndex(of: m.category) ?? 8 }
        let totals = Dictionary(grouping: sample, by: cluster)
        let statuses = Dictionary(grouping: sample, by: \.status)
        var days = [Int](repeating: 0, count: 31)
        var clusters = [Int](repeating: 0, count: 9)
        var ranks = [0, 0]
        return sample.map { m in
            let c = cluster(m), s = m.status
            defer { days[m.day] += 1; clusters[c] += 1; ranks[s] += 1 }
            return .init(day: m.day, dayIndex: days[m.day], cluster: c, clusterIndex: clusters[c],
                         clusterCount: totals[c]!.count, status: s, statusIndex: ranks[s], statusCount: statuses[s]!.count)
        }
    }
}
