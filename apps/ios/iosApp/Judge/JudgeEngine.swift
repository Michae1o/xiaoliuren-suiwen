import Foundation

// 开源判据的报数、历法、体用、类象与断辞整理。

struct LunarDate: Equatable {
    let y: Int, m: Int, d: Int, leap: Int
}

struct ClockNums: Equatable {
    let hh: Int
    let mm: Int
    let raw: [Int]
    let nums: [Int]
    let zi: Int
    let hourCycle: String
}

struct CastResult: Equatable {
    let steps: [Int]
    let zi: Int
    let gi: [Int]
    let g: [String]
    let ziName: String
    let mode: String
    let src: String
    let clock: ClockNums?
    let lunar: LunarDate?
}

struct BodyUseResult: Equatable {
    let t: String, jx: String, txt: String, why: String
}

struct XiangResult: Equatable {
    let yy: String, gua: String, xiang: String
}

struct JudgeContext {
    let q: String
    let bg: String
    let catKey: String
    let zi: Int
    let g1: String
    let g2: String
    let g3: String
    let src: String
    let cat: JudgeCat
    let yy: String
    let gua: String
    let guaXiang: String
    let bu: BodyUseResult
}

struct BlockItem: Identifiable, Equatable {
    let id = UUID()
    let lb: String
    let tx: String
    let src: String
    init(_ lb: String, _ tx: String, _ src: String = "") {
        self.lb = lb; self.tx = tx; self.src = src
    }
}

struct JudgeBlock: Identifiable {
    let id: String
    let n: String
    let t: String
    let d: String
    let items: [BlockItem]
    let disabled: Bool
    init(_ n: String, _ t: String, _ d: String, _ items: [BlockItem], disabled: Bool = false) {
        self.id = n; self.n = n; self.t = t; self.d = d; self.items = items; self.disabled = disabled
    }
}

enum JudgeEngine {

    // MARK: - 起卦

    static func advance(_ gi: Int, _ steps: Int) -> Int {
        ((gi + steps - 1) % 6 + 6) % 6
    }

    static func displayHour(_ hour24: Int, hourCycle: String?) -> Int {
        switch hourCycle {
        case "h24": return hour24 == 0 ? 24 : hour24
        case "h12": return hour24 % 12 == 0 ? 12 : hour24 % 12
        case "h11": return hour24 % 12
        default:    return hour24
        }
    }

