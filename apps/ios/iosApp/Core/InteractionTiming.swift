import Foundation

/// 起卦的首拍由输入校验通过时触发。其余节拍共用动画的时间，掉帧后只响应当前拍。
enum CastBeat: Int, Comparable {
    case start = 0
    case lift = 400
    case ripple = 1400
    case land = 2400
    case finish = 3150

    static func < (lhs: CastBeat, rhs: CastBeat) -> Bool { lhs.rawValue < rhs.rawValue }

    static func at(_ milliseconds: Double) -> CastBeat {
        if milliseconds >= Double(finish.rawValue) { return .finish }
        if milliseconds >= Double(land.rawValue) { return .land }
        if milliseconds >= Double(ripple.rawValue) { return .ripple }
        if milliseconds >= Double(lift.rawValue) { return .lift }
        return .start
    }
}

/// 滑块位置按格计算，拖到边界后回拉应立即响应。
struct StopDrag {
    private(set) var position: CGFloat
    private var previous: CGFloat = 0

    init(at stop: Int) { position = CGFloat(stop) }

    mutating func move(translation: CGFloat, stride: CGFloat, last: Int) {
        guard stride > 0 else { return }
        position = min(CGFloat(last), max(0, position + (translation - previous) / stride))
        previous = translation
    }

    var nearest: Int { Int(position.rounded()) }
}

/// 坐标与起卦卡共用同一坐标系。终点直接使用发送按钮的实测边框。
enum AskLayout {
    static func untilNextMinute(_ now: Date) -> UInt64 {
        let elapsed = now.timeIntervalSince1970.truncatingRemainder(dividingBy: 60)
        return UInt64(max(0.001, 60 - elapsed) * 1_000_000_000)
    }

    // 分段控件与两个圆按钮共用高度。上下各留 2pt，保持原版卡片高度与控件中心线。
    static let controlSize: CGFloat = 32
    static let rowInset: CGFloat = 2
    static let side: CGFloat = 14
    static let bottom: CGFloat = 8

    static func flyingButton(card: CGRect, measured: CGRect, progress: CGFloat) -> CGRect {
        let fallback = CGRect(x: card.maxX - side - controlSize, y: card.maxY - bottom - rowInset - controlSize,
                              width: controlSize, height: controlSize)
        let target = measured.width > 1 && measured.height > 1 ? measured : fallback
        let t = min(1, max(0, progress))
        return CGRect(x: target.minX + (card.midX - target.midX) * (1 - t),
                      y: target.minY, width: target.width, height: target.height)
    }

    static func mode(at x: CGFloat, width: CGFloat, count: Int) -> Int? {
        guard width > 0, count > 0, x.isFinite else { return nil }
        let fraction = min(1, max(0, x / width))
        return min(count - 1, Int(fraction * CGFloat(count)))
    }
}

/// 与原版 RootPage 的距离、速度和边界阻尼使用相同单位（点、点/秒）。
enum PageMotion {
    enum Drag { case drawer, pages }

    // 壹页先等方向明确，再锁定这一整次手势。零位移和竖向滑动都不参与判定。
    static func homeDrag(_ translation: CGSize) -> Drag? {
        let dx = translation.width
        guard abs(dx) >= 6, abs(dx) > abs(translation.height) * 1.15 else { return nil }
        return dx > 0 ? .drawer : .pages
    }

    static func drawerProgress(dx: CGFloat, width: CGFloat) -> CGFloat {
        let t = min(1, max(0, dx / max(1, width * 0.72)))
        return 1 - (1 - t) * (1 - t)
    }

    static func shouldOpenDrawer(progress: CGFloat, cancelled: Bool) -> Bool {
        !cancelled && progress > 0.32
    }

    static func target(page: Int, width: CGFloat, dx: CGFloat, velocity: CGFloat, unlocked: Bool) -> Int {
        guard unlocked, width > 0 else { return 0 }
        if abs(velocity) > width * 1.15 { return min(2, max(0, page + (velocity < 0 ? 1 : -1))) }
        if abs(dx) > width * 0.22 { return min(2, max(0, page + (dx < 0 ? 1 : -1))) }
        return page
    }

    static func offset(page: Int, width: CGFloat, dx: CGFloat, unlocked: Bool) -> CGFloat {
        let first = -CGFloat(page) * width
        let last = CGFloat((unlocked ? 2 : 0) - page) * width
        let travel = max(-last, min(-first, dx))
        let extra = dx - travel
        return travel + 54 * extra / (150 + abs(extra))
    }

    static func lift(keyboard: CGFloat, snapshot: CGFloat, expanded: Bool, drawer: Bool) -> CGFloat {
        if drawer { return 0 }
        return expanded ? max(0, keyboard - snapshot) : keyboard
    }
}

