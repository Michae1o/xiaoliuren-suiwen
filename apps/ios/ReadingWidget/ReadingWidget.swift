import ActivityKit
import SwiftUI
import WidgetKit

private let sand = Color(red: 0.94, green: 0.80, blue: 0.57)
private let jade = Color(red: 0.56, green: 0.86, blue: 0.76)
private let paper = Color(red: 0.97, green: 0.95, blue: 0.90)

private extension ReadingActivityPhase {
    var title: String {
        switch self {
        case .started: return "三宫已定，正在细推"
        case .submitted: return "察体用生克，候时而断"
        case .writing: return "顺时察微，斟酌断辞"
        case .completed: return "此卦断辞已成"
        case .waiting: return "打开遂问查询结果"
        case .interrupted: return "此卦尚未解完"
        case .dismissed: return "解卦已结束"
        }
    }

    var short: String {
        switch self {
        case .started: return "观象"
        case .submitted: return "参断"
        case .writing: return "斟辞"
        case .completed: return "辞成"
        case .waiting: return "查看"
        case .interrupted: return "未竟"
        case .dismissed: return "结束"
        }
    }

    var tint: Color {
        switch self {
        case .completed: return jade
        case .interrupted: return Color(red: 1, green: 0.66, blue: 0.36)
        default: return sand
        }
    }

    var starAssetPrefix: String {
        switch self {
        case .completed: return "ReadingStarJade"
        case .interrupted: return "ReadingStarAmber"
        default: return "ReadingStarGold"
        }
    }
}

private typealias ReadingContext = ActivityViewContext<ReadingAttributes>

private extension ActivityViewContext<ReadingAttributes> {
    var phase: ReadingActivityPhase { isStale && state.phase.running ? .waiting : state.phase }
}

/// 系统按活动更新插值，低亮度和减弱动态效果下保留静态星形。
private struct DipperMark: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var dimmed
    let context: ReadingContext
    let size: CGFloat
    var usesStarSprites = false

    var body: some View {
        let phase = context.phase
        let turn = context.state.turn ?? 0
        let moving = !reduceMotion && !dimmed
        ReadingDipper(size: size, tint: phase.tint,
                      illuminated: phase == .writing || phase == .completed,
                      interrupted: phase == .interrupted,
                      starAssetPrefix: usesStarSprites ? phase.starAssetPrefix : nil,
                      highlightedStar: usesStarSprites && moving && phase.running ? turn % 7 : nil)
            .rotationEffect(.degrees(moving ? Double(turn) * 42 : 0))
            .animation(moving ? .easeInOut(duration: 1.9) : nil, value: turn)
            .animation(moving ? .easeInOut(duration: 0.55) : nil, value: phase)
    }
}

private struct ReadingStage: View {
    let phase: ReadingActivityPhase

    var body: some View {
        Text(phase.short)
            .font(.system(.caption, design: .serif).weight(.medium))
            .tracking(1.8)
            .foregroundStyle(phase.tint)
    }
}

private struct ReadingElapsedTime: View {
    @ScaledMetric(relativeTo: .caption2) private var timerWidth: CGFloat = 64
    let context: ReadingContext

    var body: some View {
        if context.phase.running {
            Text(context.attributes.started, style: .timer)
                .monospacedDigit()
                .font(.caption2)
                .multilineTextAlignment(.trailing)
                .frame(width: timerWidth, alignment: .trailing)
                .foregroundStyle(.white.opacity(0.55))
        }
    }
}

private struct ReadingOpenAction: View {
    let phase: ReadingActivityPhase

    var body: some View {
        HStack(spacing: 4) {
            Text("查看断辞")
            Image(systemName: "arrow.up.right")
                .imageScale(.small)
                .accessibilityHidden(true)
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(phase == .completed ? phase.tint : .white.opacity(0.68))
    }
}

private struct ReadingSummary: View {
    let phase: ReadingActivityPhase

    private var title: some View {
        Text(phase.title)
            .font(.system(.headline, design: .serif).weight(.medium))
            .foregroundStyle(paper)
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                title.fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
                ReadingOpenAction(phase: phase).fixedSize(horizontal: true, vertical: false)
            }
            VStack(alignment: .leading, spacing: 6) {
                title.fixedSize(horizontal: false, vertical: true)
                ReadingOpenAction(phase: phase).frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }
}

private struct ExpandedIslandReading: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let context: ReadingContext

    var body: some View {
        let phase = context.phase
        let lines = phase.title.split(separator: "，", maxSplits: 1)
        let dipperSize: CGFloat = typeSize.isAccessibilitySize ? 46 : 78

        HStack(spacing: typeSize.isAccessibilitySize ? 10 : 16) {
            DipperMark(context: context, size: dipperSize, usesStarSprites: true)
                .frame(width: dipperSize + 20, height: dipperSize + 8)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    if lines.count == 2 {
                        Text(String(lines[0]))
                            .font(.system(.subheadline, design: .serif))
                            .foregroundStyle(paper.opacity(0.65))
                    }
                    Text(lines.last.map(String.init) ?? phase.title)
                        .font(.system(.title2, design: .serif).weight(.medium))
                        .foregroundStyle(paper)
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(phase.title))

                Rectangle()
                    .fill(phase.tint.opacity(0.35))
                    .frame(width: 22, height: 0.5)
                    .accessibilityHidden(true)

                ReadingOpenAction(phase: phase)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
        .padding(.bottom, 10)
    }
}

private struct LockScreenReading: View {
    let context: ReadingContext

    var body: some View {
        HStack(spacing: 14) {
            DipperMark(context: context, size: 40)
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .firstTextBaseline) {
                    ReadingStage(phase: context.phase)
                    Spacer(minLength: 0)
                    ReadingElapsedTime(context: context)
                }
                ReadingSummary(phase: context.phase)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .activityBackgroundTint(Color(red: 0.065, green: 0.075, blue: 0.075))
        .activitySystemActionForegroundColor(context.phase.tint)
        .widgetURL(context.attributes.link)
    }
}

struct ReadingWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ReadingAttributes.self) { context in
            LockScreenReading(context: context)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    ExpandedIslandReading(context: context)
                }
            } compactLeading: {
                DipperMark(context: context, size: 25)
            } compactTrailing: {
                Text(context.phase.short).font(.system(size: 12, weight: .medium))
                    .foregroundColor(context.phase.tint)
                    .accessibilityLabel(Text("遂问，" + context.phase.title))
            } minimal: {
                DipperMark(context: context, size: 21)
                    .accessibilityElement().accessibilityLabel(Text("遂问，" + context.phase.title))
            }
            .widgetURL(context.attributes.link)
            .keylineTint(context.phase.tint)
        }
    }
}