    static func detectHourCycle() -> String {
        let pat = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current) ?? ""
        var inQuote = false
        for ch in pat {
            if ch == "'" { inQuote.toggle(); continue }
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

    static func ziOf(hour: Int) -> Int {
        ((hour + 1) >> 1) % 12 + 1
    }

    static func clockNums(date: Date = Date(), hourCycle: String? = nil) -> ClockNums {
        let cal = Calendar.current
        let hour24 = cal.component(.hour, from: date)
        let mm = cal.component(.minute, from: date)
        let hc: String
        if let h = hourCycle, ["h24", "h23", "h12", "h11"].contains(h) {
            hc = h
        } else {
            hc = "h23"
        }
        let hh = displayHour(hour24, hourCycle: hc)
        let raw = [hh, mm / 10, mm % 10]
        let nums = raw.map { $0 == 0 ? 10 : $0 }
        let zi = ziOf(hour: hour24)
        return ClockNums(hh: hh, mm: mm, raw: raw, nums: nums, zi: zi, hourCycle: hc)
    }

    // 原版 trim().toIntOrNull() 接受全角等十进制数字，超出 Int32 范围按 0 取。
    // 逐位读数，避免对 Int.min 取绝对值时溢出。
    private static func magnitude(_ raw: String) -> Int {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let digits = value.unicodeScalars.dropFirst(value.first == "-" || value.first == "+" ? 1 : 0)
        var n = 0
        for scalar in digits {
            guard scalar.value <= 0xffff, scalar.properties.numericType == .decimal,
                  let digit = scalar.properties.numericValue else { return 0 }
            n = n * 10 + Int(digit)
            guard n <= Int(Int32.max) else { return 0 }
        }
        return n
    }

    static func normalizeNums(_ vals: [String]) -> [Int] {
        (0..<3).map { i in
            let x = i < vals.count ? magnitude(vals[i]) : 0
            return x == 0 ? 10 : x
        }
    }

    static func numsFilled(_ vals: [String]) -> Bool {
        // 与原版一致，手改的判定先于 trim 和数值归一。
        vals.count >= 3 && vals.prefix(3).allSatisfy { !$0.isEmpty }
    }

    private static func finish(steps: [Int], zi: Int, mode: String, src: String, clock: ClockNums? = nil, lunar: LunarDate? = nil) -> CastResult {
        let g1 = advance(0, steps[0])
        let g2 = advance(g1, steps[1])
        let g3 = advance(g2, steps[2])
        let gi = [g1, g2, g3]
        let zClamped = max(1, min(12, zi))
        return CastResult(
            steps: steps,
            zi: zClamped,
            gi: gi,
            g: gi.map { JudgeData.gong[$0] },
            ziName: JudgeData.zhi[zClamped - 1],
            mode: mode,
            src: src,
            clock: clock,
            lunar: lunar
        )
    }

    private static func mm2(_ mm: Int) -> String { mm < 10 ? "0\(mm)" : "\(mm)" }

    static func castByClock(date: Date = Date(), manualNums: [String]? = nil, ziOverride: Int? = nil, hourCycle: String? = nil) -> CastResult {
        let t = clockNums(date: date, hourCycle: hourCycle)
        let manual = manualNums.map { numsFilled($0) } ?? false
        let steps = manual ? normalizeNums(manualNums!) : t.nums
        let z = max(1, min(12, ziOverride ?? t.zi))
        let src: String
        if manual {
            src = "时间取数·手改 \(steps.map(String.init).joined(separator: " / "))，\(JudgeData.zhi[z - 1])时"
        } else {
            let tail = t.raw.contains(0) ? "（0 按 10 取）" : ""
            src = "时间取数 \(t.hh):\(mm2(t.mm)) ⇒ \(t.raw.map(String.init).joined(separator: " / "))\(tail)，\(JudgeData.zhi[z - 1])时"
        }
        return finish(steps: steps, zi: z, mode: manual ? "clock-manual" : "clock-auto", src: src, clock: t)
    }

    static func castByNums(_ rawNums: [String], zi: Int? = nil, date: Date = Date()) -> CastResult {
        let nn = normalizeNums(rawNums)
        let hour24 = Calendar.current.component(.hour, from: date)
        let z = max(1, min(12, zi ?? ziOf(hour: hour24)))
        let rawJoined = (0..<3).map { i in
            String(i < rawNums.count ? magnitude(rawNums[i]) : 0)
        }.joined(separator: ",")
        let nnJoined = nn.map(String.init).joined(separator: ",")
        let tail = nnJoined != rawJoined ? "（0 按 10 取）" : ""
        let a0 = rawNums.count > 0 ? rawNums[0] : "null"
        let a1 = rawNums.count > 1 ? rawNums[1] : "null"
        let a2 = rawNums.count > 2 ? rawNums[2] : "null"
        let src = "报数 \(a0) / \(a1) / \(a2)\(tail)，\(JudgeData.zhi[z - 1])时"
        return finish(steps: nn, zi: z, mode: "num", src: src)
    }

    static func castByDate(year: Int, month: Int, day: Int, zi: Int? = nil, date: Date = Date()) -> CastResult? {
        guard let lu = lunarOf(y: year, m: month, d: day) else { return nil }
        let hour24 = Calendar.current.component(.hour, from: date)
        let z = max(1, min(12, zi ?? ziOf(hour: hour24)))
        let steps = [lu.m, lu.d, z]
        let leapTxt = lu.leap == 1 ? "闰" : ""
        let dateStr = String(format: "%04d-%02d-%02d", year, month, day)
        let src = "公历 \(dateStr) ⇒ 农历 \(lu.y) 年\(leapTxt)\(lu.m) 月\(lu.d) 日，\(JudgeData.zhi[z - 1])时"
        return finish(steps: steps, zi: z, mode: "date", src: src, lunar: lu)
    }

    // MARK: - 农历（纯整数 Civil Days，等价 LocalDate.toEpochDays）

    private static func dayNum(_ y: Int, _ m: Int, _ d: Int) -> Int {
        let yr = y - (m <= 2 ? 1 : 0)
        let era = (yr >= 0 ? yr : yr - 399) / 400
        let yoe = yr - era * 400
        let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146097 + doe - 719468
    }

    private static func solarDayOfYear(_ year: Int, ny: String) -> Int {
        let parts = ny.split(separator: "-")
        guard parts.count == 2, let mm = Int(parts[0]), let dd = Int(parts[1]) else { return 0 }
        return dayNum(year, mm, dd)
    }

    static func lunarOf(y: Int, m: Int, d: Int) -> LunarDate? {
        guard JudgeData.LUNAR[y] != nil, (1...12).contains(m), (1...31).contains(d),
              dayNum(y, m, d) < dayNum(y, m + 1, 1) else { return nil }
        let t0 = dayNum(y, m, d)
        var ly = y
        guard var e = JudgeData.LUNAR[ly] else { return nil }
        var base = solarDayOfYear(ly, ny: e.ny)
        if t0 < base {
            ly = y - 1
            guard let prev = JudgeData.LUNAR[ly] else { return nil }
            e = prev
            base = solarDayOfYear(ly, ny: e.ny)
        }
        let off = t0 - base
        if off < 0 { return nil }
        var order: [Int] = []
        for i in 1...12 {
            order.append(i * 2)
            if e.leap == i { order.append(i * 2 + 1) }
        }
        var acc = 0
        var k = 0
        while k < order.count && k < e.days.count {
            if off < acc + e.days[k] { break }
            acc += e.days[k]
            k += 1
        }
        if k >= order.count { return nil }
        return LunarDate(y: ly, m: order[k] / 2, d: off - acc + 1, leap: order[k] % 2)
    }

    // MARK: - 体用与关系

    static func normWx(_ w: String) -> String {
        guard let re = try? NSRegularExpression(pattern: "[（(][^）)]*[）)]") else { return w.trimmingCharacters(in: .whitespaces) }
        let r = NSRange(location: 0, length: (w as NSString).length)
        return re.stringByReplacingMatches(in: w, range: r, withTemplate: "").trimmingCharacters(in: .whitespaces)
    }

    static func bodyUse(g3: String, zi: Int) -> BodyUseResult {
        let b = JudgeData.G[g3]?.wx ?? "木"
        let zIdx = max(0, min(11, zi - 1))
        let u = JudgeData.zwx[zIdx]
        if b == u {
            let gyy = JudgeData.GYY[g3] ?? "阳"
            let zyy = JudgeData.zyy[zIdx]
            let help = gyy != zyy
            return BodyUseResult(
                t: help ? "比助" : "比劫",
                jx: help ? "吉" : "凶",
                txt: help ? "比助——朋友、有帮助" : "比劫——竞争、小人、阻碍",
                why: "体（\(g3)·\(b)·\(gyy)）与用（\(JudgeData.zhi[zIdx])时·\(u)·\(zyy)）五行相同，再看阴阳：" +
                    (help ? "阴阳不同 ⇒ 比助（助我）" : "阴阳相同 ⇒ 比劫（克我）")
            )
        }
        if JudgeData.SHENG[u] == b {
            return BodyUseResult(t: "用生体", jx: "大吉", txt: "有贵人、有帮助、有好的转机", why: "用（\(u)）生体（\(b)）")
        }
        if JudgeData.KE[b] == u {
            return BodyUseResult(t: "体克用", jx: "小吉", txt: "克出为收入；主动努力可得", why: "体（\(b)）克用（\(u)）")
        }
        if JudgeData.SHENG[b] == u {
            return BodyUseResult(t: "体生用", jx: "小凶", txt: "泄、消耗、付出多；也可视为投资", why: "体（\(b)）生用（\(u)）")
        }
        return BodyUseResult(t: "用克体", jx: "大凶", txt: "受阻、有压力；克亦有考察、改造、占有之意，遂非俱凶", why: "用（\(u)）克体（\(b)）")
    }

    static func relTo(_ g: String, _ g3: String) -> String {
        let a = JudgeData.G[g]?.wx ?? ""
        let b = JudgeData.G[g3]?.wx ?? ""
        if a == b { return "比肩（同五行）——平顺，多以利看" }
        if JudgeData.SHENG[a] == b { return "生落宫 —— 助" }
        if JudgeData.KE[a] == b { return "克落宫 —— 不利" }
        if JudgeData.SHENG[b] == a { return "落宫生之 —— 泄（耗）" }
        return "落宫克之 —— 被落宫所制"
    }

    static func xiangOf(_ g1: String, _ g2: String, _ g3: String) -> XiangResult {
        let s = (JudgeData.GYY[g1] ?? "") + (JudgeData.GYY[g2] ?? "") + (JudgeData.GYY[g3] ?? "")
        let gua = JudgeData.YAO[s] ?? "—"
        return XiangResult(yy: s, gua: gua, xiang: gua == "—" ? "" : (JudgeData.GUA_XIANG[gua] ?? ""))
    }

    static func autoCat(_ q: String) -> String {
        var best = "general"
        var bn = 0
        for k in JudgeData.catOrder {
            if k == "general" { continue }
            guard let cat = JudgeData.CATS[k], !cat.kw.isEmpty else { continue }
            var n = 0
            for kw in cat.kw where q.contains(kw) { n += 1 }
            if n > bn { bn = n; best = k }
        }
        return bn > 0 ? best : "general"
    }

    static func buildContext(q: String, bg: String, catKey: String, cast: CastResult) -> JudgeContext {
        let effKey = catKey
        let cat = JudgeData.CATS[effKey] ?? JudgeData.CATS["general"]!
        let x = xiangOf(cast.g[0], cast.g[1], cast.g[2])
        return JudgeContext(
            q: q, bg: bg, catKey: effKey, zi: cast.zi,
            g1: cast.g[0], g2: cast.g[1], g3: cast.g[2], src: cast.src,
            cat: cat, yy: x.yy, gua: x.gua, guaXiang: x.xiang,
            bu: bodyUse(g3: cast.g[2], zi: cast.zi)
        )
    }

    static func ganTx(_ n: String) -> String {
        guard let g = JudgeData.G[n] else { return "" }
        return "天干 <b>\(g.gan)</b>（暗藏 \(g.gan2)）：\(g.ganWhy)"
    }

    static func szTx(_ n: String) -> String {
        guard let g = JudgeData.G[n] else { return "" }
        return "神煞 <b>\(g.sz)</b>"
    }

    static func gxTx(_ n: String) -> String {
        guard let g = JudgeData.G[n] else { return "" }
        return "卦象 <b>\(g.gx)</b>" + (g.gxNote.isEmpty ? "" : "（\(g.gxNote)）")
    }

    static func stripB(_ s: String) -> String {
        s.replacingOccurrences(of: "<b>", with: "")
         .replacingOccurrences(of: "</b>", with: "")
         .replacingOccurrences(of: "<em>", with: "")
         .replacingOccurrences(of: "</em>", with: "")
         .replacingOccurrences(of: "<br>", with: "\n")
    }

    // MARK: - 断卦依据与模型上下文

    static func plainAll(_ c: JudgeContext, blocks B: [JudgeBlock]) -> String {
        var L: [String] = []
        L.append("【所问】" + c.q)
        if !c.bg.isEmpty { L.append("【背景】" + c.bg) }
        let zIdx = max(0, min(11, c.zi - 1))
        L.append("【卦】\(c.g1) · \(c.g2) · \(c.g3)　\(JudgeData.zhi[zIdx])时　（\(c.src)）")
        L.append("【事类】" + c.cat.name)
        L.append("")
        L.append("【六宫属性 · 类象 · 备查】")
        L.append("读法：六宫不是分类表。类象是素材库，宫义由所问之事决定（问什么，是什么）；不够用时用八卦＋五行去推——「五行本身也有类象 只不过，我们在小六壬当中，优先考虑的是六神类象」。")
        for g in JudgeData.gong {
            guard let gg = JudgeData.G[g] else { continue }
            L.append("· \(g)　\(gg.wx) · \(gg.jx) · 核心动作词「\(gg.act)」：\(gg.xing)")
            L.append("　　类象：\(gg.lei)　（类象是素材库，远不止这些）")
            L.append("　　\(stripB(gxTx(g)))｜方位 \(gg.fw)｜\(stripB(szTx(g)))｜\(stripB(ganTx(g)))｜季 \(gg.ji)｜固定三数 \(gg.san)｜排位轮回 \(gg.ying)")
        }
        L.append("")
        let tagRe = try? NSRegularExpression(pattern: "<[^>]+>")
        for b in B {
            L.append("— \(b.n). \(b.t) —")
            for it in b.items {
                var clean = it.tx.replacingOccurrences(of: "<br>", with: " ")
                if let re = tagRe {
                    let r = NSRange(location: 0, length: (clean as NSString).length)
                    clean = re.stringByReplacingMatches(in: clean, range: r, withTemplate: "")
                }
                L.append("· \(it.lb)：\(clean)")
            }
            L.append("")
        }
        return L.joined(separator: "\n")
    }

    // MARK: - 断辞清洗（Tidy）

    private static let cjkRange = "\\u3400-\\u4dbf\\u4e00-\\u9fff\\uf900-\\ufaff"
    private static let reZeroWidth = try! NSRegularExpression(pattern: "[\\u200b-\\u200f\\u2028-\\u202e\\ufeff]")
    private static let reDigitSame = try! NSRegularExpression(pattern: "([\(cjkRange)])[0-9]\\1")
    private static let reDigitInCjk = try! NSRegularExpression(pattern: "([\(cjkRange)])[0-9]([\(cjkRange)])")
    private static let reLeadDigit = try! NSRegularExpression(pattern: "^(\\*\\*\\s*)?[0-9](?=[\(cjkRange)])", options: .anchorsMatchLines)
    private static let reHalfPunct = try! NSRegularExpression(pattern: "([\(cjkRange)])([,;:!?])")
    private static let reDupComma = try! NSRegularExpression(pattern: "，{2,}")
    private static let reDupPeriod = try! NSRegularExpression(pattern: "。{2,}")
    private static let reTrailSpace = try! NSRegularExpression(pattern: "[ \\t\\u3000]+$", options: .anchorsMatchLines)

    static func tidyDuanci(_ input: String?) -> String {
        var s = input ?? ""
        if s.isEmpty { return s }
        func sub(_ re: NSRegularExpression, _ text: String, _ tmpl: String) -> String {
            let r = NSRange(location: 0, length: (text as NSString).length)
            return re.stringByReplacingMatches(in: text, range: r, withTemplate: tmpl)
        }
        s = sub(reZeroWidth, s, "")
        for _ in 0..<3 {
            let next = sub(reDigitInCjk, sub(reDigitSame, s, "$1"), "$1$2")
            if next == s { break }
            s = next
        }
        s = sub(reLeadDigit, s, "$1")
        let fullMap: [String: String] = [",": "，", ";": "；", ":": "：", "!": "！", "?": "？"]
        let ns = s as NSString
        let matches = reHalfPunct.matches(in: s, range: NSRange(location: 0, length: ns.length))
        if !matches.isEmpty {
            let mut = NSMutableString(string: s)
            for m in matches.reversed() {
                let cjk = ns.substring(with: m.range(at: 1))
                let p = ns.substring(with: m.range(at: 2))
                mut.replaceCharacters(in: m.range, with: cjk + (fullMap[p] ?? p))
            }
            s = mut as String
        }
        s = sub(reDupComma, s, "，")
        s = sub(reDupPeriod, s, "。")
        s = sub(reTrailSpace, s, "")
        return s
    }
}