/// 金光跟随一次解卦请求，文案轮换和首段文字到达都不结束它。
enum ReadingPhase: Equatable {
    case idle
    case normal
    case golden(since: Date)

    var goldSince: Date? {
        if case let .golden(since) = self { return since }
        return nil
    }

    static func start(roll: Double = Double.random(in: 0..<1), now: Date = Date()) -> Self {
        roll < 0.15 ? .golden(since: now) : .normal
    }

    /// 返回值只在第一次点亮时为真，用来避免每次换词都触发震动。
    mutating func nextPhrase(roll: Double = Double.random(in: 0..<1), now: Date = Date()) -> Bool {
        guard self == .normal, roll < 0.06 else { return false }
        self = .golden(since: now)
        return true
    }
}

enum ReadingMotion {
    static let goldEntrance = 0.95

    static func goldOpacity(_ t: Double) -> Double {
        if t <= 0 { return 0 }
        if t < 0.14 { return t / 0.14 * 0.34 }
        if t < 0.55 { return 0.34 - (t - 0.14) / 0.41 * 0.12 }
        return 0.22
    }

    static func seedOpacity(ms: Double) -> Double {
        let p = min(1, max(0, (ms - 860) / 480))
        let start = p < 0.18 ? 0.5 * p / 0.18 : min(1, 0.5 + 0.5 * (p - 0.18) / 0.37)
        return start * min(1, max(0, (1600 - ms) / 180))
    }
}

/// 常规宽度保留原来的 44pt 留白和 292pt 掌诀，窄屏先减留白，再按比例收小圆环。
struct ReadingLayout: Equatable {
    let topInset: CGFloat
    let side: CGFloat
    let ring: CGFloat

    init(width: CGFloat, safeTop: CGFloat) {
        topInset = max(46, safeTop)
        side = min(44, max(16, (width - 292) / 2))
        ring = max(1, min(292, width - 2 * side))
    }

    var pageTop: CGFloat { topInset + 69 }
    var topBarBottom: CGFloat { topInset + 40 }
    var menuTop: CGFloat { topBarBottom + 8 }

    /// 矮屏展开详情时优先借用底部空白，保证问候语和顶栏之间仍有间距。
    func askBottom(height: CGFloat, content: CGFloat, safeBottom: CGFloat, keyboard: CGFloat) -> CGFloat {
        guard keyboard <= 0, content > 0 else { return 71 }
        let room = height - topBarBottom - 12 - content
        return min(71, max(16, safeBottom + 8, room))
    }

    func bodyHeight(height: CGFloat, recap: CGFloat, footer: CGFloat) -> CGFloat {
        let evidence: CGFloat = 76
        let card = max(280, height - pageTop - 71 - evidence)
        return max(90, card - recap - footer - 14)
    }
}

/// 从后台返回、切换减弱动态效果或跳帧时，仍只落卦一次。
struct CastPlayback {
    private(set) var fired = false
    private(set) var finished = false

    mutating func advance(to beat: CastBeat) -> (fire: Bool, complete: Bool) {
        let fire = !fired && beat >= .land
        let complete = !finished && beat == .finish
        if fire { fired = true }
        if complete { finished = true }
        return (fire, complete)
    }
}

/// 先让表单按自然尺寸排版，下一帧再揭开。折回中途重开时从当前进度反向。
enum ModelDisclosure {
    case closed, opening, open, closing

    static let openingTime = 0.38
    static let closingTime = 0.24

    var expanded: Bool { self == .opening || self == .open }

    func requesting(_ expand: Bool, reduced: Bool) -> Self {
        if reduced { return expand ? .open : .closed }
        if expand == expanded { return self }
        return expand ? .opening : .closing
    }

    /// 以实际刷新间隔推进。首次创建整张表单可能较慢，单帧不能跨过整段动画。
    func advance(_ position: Double, elapsed: Double) -> Double {
        let dt = min(max(elapsed, 0), 1.0 / 30)
        switch self {
        case .opening: return min(1, position + dt / Self.openingTime)
        case .closing: return max(0, position - dt / Self.closingTime)
        case .closed: return 0
        case .open: return 1
        }
    }
}

/// 回观第一页从屏幕左缘向右拖动才返回。其他方向保留给分页与纵向滚动。
enum RecallBackSwipe {
    static let edgeWidth: CGFloat = 28

    static func starts(x: CGFloat, dx: CGFloat, dy: CGFloat) -> Bool {
        x >= 0 && x <= edgeWidth && dx > abs(dy) * 1.35
    }

    static func completes(dx: CGFloat, dy: CGFloat, projectedX: CGFloat, width: CGFloat) -> Bool {
        guard width > 0, dx >= 42, dx >= abs(dy) * 1.35, projectedX >= dx - 18 else { return false }
        let threshold = min(88, max(64, width * 0.20))
        return dx >= threshold || projectedX >= max(115, width * 0.30)
    }
}
