import SwiftUI

/// 起卦卡的输入保留在 Swift，展示和提交共用同一份取数状态。
final class AskCardModel: ObservableObject {
    @Published var q = ""
    @Published var bg = ""
    @Published private(set) var mode = 0
    @Published private(set) var nums = ["", "", ""]
    @Published var year = 2026
    @Published var month = 1
    @Published var day = 1
    @Published private(set) var zi = 1
    var ziName: String { JudgeData.zhi[zi - 1] }
    @Published private(set) var catKey = "auto"
    var catName: String { Self.categories.first { $0.0 == catKey }?.1 ?? "事类·自动" }
    @Published var moreOpen = false
    @Published var bgOpen = false
    @Published var greet1 = ""
    @Published var greet2 = ""
    @Published var err = ""
    @Published var focusToken = 0

    func requestAskFocus() {
        focusToken &+= 1
    }

    func resetToClockMode() {
        mode = 0
        manual = false
        dateZi = nil
        numberZi = nil
        err = ""
        refreshClock()
    }

    private static let categories = [
        ("auto", "事类·自动"), ("marriage", "婚姻 · 感情"), ("preg", "求子 · 孕产"),
        ("money", "财运 · 投资 · 借贷"), ("work", "工作 · 事业 · 选择"), ("deal", "合作"),
        ("ill", "疾病 · 健康 · 灾祸"), ("lost", "失物 · 寻人"), ("travel", "出行 · 行人"),
        ("law", "官司 · 是非 · 骗局"), ("exam", "考试 · 比赛 · 名次"), ("weather", "天气 · 天象")
    ]

    private var dateZi: Int?
    private var numberZi: Int?
    var ziOverride: Int? { mode == 1 ? dateZi : numberZi }
    private var reported = ["", "", ""]
    private(set) var manual = false
    @Published private var clock = JudgeEngine.clockNums(hourCycle: JudgeEngine.detectHourCycle())

    var castLabel: String {
        ["当前时间自动取数（时 · 分十位 · 分个位）", "日期（公历，自动换算农历）· 起卦时辰",
         "随口报三个数（1–9，可重复）· 起卦时辰"][mode]
    }

    var hint: String {
        switch mode {
        case 1: return "测比赛、考试、事故等有明确官方时间的事，把日期填成事件发生的时间再起卦。"
        case 2: return "报完不要改；报了 0 当 10 取，报了两位数也不重报。记得选起卦时辰。"
        default:
            let values = nums.joined(separator: " / ")
            if manual { return "手动取数：按 \(values) 起卦 · \(ziName)时（切换取数方式后恢复自动）" }
            let time = String(format: "%d:%02d", clock.hh, clock.mm)
            let tail = clock.raw.contains(0) ? "（0 按 10 取）" : ""
            return "时间取数：现在是 \(time) ⇒ 按 \(values) 起卦\(tail) · \(ziName)时（软件自动读取，起卦以当时为准）"
        }
    }

    func refreshClock(_ next: ClockNums = JudgeEngine.clockNums(hourCycle: JudgeEngine.detectHourCycle())) {
        if clock != next { clock = next }
        let hour = ziOverride ?? next.zi
        if zi != hour { zi = hour }
        if mode == 0 && !manual {
            let raw = next.raw.map(String.init)
            if nums != raw { nums = raw }
        }
    }

    func selectMode(_ next: Int) {
        guard mode != next, modeTitles.indices.contains(next) else { return }
        xlrEndEditing()
        if mode == 2 { reported = nums }
        if next == 2 { nums = reported }
        manual = false
        mode = next
        err = ""
        refreshClock()
    }

    @Published var ink = Color(white: 0.05)
    @Published var dim = Color(white: 0.25)
    @Published var dim2 = Color(white: 0.42)
    @Published var line = Color(white: 0, opacity: 0.13)
    @Published var face = Color(white: 1)
    @Published var edge = Color(white: 0, opacity: 0.16)
    @Published var ctl = Color(white: 1, opacity: 0.6)
    @Published var track = Color(white: 0, opacity: 0.05)
    @Published var pill = Color(white: 1, opacity: 0.9)
    @Published var primary = Color(white: 0.05)
    @Published var onPrimary = Color(white: 1)
    @Published var accent = Color(.sRGB, red: 0.72, green: 0.20, blue: 0.16)
    /// 判定色（Kotlin 的 KY_JYC）：断辞里判词那一档用的就是它，跟 accent（警示红）不是一个色
    @Published var jyc = Color(.sRGB, red: 0.70, green: 0.26, blue: 0.22)
    @Published var surface = Color(white: 0.98)
    @Published var rCard: CGFloat = 24
    @Published var dark = false

    let modeTitles = ["时间取数", "月日时", "报数"]

    func stepNum(_ i: Int, _ d: Int) {
        setNum(i, String(max(0, min(99, (Int(nums[i]) ?? 0) + d))))
    }

    func setNum(_ i: Int, _ raw: String) {
        let digits = raw.compactMap { $0.wholeNumberValue }.filter { $0 < 10 }.prefix(2).map(String.init).joined()
        guard digits != nums[i] else { return }
        if mode == 0 { manual = true }
        nums[i] = digits
        err = ""
    }

    func toggleDetail() {
        xlrEndEditing()
        withAnimation(.easeInOut(duration: 0.26)) { moreOpen.toggle() }
    }

    func openPicker(_ kind: String) {
        let (title, values, labels, selected): (String, [String], [String], String)
        switch kind {
        case "year":
            let ys = (2020...2040).map { $0 }
            (title, values, labels, selected) = ("年", ys.map { "\($0)" }, ys.map { "\($0) 年" }, "\(year)")
        case "month":
            (title, values, labels, selected) = ("月", (1...12).map { "\($0)" }, (1...12).map { "\($0) 月" }, "\(month)")
        case "day":
            let n = daysIn(year, month)
            (title, values, labels, selected) = ("日", (1...n).map { "\($0)" }, (1...n).map { "\($0) 日" }, "\(day)")
        case "zi":
            let names = ["子", "丑", "寅", "卯", "辰", "巳", "午", "未", "申", "酉", "戌", "亥"]
            (title, values, labels, selected) = ("起卦时辰", (1...12).map { "\($0)" }, names.map { $0 + "时" }, "\(zi)")
        default:
            (title, values, labels, selected) = ("事类", Self.categories.map { $0.0 }, Self.categories.map { $0.1 }, catKey)
        }
        xlrEndEditing()
        PickerCenter.shared.present(title: title, values: values, labels: labels, selected: selected) { [weak self] value in
            self?.pick(kind, value)
        }
    }

    func pick(_ kind: String, _ value: String) {
        if kind == "cat" { catKey = value; return }
        guard let n = Int(value) else { return }
        switch kind {
        case "year": year = n
        case "month": month = n
        case "day": day = n
        case "zi" where (1...12).contains(n):
            if mode == 1 { dateZi = n } else { numberZi = n }
            zi = n
        default: return
        }
        day = min(day, daysIn(year, month))
    }

    private func daysIn(_ y: Int, _ m: Int) -> Int {
        switch m {
        case 1, 3, 5, 7, 8, 10, 12: return 31
        case 4, 6, 9, 11: return 30
        default: return ((y % 4 == 0 && y % 100 != 0) || y % 400 == 0) ? 29 : 28
        }
    }

}
