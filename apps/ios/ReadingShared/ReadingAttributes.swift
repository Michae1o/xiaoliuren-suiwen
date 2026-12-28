import ActivityKit
import Foundation

// 只有本地卦例的入口、开始时间与阶段会离开应用进程。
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
    }

    let link: URL
    let started: Date
}
