import ActivityKit
import SwiftUI
import WidgetKit

private let sand = Color(red: 0.94, green: 0.80, blue: 0.57)
private let jade = Color(red: 0.56, green: 0.86, blue: 0.76)

private extension ReadingActivityPhase {
    var title: String {
        switch self {
        case .started: return "正在推演"
        case .submitted: return "已提交，等待断辞"
        case .writing: return "正在生成断辞"
        case .completed: return "断辞已保存"
        case .waiting: return "打开遂问查询结果"
        case .interrupted: return "解卦中断"
        case .dismissed: return "解卦已结束"
        }
    }

    var short: String {
        switch self {
        case .started, .submitted: return "推演"
        case .writing: return "落笔"
        case .completed: return "已解"
        case .waiting: return "查看"
        case .interrupted: return "中断"
        case .dismissed: return "结束"
        }
    }

    var tint: Color { self == .completed ? jade : sand }
}

private typealias ReadingContext = ActivityViewContext<ReadingAttributes>

private extension ActivityViewContext<ReadingAttributes> {
    var phase: ReadingActivityPhase { isStale && state.phase.running ? .waiting : state.phase }
}

/// 六段宫环保留字面之外的品牌辨识。弧段只表达状态，不虚构百分比。
private struct PalaceMark: View {
    let phase: ReadingActivityPhase
    let size: CGFloat

    var body: some View {
        ZStack {
            ForEach(0..<6, id: \.self) { index in
                Circle().trim(from: 0.018, to: 0.148)
                    .stroke(phase.tint.opacity(index.isMultiple(of: 2) ? 1 : 0.54),
                            style: StrokeStyle(lineWidth: size * 0.078, lineCap: .round))
                    .rotationEffect(.degrees(Double(index) * 60 - 90))
            }
            if phase.running {
                Circle().fill(phase.tint).frame(width: size * 0.23, height: size * 0.23)
            } else {
                Image(systemName: phase == .completed ? "checkmark" : "ellipsis")
                    .font(.system(size: size * 0.45, weight: .semibold))
                    .foregroundColor(phase.tint)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct Elapsed: View {
    let context: ReadingContext

    var body: some View {
        if context.phase.running {
            Text(context.attributes.started, style: .timer)
                .monospacedDigit()
                .font(.system(.subheadline, design: .rounded))
                .multilineTextAlignment(.trailing)
                .frame(width: 76)
                .foregroundColor(context.phase.tint)
        } else {
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundColor(context.phase.tint)
        }
    }
}

private struct LockScreenReading: View {
    let context: ReadingContext

    var body: some View {
        HStack(spacing: 16) {
            PalaceMark(phase: context.phase, size: 34)
            VStack(alignment: .leading, spacing: 4) {
                Text("遂问").font(.system(.caption, design: .serif)).foregroundColor(context.phase.tint)
                Text(context.phase.title).font(.headline).foregroundColor(.white)
            }
            Spacer(minLength: 0)
            Elapsed(context: context)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .activityBackgroundTint(Color(red: 0.065, green: 0.075, blue: 0.075))
        .activitySystemActionForegroundColor(sand)
        .widgetURL(context.attributes.link)
    }
}

@main
struct ReadingWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ReadingAttributes.self) { context in
            LockScreenReading(context: context)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 9) {
                        PalaceMark(phase: context.phase, size: 23)
                        Text("遂问").font(.system(.body, design: .serif))
                    }
                    .padding(.leading, 5)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Elapsed(context: context).padding(.trailing, 5)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text(context.phase.title).font(.headline)
                        Spacer()
                        Label("查看卦例", systemImage: "arrow.up.right")
                            .font(.caption).foregroundColor(context.phase.tint)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 8)
                }
            } compactLeading: {
                PalaceMark(phase: context.phase, size: 17)
            } compactTrailing: {
                Text(context.phase.short).font(.system(size: 12, weight: .medium))
                    .foregroundColor(context.phase.tint)
            } minimal: {
                PalaceMark(phase: context.phase, size: 17)
                    .accessibilityElement().accessibilityLabel(Text("遂问，" + context.phase.title))
            }
            .widgetURL(context.attributes.link)
            .keylineTint(context.phase.tint)
        }
    }
}
