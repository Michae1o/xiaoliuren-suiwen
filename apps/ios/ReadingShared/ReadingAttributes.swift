import ActivityKit
import Foundation

// 实时活动只接收本地卦例入口、开始时间和显示状态。
enum ReadingActivityPhase: String, Codable, Hashable {
    case started, submitted, writing, completed, interrupted, waiting, dismissed

    var running: Bool {
        switch self {
        case .started, .submitted, .writing: return true
        default: return false
        }
    }
}

@available(iOS 16.2, *)
struct ReadingAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let phase: ReadingActivityPhase
        // 早期版本已在运行的活动没有此字段。它只控制北斗转角，不表示完成百分比。
        var turn: Int?
    }

    let link: URL
    let started: Date
}
